import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ServiceError: Error, Equatable, CaseIterable, Sendable {
    case unconfigured, offline, timeout, quota, unavailable, invalidInput
    case authorization, invalidResponse

    /// 是否适合向用户提供“立即重试”按钮
    public var isRetryable: Bool {
        switch self {
        case .offline, .timeout, .unavailable, .invalidResponse:
            return true
        case .unconfigured, .quota, .invalidInput, .authorization:
            return false
        }
    }

    /// X08 统一双语用户提示（不暴露底层技术码，明确告知原因与下一步）
    public func userMessage(ru: Bool) -> String {
        switch self {
        case .unconfigured:
            return ru ? "Онлайн-сервис ещё не настроен." : "在线服务尚未配置，请先在设置中检查服务地址。"
        case .offline:
            return ru ? "Нет подключения к сети. Проверьте Wi‑Fi или сотовую связь." : "当前无网络连接，请检查 Wi‑Fi 或蜂窝网络后重试。"
        case .timeout:
            return ru ? "Превышено время ожидания ответа. Попробуйте ещё раз." : "请求超时，原输入已保留，请稍后重试。"
        case .quota:
            return ru ? "Дневной лимит онлайн-запросов исчерпан. Повторите позже." : "今日在线额度已达上限，请稍后再试，离线练习仍可正常使用。"
        case .unavailable:
            return ru ? "Сервис временно недоступен. Попробуйте через минуту." : "在线服务暂时不可用，请稍后重试。"
        case .invalidInput:
            return ru ? "Проверьте введённый текст и длину запроса." : "请检查输入内容是否为空或超出字数限制。"
        case .authorization:
            return ru ? "Не удалось пройти проверку доступа к сервису." : "服务鉴权未通过，请稍后重试或联系支持。"
        case .invalidResponse:
            return ru ? "Получен некорректный ответ сервера. Попробуйте ещё раз." : "服务端返回格式异常，请稍后重试。"
        }
    }
}

public struct APIClient: Sendable {
    let baseURL: URL?
    let session: URLSession

    public static func makeSecureSessionConfiguration(protocolClasses: [AnyClass]? = nil) -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForRequest = 12
        config.timeoutIntervalForResource = 30
        if let protocolClasses {
            config.protocolClasses = protocolClasses + (config.protocolClasses ?? [])
        }
        return config
    }

    public static func makeSecureSession(protocolClasses: [AnyClass]? = nil) -> URLSession {
        let config = makeSecureSessionConfiguration(protocolClasses: protocolClasses)
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }

    public init(baseURL: URL?, session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session {
            self.session = session
        } else {
            self.session = Self.makeSecureSession()
        }
    }

    public var isConfigured: Bool {
        guard let baseURL else { return false }
        return baseURL.scheme == "https" && baseURL.host != nil && baseURL.user == nil
            && baseURL.password == nil && baseURL.query == nil && baseURL.fragment == nil
    }

    public enum Route: String, CaseIterable, Sendable {
        case translate, lookup
    }

    public enum Probe: Equatable, Sendable {
        case reachable
        case offline
        case dns
        case connection
        case timeout
        case tls
        case unexpectedHTTP(Int)
        case unavailable
    }

    // Empty JSON fails input validation before quota accounting or inference.
    public func checkConnection(_ route: Route) async throws -> Probe {
        var request = try makeRequest(route.rawValue)
        request.timeoutInterval = 8
        request.httpBody = Data("{}".utf8)
        PangyiRequestSigner.sign(&request)
        do {
            let (data, response) = try await session.data(for: request)
            try Task.checkCancellation()
            guard let http = response as? HTTPURLResponse else { return .unavailable }
            let expected = route == .translate ? "invalid_text" : "invalid_query"
            guard http.statusCode == 422,
                  let body = try? JSONDecoder().decode([String: String].self, from: data),
                  body["error"] == expected else { return .unexpectedHTTP(http.statusCode) }
            return .reachable
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            switch error.code {
            case .timedOut: return .timeout
            case .notConnectedToInternet, .networkConnectionLost: return .offline
            case .cannotFindHost, .dnsLookupFailed: return .dns
            case .cannotConnectToHost: return .connection
            case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasBadDate,
                 .serverCertificateHasUnknownRoot, .serverCertificateNotYetValid: return .tls
            default: return .unavailable
            }
        }
    }

    func makeRequest(_ path: String) throws -> URLRequest {
        guard isConfigured, let baseURL else { throw ServiceError.unconfigured }
        var endpoint = baseURL.appendingPathComponent("v1")
        for segment in path.split(separator: "/") {
            endpoint.appendPathComponent(String(segment))
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    func post<Input: Encodable, Output: Decodable>(_ path: String, payload: Input) async throws -> Output {
        let data = try await postData(path, payload: payload)
        guard let result = try? JSONDecoder().decode(Output.self, from: data) else {
            throw ServiceError.invalidResponse
        }
        return result
    }

    private struct ServerErrorEnvelope: Decodable {
        let error: String?
    }

    func postDataDetailed<Input: Encodable>(
        _ path: String,
        payload: Input,
        bearerToken: String? = nil
    ) async throws -> Result<Data, TranslationDiagnostic> {
        guard isConfigured else {
            return .failure(TranslationDiagnostic(category: .unconfigured, serviceError: .unconfigured))
        }
        var request = try makeRequest(path)
        request.timeoutInterval = path == "translate" ? 25 : 12
        if let token = bearerToken?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONEncoder().encode(payload)
        PangyiRequestSigner.sign(&request)

        let startedAt = Date()
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            let diag = TranslationDiagnostic.classify(urlErrorCode: error.code)
            let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
            AnonymousDiagnosticsRecorder.shared.record(
                AnonymousRequestDiagnostic(route: path, durationMs: elapsedMs, httpStatus: nil, failureCategory: diag.category)
            )
            return .failure(diag)
        }
        try Task.checkCancellation()
        let elapsedMs = Int(Date().timeIntervalSince(startedAt) * 1000)
        guard let http = response as? HTTPURLResponse else {
            AnonymousDiagnosticsRecorder.shared.record(
                AnonymousRequestDiagnostic(route: path, durationMs: elapsedMs, httpStatus: nil, failureCategory: .api)
            )
            return .failure(TranslationDiagnostic(category: .api, serviceError: .invalidResponse))
        }
        if (200...299).contains(http.statusCode) {
            AnonymousDiagnosticsRecorder.shared.record(
                AnonymousRequestDiagnostic(route: path, durationMs: elapsedMs, httpStatus: http.statusCode, failureCategory: nil)
            )
            return .success(data)
        }
        let serverCode = (try? JSONDecoder().decode(ServerErrorEnvelope.self, from: data))?.error
        let diag = TranslationDiagnostic.classify(httpStatus: http.statusCode, serverErrorCode: serverCode)
        AnonymousDiagnosticsRecorder.shared.record(
            AnonymousRequestDiagnostic(route: path, durationMs: elapsedMs, httpStatus: http.statusCode, failureCategory: diag.category)
        )
        return .failure(diag)
    }

    public func grammar() async throws -> GrammarCourse {
        let data = try await postData("grammar", payload: [String: String]())
        guard let course = try? GrammarCourse.decode(from: data),
              course.version == 1, course.language == "ru" else {
            throw ServiceError.invalidResponse
        }
        return course
    }

    public func morphology() async throws -> MorphologyCourse {
        let data = try await postData("morphology", payload: [String: String]())
        guard let course = try? MorphologyCourse.decode(from: data),
              course.version == 1, course.language == "ru" else {
            throw ServiceError.invalidResponse
        }
        return course
    }

    public func exams() async throws -> ExamCourse {
        let data = try await postData("exams", payload: [String: String]())
        return try ExamCourse.decode(from: data)
    }

    public func lexiconExtensions() async throws -> LexiconExtensionDataset {
        let data = try await postData("lexicon", payload: [String: String]())
        return try LexiconExtensionDataset.decode(from: data)
    }

    public func assist() async throws -> AssistCourseDataset {
        let data = try await postData("assist", payload: [String: String]())
        return try AssistCourseDataset.decode(from: data)
    }

    public func resources() async throws -> ResourcesSampleDataset {
        let data = try await postData("resources", payload: [String: String]())
        return try ResourcesSampleDataset.decode(from: data)
    }

    public func speaking() async throws -> SpeakingCourse {
        let data = try await postData("speaking", payload: [String: String]())
        return try SpeakingCourse.decode(from: data)
    }

    public func listening() async throws -> ListeningCourse {
        let data = try await postData("listening", payload: [String: String]())
        guard let course = try? ListeningCourse.decode(from: data),
              course.version == 1, course.language == "ru" else {
            throw ServiceError.invalidResponse
        }
        return course
    }

    public func readingList() async throws -> ReadingListPayload {
        let data = try await postData("reading/list", payload: [String: String]())
        return try ReadingListPayload.decode(from: data)
    }

    public func readingArticle(id: String) async throws -> ReadingArticle {
        let cleanID = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanID.isEmpty else { throw ServiceError.invalidInput }
        let data = try await postData("reading/article", payload: ["id": cleanID])
        return try ReadingArticlePayload.decode(from: data).article
    }

    public func readingNews() async throws -> [ReadingNewsItem] {
        let data = try await postData("reading/news", payload: [String: String]())
        return try ReadingNewsPayload.decode(from: data).items
    }

    public func wordBooks() async throws -> [WordBook] {
        let data = try await postData("wordbooks", payload: [String: String]())
        guard let dataset = try? WordBookDataset.decode(from: data),
              dataset.version == 1, dataset.language == "ru" else {
            throw ServiceError.invalidResponse
        }
        return dataset.books
    }

    private func postData<Input: Encodable>(_ path: String, payload: Input) async throws -> Data {
        var request = try makeRequest(path)
        request.timeoutInterval = path == "translate" ? 25 : 12
        request.httpBody = try JSONEncoder().encode(payload)
        PangyiRequestSigner.sign(&request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost: throw ServiceError.offline
            case .timedOut: throw ServiceError.timeout
            default: throw ServiceError.unavailable
            }
        }
        guard let http = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
        switch http.statusCode {
        case 200...299:
            return data
        case 400, 413, 422: throw ServiceError.invalidInput
        case 401, 403: throw ServiceError.authorization
        case 408, 504, 524: throw ServiceError.timeout
        case 429: throw ServiceError.quota
        case 500...599: throw ServiceError.unavailable
        default: throw ServiceError.invalidResponse
        }
    }
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

extension APIClient {
    public func alphabet() async throws -> [RussianLetter] {
        let course: RussianAlphabetDataset = try await post("alphabet", payload: [String: String]())
        let letters = course.letters.sorted { $0.order < $1.order }
        guard course.language == "ru", course.version == 1,
              letters.map(\.uppercase) == RussianAlphabet.canonicalUppercaseOrder,
              Set(letters.map(\.id)).count == letters.count,
              letters.enumerated().allSatisfy({ index, letter in
                  letter.order == index + 1 && letter.lowercase == letter.uppercase.lowercased()
                      && letter.examples.count >= 3
                      && Set(letter.examples.map(\.id)).count == letter.examples.count
              }) else { throw ServiceError.invalidResponse }
        return letters
    }
}


public enum AuthAPIError: Error, Equatable, Sendable {
    case service(ServiceError)
    case usernameTaken
    case emailTaken
    case invalidCredentials
    case alreadyCheeredToday
    case invalidUsername
    case invalidEmail
    case invalidPassword

    public func message(ru: Bool) -> String {
        switch self {
        case .service(let err): return err.userMessage(ru: ru)
        case .usernameTaken: return ru ? "Это имя пользователя уже занято." : "该用户名已被注册，换一个试试吧。"
        case .emailTaken: return ru ? "Эта почта уже зарегистрирована." : "该邮箱已被注册，请直接登录。"
        case .invalidCredentials: return ru ? "Неверный логин или пароль." : "用户名/邮箱或密码不正确，请核对后重试。"
        case .alreadyCheeredToday: return ru ? "Вы уже поддержали этого участника сегодня." : "今天已经给这位战友递过茶啦，明天再来！"
        case .invalidUsername: return ru ? "Логин: 3–24 латинских символа, цифры или _.-" : "用户名需为 3–24 位字母、数字或 _.-"
        case .invalidEmail: return ru ? "Проверьте формат электронной почты." : "邮箱格式有误，请检查后重试。"
        case .invalidPassword: return ru ? "Пароль должен содержать от 6 до 72 символов." : "密码长度需在 6–72 位之间。"
        }
    }
}

private struct AuthServerErrorEnvelope: Decodable {
    let error: String?
}

extension APIClient {
    private func authArenaRequest(
        method: String,
        path: String,
        queryItems: [URLQueryItem] = [],
        token: String? = nil,
        body: Data? = nil
    ) async throws -> Data {
        guard isConfigured, let baseURL else { throw AuthAPIError.service(.unconfigured) }
        var components = URLComponents(url: baseURL.appendingPathComponent("v1/\(path)"), resolvingAgainstBaseURL: false)
        if !queryItems.isEmpty {
            components?.queryItems = queryItems
        }
        guard let url = components?.url else { throw AuthAPIError.service(.unconfigured) }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        PangyiRequestSigner.sign(&request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            if Task.isCancelled || error.code == .cancelled { throw CancellationError() }
            switch error.code {
            case .notConnectedToInternet, .networkConnectionLost:
                throw AuthAPIError.service(.offline)
            case .timedOut:
                throw AuthAPIError.service(.timeout)
            default:
                throw AuthAPIError.service(.unavailable)
            }
        }

        guard let http = response as? HTTPURLResponse else {
            throw AuthAPIError.service(.invalidResponse)
        }
        if (200...299).contains(http.statusCode) {
            return data
        }

        let code = (try? JSONDecoder().decode(AuthServerErrorEnvelope.self, from: data))?.error ?? ""
        switch code {
        case "username_taken": throw AuthAPIError.usernameTaken
        case "email_taken": throw AuthAPIError.emailTaken
        case "invalid_credentials": throw AuthAPIError.invalidCredentials
        case "already_cheered_today": throw AuthAPIError.alreadyCheeredToday
        case "invalid_username": throw AuthAPIError.invalidUsername
        case "invalid_email": throw AuthAPIError.invalidEmail
        case "invalid_password": throw AuthAPIError.invalidPassword
        default:
            switch http.statusCode {
            case 401, 403: throw AuthAPIError.service(.authorization)
            case 400, 413, 422: throw AuthAPIError.service(.invalidInput)
            case 408, 504, 524: throw AuthAPIError.service(.timeout)
            case 429: throw AuthAPIError.service(.quota)
            case 500...599: throw AuthAPIError.service(.unavailable)
            default: throw AuthAPIError.service(.invalidResponse)
            }
        }
    }

    public func registerAccount(
        username: String,
        email: String?,
        password: String,
        displayName: String?,
        avatarId: String,
        studyGoal: String,
        mottoRu: String,
        guestFocusSeconds: Int
    ) async throws -> AuthSessionPayload {
        struct Payload: Encodable {
            let username: String
            let email: String?
            let password: String
            let displayName: String?
            let avatarId: String
            let studyGoal: String
            let mottoRu: String
            let guestFocusSeconds: Int
        }
        let body = try JSONEncoder().encode(
            Payload(
                username: username,
                email: email?.isEmpty == true ? nil : email,
                password: password,
                displayName: displayName?.isEmpty == true ? nil : displayName,
                avatarId: avatarId,
                studyGoal: studyGoal,
                mottoRu: mottoRu,
                guestFocusSeconds: guestFocusSeconds
            )
        )
        let data = try await authArenaRequest(method: "POST", path: "arena/register", body: body)
        guard let decoded = try? JSONDecoder().decode(AuthSessionPayload.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func loginAccount(identifier: String, password: String) async throws -> AuthSessionPayload {
        struct Payload: Encodable {
            let identifier: String
            let password: String
        }
        let body = try JSONEncoder().encode(Payload(identifier: identifier, password: password))
        let data = try await authArenaRequest(method: "POST", path: "arena/login", body: body)
        guard let decoded = try? JSONDecoder().decode(AuthSessionPayload.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func fetchCurrentAccount(token: String) async throws -> AuthMeResponse {
        let data = try await authArenaRequest(method: "GET", path: "arena/me", token: token)
        guard let decoded = try? JSONDecoder().decode(AuthMeResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func updateAccountProfile(
        token: String,
        displayName: String,
        avatarId: String,
        studyGoal: String,
        mottoRu: String,
        isAnonymousOnBoard: Bool
    ) async throws -> AuthMeResponse {
        struct Payload: Encodable {
            let displayName: String
            let avatarId: String
            let studyGoal: String
            let mottoRu: String
            let isAnonymousOnBoard: Bool
        }
        let body = try JSONEncoder().encode(
            Payload(
                displayName: displayName,
                avatarId: avatarId,
                studyGoal: studyGoal,
                mottoRu: mottoRu,
                isAnonymousOnBoard: isAnonymousOnBoard
            )
        )
        let data = try await authArenaRequest(method: "PATCH", path: "arena/profile", token: token, body: body)
        guard let decoded = try? JSONDecoder().decode(AuthMeResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func sendStudyHeartbeat(
        token: String,
        deltaSeconds: Int,
        activity: StudyLiveActivity,
        wordsReviewedDelta: Int = 0
    ) async throws -> HeartbeatResponse {
        struct Payload: Encodable {
            let deltaSeconds: Int
            let activity: String
            let wordsReviewedDelta: Int
        }
        let body = try JSONEncoder().encode(
            Payload(deltaSeconds: deltaSeconds, activity: activity.rawValue, wordsReviewedDelta: wordsReviewedDelta)
        )
        let data = try await authArenaRequest(method: "POST", path: "study/heartbeat", token: token, body: body)
        guard let decoded = try? JSONDecoder().decode(HeartbeatResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func fetchStudyLeaderboard(
        scope: LeaderboardScope,
        goal: PangyiStudyGoal,
        token: String?
    ) async throws -> LeaderboardResponse {
        let data = try await authArenaRequest(
            method: "GET",
            path: "arena/leaderboard",
            queryItems: [
                URLQueryItem(name: "scope", value: scope.rawValue),
                URLQueryItem(name: "goal", value: goal.rawValue)
            ],
            token: token
        )
        guard let decoded = try? JSONDecoder().decode(LeaderboardResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func sendLeaderboardCheer(
        token: String,
        toUserId: String,
        cheerType: StudyCheerType
    ) async throws -> CheerResponse {
        struct Payload: Encodable {
            let toUserId: String
            let cheerType: String
        }
        let body = try JSONEncoder().encode(Payload(toUserId: toUserId, cheerType: cheerType.rawValue))
        let data = try await authArenaRequest(method: "POST", path: "arena/cheer", token: token, body: body)
        guard let decoded = try? JSONDecoder().decode(CheerResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func fetchLeaderboardPrivacy(token: String) async throws -> LeaderboardPrivacyResponse {
        let data = try await authArenaRequest(method: "GET", path: "privacy/leaderboard", token: token)
        guard let decoded = try? JSONDecoder().decode(LeaderboardPrivacyResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func updateLeaderboardPrivacy(
        token: String,
        leaderboardPublic: Bool
    ) async throws -> LeaderboardPrivacyResponse {
        struct Payload: Encodable {
            let leaderboardPublic: Bool
        }
        let body = try JSONEncoder().encode(Payload(leaderboardPublic: leaderboardPublic))
        let data = try await authArenaRequest(method: "PATCH", path: "privacy/leaderboard", token: token, body: body)
        guard let decoded = try? JSONDecoder().decode(LeaderboardPrivacyResponse.self, from: data) else {
            throw AuthAPIError.service(.invalidResponse)
        }
        return decoded
    }

    public func deleteAccount(token: String) async throws {
        _ = try await authArenaRequest(method: "DELETE", path: "arena/account", token: token)
    }
}
