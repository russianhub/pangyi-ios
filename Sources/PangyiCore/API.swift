import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum ServiceError: Error, Equatable, Sendable {
    case unconfigured, offline, timeout, quota, unavailable, invalidInput
    case authorization, invalidResponse
}

public struct APIClient: Sendable {
    private let baseURL: URL?
    private let session: URLSession

    public init(baseURL: URL?, session: URLSession? = nil) {
        self.baseURL = baseURL
        if let session {
            self.session = session
        } else {
            let config = URLSessionConfiguration.ephemeral
            config.urlCache = nil
            config.httpCookieStorage = nil
            config.urlCredentialStorage = nil
            config.timeoutIntervalForRequest = 12
            config.timeoutIntervalForResource = 15
            self.session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        }
    }

    public var isConfigured: Bool {
        guard let baseURL else { return false }
        return baseURL.scheme == "https" && baseURL.host != nil && baseURL.user == nil
            && baseURL.password == nil && baseURL.query == nil && baseURL.fragment == nil
    }

    func post<Input: Encodable, Output: Decodable>(_ path: String, payload: Input) async throws -> Output {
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
        request.httpBody = try JSONEncoder().encode(payload)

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
            guard let result = try? JSONDecoder().decode(Output.self, from: data) else {
                throw ServiceError.invalidResponse
            }
            return result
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
