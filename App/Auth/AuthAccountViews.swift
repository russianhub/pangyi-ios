import SwiftUI
import UIKit
import PangyiCore

extension Notification.Name {
    static let pangyiLeaderboardPrivacyDidChange = Notification.Name("pangyi.leaderboard.privacy.didChange")
}

@MainActor
final class AccountSessionObservable: ObservableObject {
    @Published var session: AuthSessionPayload?
    @Published var isBusy = false
    @Published var errorMessage: String?
    @Published var statusBanner: String?
    @Published var todayFocusSeconds: Int = 0
    @Published var weekFocusSeconds: Int = 0
    @Published var totalFocusSeconds: Int = 0
    @Published var isActivelyFocusing = false
    @Published var activeActivity: StudyLiveActivity = .general

    let focusTracker = StudyFocusTracker()
    private let api: APIClient
    private var heartbeatTask: Task<Void, Never>?
    private var tickCounter = 0

    private static var isUITestMode: Bool {
        ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1"
    }

    var isLoggedIn: Bool { session != nil }
    var isLocalOfflineMode: Bool { session?.isLocalOfflineAccount ?? false }

    var effectiveTodaySeconds: Int {
        max(todayFocusSeconds, session?.stats.todaySeconds ?? 0)
    }

    var effectiveWeekSeconds: Int {
        max(weekFocusSeconds, session?.stats.weekSeconds ?? 0)
    }

    var effectiveTotalSeconds: Int {
        max(totalFocusSeconds, session?.stats.totalSeconds ?? 0)
    }

    var currentStation: TransSiberianStation {
        TransSiberianStation.station(forTotalSeconds: effectiveTotalSeconds)
    }

    init(api: APIClient) {
        self.api = api
        self.session = Self.isUITestMode ? nil : AuthSessionStore.load()
        if let loaded = self.session { syncCloudDefaults(from: loaded) }
        refreshLocalFocusSnapshot()
        if !Self.isUITestMode {
            startHeartbeatLoop()
        }
    }

    deinit {
        heartbeatTask?.cancel()
    }

    func recordActivity(_ activity: StudyLiveActivity) {
        activeActivity = activity
        focusTracker.recordInteraction(activity: activity)
        isActivelyFocusing = true
    }

    func refreshLocalFocusSnapshot() {
        todayFocusSeconds = focusTracker.todaySeconds()
        weekFocusSeconds = focusTracker.weekSeconds()
        totalFocusSeconds = focusTracker.totalSeconds()
        activeActivity = focusTracker.activeActivity
    }

    private func startHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self else { break }
                let active = self.focusTracker.tick()
                self.isActivelyFocusing = active
                self.refreshLocalFocusSnapshot()
                self.tickCounter += 1
                if self.tickCounter % 3 == 0 {
                    await self.flushPendingHeartbeatIfLoggedIn()
                }
            }
        }
    }

    func flushPendingHeartbeatIfLoggedIn() async {
        guard let current = session, !current.isLocalOfflineAccount else { return }
        let delta = focusTracker.consumePendingSyncSeconds()
        guard delta > 0 else { return }
        do {
            let res = try await api.sendStudyHeartbeat(
                token: current.token,
                deltaSeconds: delta,
                activity: activeActivity
            )
            let updated = AuthSessionPayload(token: current.token, user: current.user, stats: res.stats)
            session = updated
            AuthSessionStore.save(updated)
        } catch {
            focusTracker.restorePendingSyncSeconds(delta)
        }
    }

    func refreshMe() async {
        guard !Self.isUITestMode, let current = session, !current.isLocalOfflineAccount else { return }
        do {
            let me = try await api.fetchCurrentAccount(token: current.token)
            let updated = AuthSessionPayload(token: current.token, user: me.user, stats: me.stats)
            session = updated
            AuthSessionStore.save(updated)
        } catch AuthAPIError.service(.authorization) {
            logout()
        } catch {
            // Keep cached session offline
        }
    }

    private static func shouldFallbackLocally(for error: Error) -> Bool {
        guard let authErr = error as? AuthAPIError else { return true }
        switch authErr {
        case .service(.offline), .service(.timeout), .service(.unavailable),
             .service(.unconfigured), .service(.invalidResponse):
            return true
        default:
            return false
        }
    }

    func register(
        username: String,
        email: String,
        password: String,
        displayName: String,
        avatar: PangyiAvatar,
        goal: PangyiStudyGoal,
        mottoRu: String,
        ru: Bool
    ) async -> Bool {
        isBusy = true
        errorMessage = nil
        statusBanner = nil
        defer { isBusy = false }

        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanDisplay = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMotto = mottoRu.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let payload = try await api.registerAccount(
                username: cleanUser,
                email: cleanEmail,
                password: password,
                displayName: cleanDisplay,
                avatarId: avatar.rawValue,
                studyGoal: goal.rawValue,
                mottoRu: cleanMotto,
                guestFocusSeconds: focusTracker.todaySeconds()
            )
            session = payload
            AuthSessionStore.save(payload)
            syncCloudDefaults(from: payload)
            _ = focusTracker.consumePendingSyncSeconds()
            return true
        } catch {
            if Self.shouldFallbackLocally(for: error) {
                do {
                    let localPayload = try LocalOfflineAccountRegistry.register(
                        username: cleanUser,
                        email: cleanEmail.isEmpty ? nil : cleanEmail,
                        password: password,
                        displayName: cleanDisplay.isEmpty ? nil : cleanDisplay,
                        avatarId: avatar.rawValue,
                        studyGoal: goal.rawValue,
                        mottoRu: cleanMotto,
                        guestFocusSeconds: focusTracker.todaySeconds()
                    )
                    session = localPayload
                    AuthSessionStore.save(localPayload)
                    statusBanner = ru
                        ? "Локальный профиль создан (синхронизируется при подключении сервера)"
                        : "账号已创建（本机通行证模式 · 云端服务上线后可一键同步）"
                    return true
                } catch let localErr as AuthAPIError {
                    errorMessage = localErr.message(ru: ru)
                    return false
                } catch {
                    errorMessage = ru ? "Не удалось создать профиль." : "注册失败，请检查输入后重试。"
                    return false
                }
            }
            if let authErr = error as? AuthAPIError {
                errorMessage = authErr.message(ru: ru)
            } else {
                errorMessage = ru ? "Не удалось зарегистрироваться. Попробуйте позже." : "注册失败，请稍后重试。"
            }
            return false
        }
    }

    func login(identifier: String, password: String, ru: Bool) async -> Bool {
        isBusy = true
        errorMessage = nil
        statusBanner = nil
        defer { isBusy = false }

        let cleanId = identifier.trimmingCharacters(in: .whitespacesAndNewlines)

        do {
            let payload = try await api.loginAccount(
                identifier: cleanId,
                password: password
            )
            session = payload
            AuthSessionStore.save(payload)
            syncCloudDefaults(from: payload)
            await flushPendingHeartbeatIfLoggedIn()
            return true
        } catch {
            if Self.shouldFallbackLocally(for: error) {
                do {
                    let localPayload = try LocalOfflineAccountRegistry.login(
                        identifier: cleanId,
                        password: password,
                        tracker: focusTracker
                    )
                    session = localPayload
                    AuthSessionStore.save(localPayload)
                    return true
                } catch let localErr as AuthAPIError {
                    errorMessage = localErr.message(ru: ru)
                    return false
                } catch {
                    errorMessage = ru ? "Неверный логин или пароль." : "账号或密码不正确，如尚未注册请先切换到注册页。"
                    return false
                }
            }
            if let authErr = error as? AuthAPIError {
                errorMessage = authErr.message(ru: ru)
            } else {
                errorMessage = ru ? "Не удалось войти. Проверьте сеть." : "登录失败，请检查网络后重试。"
            }
            return false
        }
    }

    func updateProfile(
        displayName: String,
        avatar: PangyiAvatar,
        goal: PangyiStudyGoal,
        mottoRu: String,
        isAnonymous: Bool,
        ru: Bool
    ) async -> Bool {
        guard let current = session else { return false }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanMotto = mottoRu.trimmingCharacters(in: .whitespacesAndNewlines)

        if current.isLocalOfflineAccount {
            if let updatedUser = LocalOfflineAccountRegistry.updateProfile(
                userId: current.user.id,
                displayName: cleanName,
                avatarId: avatar.rawValue,
                studyGoal: goal.rawValue,
                mottoRu: cleanMotto,
                isAnonymousOnBoard: isAnonymous
            ) {
                let updated = AuthSessionPayload(token: current.token, user: updatedUser, stats: current.stats)
                session = updated
                AuthSessionStore.save(updated)
                return true
            }
            return false
        }

        do {
            let me = try await api.updateAccountProfile(
                token: current.token,
                displayName: cleanName,
                avatarId: avatar.rawValue,
                studyGoal: goal.rawValue,
                mottoRu: cleanMotto,
                isAnonymousOnBoard: isAnonymous
            )
            let updated = AuthSessionPayload(token: current.token, user: me.user, stats: me.stats)
            session = updated
            AuthSessionStore.save(updated)
            return true
        } catch let err as AuthAPIError {
            errorMessage = err.message(ru: ru)
            return false
        } catch {
            errorMessage = ru ? "Не удалось сохранить профиль." : "保存资料失败，请稍后重试。"
            return false
        }
    }

    private func syncCloudDefaults(from payload: AuthSessionPayload?) {
        let d = UserDefaults.standard
        guard let payload, !payload.isLocalOfflineAccount else {
            AuthSessionStore.clearCloudToken(defaults: d)
            d.removeObject(forKey: "pangyi.cloud.username")
            d.removeObject(forKey: "pangyi.cloud.displayName")
            d.removeObject(forKey: "pangyi.cloud.userId")
            return
        }
        AuthSessionStore.saveCloudToken(payload.token, defaults: d)
        d.set(payload.user.username, forKey: "pangyi.cloud.username")
        d.set(payload.user.displayName, forKey: "pangyi.cloud.displayName")
        d.set(payload.user.id, forKey: "pangyi.cloud.userId")
    }

    /// Updates unified leaderboard public opt-in on server. Never fakes success on network failure.
    func updateLeaderboardPrivacy(leaderboardPublic: Bool, ru: Bool) async -> Result<Bool, Error> {
        guard let current = session else {
            return .failure(AuthAPIError.service(.invalidResponse))
        }
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        if current.isLocalOfflineAccount {
            let updatedUser = AuthUserProfile(
                id: current.user.id,
                username: current.user.username,
                email: current.user.email,
                displayName: current.user.displayName,
                avatarId: current.user.avatarId,
                studyGoal: current.user.studyGoal,
                mottoRu: current.user.mottoRu,
                isAnonymousOnBoard: !leaderboardPublic,
                leaderboardPublic: leaderboardPublic,
                leaderboardPublicUpdatedAt: ISO8601DateFormatter().string(from: Date()),
                currentActivity: current.user.currentActivity,
                cheersReceived: current.user.cheersReceived,
                createdAt: current.user.createdAt
            )
            let updated = AuthSessionPayload(token: current.token, user: updatedUser, stats: current.stats)
            session = updated
            AuthSessionStore.save(updated)
            NotificationCenter.default.post(name: .pangyiLeaderboardPrivacyDidChange, object: leaderboardPublic)
            return .success(leaderboardPublic)
        }

        do {
            let res = try await api.updateLeaderboardPrivacy(
                token: current.token,
                leaderboardPublic: leaderboardPublic
            )
            let nextUser = res.user ?? AuthUserProfile(
                id: current.user.id,
                username: current.user.username,
                email: current.user.email,
                displayName: current.user.displayName,
                avatarId: current.user.avatarId,
                studyGoal: current.user.studyGoal,
                mottoRu: current.user.mottoRu,
                isAnonymousOnBoard: !res.leaderboardPublic,
                leaderboardPublic: res.leaderboardPublic,
                leaderboardPublicUpdatedAt: res.updatedAt,
                currentActivity: current.user.currentActivity,
                cheersReceived: current.user.cheersReceived,
                createdAt: current.user.createdAt
            )
            let updated = AuthSessionPayload(token: current.token, user: nextUser, stats: current.stats)
            session = updated
            AuthSessionStore.save(updated)
            NotificationCenter.default.post(name: .pangyiLeaderboardPrivacyDidChange, object: res.leaderboardPublic)
            return .success(res.leaderboardPublic)
        } catch {
            errorMessage = ru
                ? "Не удалось сохранить настройку приватности. Проверьте сеть и повторите попытку."
                : "隐私设置保存失败，请检查网络后重试（当前状态未变更）。"
            return .failure(error)
        }
    }

    func logout() {
        let oldToken = session?.token
        let wasOffline = session?.isLocalOfflineAccount ?? true
        session = nil
        AuthSessionStore.clear()
        syncCloudDefaults(from: nil)
        CrossPlatformSyncAuthStore.resetAccountState()
        errorMessage = nil
        statusBanner = nil
        NotificationCenter.default.post(name: .pangyiLeaderboardPrivacyDidChange, object: false)
        if let token = oldToken, !token.isEmpty, !wasOffline {
            let client = api
            Task.detached {
                _ = try? await client.logoutCloudSession(token: token)
            }
        }
    }

    /// Permanently deletes the current account (cloud + local registry) per App Store Guideline 5.1.1(v).
    /// Never fakes cloud deletion on network failure; surfaces a clear error so the user can retry.
    @discardableResult
    func deleteCurrentAccount(ru: Bool = false) async -> Bool {
        let activeToken = session?.token
        let activeUserId = session?.user.id
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        if let cloudToken = ProEntitlementStore.cloudBearerToken(activeToken) {
            do {
                try await api.deleteAccount(token: cloudToken)
            } catch AuthAPIError.service(.authorization) {
                // Session already revoked/deleted server-side; proceed with local cleanup
            } catch let authErr as AuthAPIError {
                errorMessage = authErr.message(ru: ru)
                return false
            } catch {
                errorMessage = ru
                    ? "Не удалось удалить облачный аккаунт. Проверьте сеть и повторите попытку."
                    : "云端账号注销失败，请检查网络后重试（账号尚未删除）。"
                return false
            }
        }
        if let activeUserId {
            LocalOfflineAccountRegistry.deleteAccount(userId: activeUserId)
        }
        session = nil
        AuthSessionStore.clear()
        syncCloudDefaults(from: nil)
        CrossPlatformSyncAuthStore.resetAccountState()
        errorMessage = nil
        statusBanner = nil
        NotificationCenter.default.post(name: .pangyiLeaderboardPrivacyDidChange, object: false)
        return true
    }
}

// MARK: - Flagship Bespoke Login / Register Sheet

struct AuthSheetView: View {
    @EnvironmentObject private var account: AccountSessionObservable
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    let ru: Bool

    enum Mode: Int, CaseIterable {
        case register = 0
        case login = 1
    }

    private enum Field: Hashable {
        case identifier, username, displayName, email, password
    }

    @Namespace private var modeAnim
    @FocusState private var focusedField: Field?

    @State private var mode: Mode = .register
    @State private var identifier = ""
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var showPassword = false
    @State private var displayName = ""
    @State private var showOptionalFields = false
    @State private var selectedAvatar: PangyiAvatar = .cosmonaut
    @State private var selectedGoal: PangyiStudyGoal = .cet4
    @State private var mottoRu = PangyiRussianMottos.all[0].ruStressed

    private var cleanUsername: String {
        username.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isUsernameValid: Bool {
        cleanUsername.range(of: #"^[A-Za-z0-9_.\-]{3,24}$"#, options: .regularExpression) != nil
    }

    private var isPasswordValid: Bool {
        password.count >= 6 && password.count <= 72
    }

    private var canSubmit: Bool {
        guard !account.isBusy else { return false }
        if mode == .login {
            return !identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && isPasswordValid
        } else {
            return isUsernameValid && isPasswordValid
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ambientBackdrop

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 22) {
                        heroHeader
                        modeSwitcher
                        inputCard

                        if mode == .register {
                            personalizeCard
                        }

                        if let err = account.errorMessage {
                            errorPill(err)
                        }

                        primarySubmitButton
                        guestSkipButton
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 36)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(.secondary)
                            .frame(width: 30, height: 30)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel(ru ? "Закрыть" : "关闭")
                }
            }
            .onTapGesture {
                focusedField = nil
            }
        }
    }

    // MARK: - Ambient Backdrop

    private var ambientBackdrop: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
                .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color("PangyiAccent").opacity(colorScheme == .dark ? 0.28 : 0.16),
                    Color.indigo.opacity(colorScheme == .dark ? 0.16 : 0.08),
                    Color.clear
                ],
                center: .top,
                startRadius: 10,
                endRadius: 340
            )
            .frame(height: 320)
            .ignoresSafeArea()
        }
    }

    // MARK: - Hero Header

    private var heroHeader: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color("PangyiAccent").opacity(0.24), Color.indigo.opacity(0.18)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 82, height: 82)

                Circle()
                    .strokeBorder(
                        LinearGradient(
                            colors: [Color("PangyiAccent").opacity(0.75), Color.indigo.opacity(0.4)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
                    .frame(width: 82, height: 82)

                Text(mode == .register ? selectedAvatar.emoji : "🚂")
                    .font(.system(size: 42))
                    .id(mode == .register ? selectedAvatar.rawValue : "login_train")
                    .transition(.scale(scale: 0.75).combined(with: .opacity))
            }
            .shadow(color: Color("PangyiAccent").opacity(0.22), radius: 16, y: 6)
            .animation(.spring(response: 0.35, dampingFraction: 0.72), value: selectedAvatar)
            .animation(.spring(response: 0.35, dampingFraction: 0.72), value: mode)

            VStack(spacing: 5) {
                Text("旁译俄语 · PANGYI")
                    .font(.caption2.weight(.heavy))
                    .tracking(2.0)
                    .foregroundStyle(Color("PangyiAccent"))

                Text(mode == .register
                     ? (ru ? "Вступайте в Транссибирскую лигу" : "登车西伯利亚俄语专列")
                     : (ru ? "С возвращением в Панъи" : "欢迎回到旁译俄语"))
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)

                Text(mode == .register
                     ? (ru ? "Создайте аккаунт за 10 секунд — рейтинг, часы учёбы и статус в зале." : "10 秒创建你的专属俄语名片，解锁有效学时榜与铁路段位")
                     : (ru ? "Войдите, чтобы продолжить серию и синхронизировать часы." : "登录即可续写今日有效学时与西伯利亚段位进度"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if account.todayFocusSeconds >= 60 && mode == .register {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.bold))
                    Text(ru
                         ? "Сегодняшние \(account.todayFocusSeconds / 60) мин перенесутся автоматически"
                         : "本机今日已学 \(account.todayFocusSeconds / 60) 分钟，注册后自动无损保留")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color("PangyiAccent"))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Animated Sliding Pill Mode Switcher

    private var modeSwitcher: some View {
        HStack(spacing: 4) {
            modeTabButton(title: ru ? "Регистрация" : "快速注册", target: .register)
            modeTabButton(title: ru ? "Вход" : "账号登录", target: .login)
        }
        .padding(4)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
        )
    }

    private func modeTabButton(title: String, target: Mode) -> some View {
        let selected = mode == target
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                mode = target
                account.errorMessage = nil
            }
            if AppPreferencesStore.load().hapticsEnabled {
                UISelectionFeedbackGenerator().selectionChanged()
            }
        } label: {
            Text(title)
                .font(.subheadline.weight(selected ? .bold : .medium))
                .foregroundStyle(selected ? .white : .secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background {
                    if selected {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color("PangyiAccent"), Color.indigo],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .matchedGeometryEffect(id: "authModePill", in: modeAnim)
                            .shadow(color: Color("PangyiAccent").opacity(0.28), radius: 8, y: 3)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - Bespoke Input Card

    private var inputCard: some View {
        VStack(spacing: 14) {
            if mode == .login {
                luxuryField(
                    icon: "person.fill",
                    placeholder: ru ? "Логин или email" : "用户名或邮箱",
                    text: $identifier,
                    field: .identifier,
                    isValid: !identifier.trimmingCharacters(in: .whitespaces).isEmpty,
                    autocap: false
                )

                luxuryPasswordField(
                    placeholder: ru ? "Пароль" : "输入密码"
                )
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    luxuryField(
                        icon: "at",
                        placeholder: ru ? "Логин (3–24 латинских символа)" : "用户名（3–24位字母、数字或 _）",
                        text: $username,
                        field: .username,
                        isValid: isUsernameValid,
                        autocap: false
                    )
                    if !username.isEmpty && !isUsernameValid {
                        Text(ru ? "Используйте 3–24 латинских символа, цифры или _ . -" : "用户名需为 3–24 位英文、数字或下划线")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .padding(.leading, 6)
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    luxuryPasswordField(
                        placeholder: ru ? "Пароль (от 6 символов)" : "设置密码（至少 6 位）"
                    )
                    if !password.isEmpty && !isPasswordValid {
                        Text(ru ? "Минимум 6 символов" : "密码还差 \(max(0, 6 - password.count)) 位")
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .padding(.leading, 6)
                    }
                }

                // Optional display name & email neatly tucked behind subtle toggle
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        showOptionalFields.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showOptionalFields ? "chevron.up.circle.fill" : "plus.circle.fill")
                            .font(.caption)
                        Text(ru ? "Никнейм и email (необязательно)" : "自定义榜单昵称与邮箱（选填）")
                            .font(.caption.weight(.medium))
                        Spacer()
                    }
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                }
                .buttonStyle(.plain)

                if showOptionalFields {
                    luxuryField(
                        icon: "sparkles",
                        placeholder: ru ? "Никнейм в рейтинге" : "榜单昵称（支持中文/俄文，默认同用户名）",
                        text: $displayName,
                        field: .displayName,
                        isValid: !displayName.trimmingCharacters(in: .whitespaces).isEmpty,
                        autocap: true
                    )
                    luxuryField(
                        icon: "envelope.fill",
                        placeholder: ru ? "Email (необязательно)" : "邮箱（选填，可用于登录）",
                        text: $email,
                        field: .email,
                        isValid: email.contains("@") && email.contains("."),
                        autocap: false,
                        keyboard: .emailAddress
                    )
                }
            }
        }
        .padding(18)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.05), radius: 16, y: 6)
    }

    private func luxuryField(
        icon: String,
        placeholder: String,
        text: Binding<String>,
        field: Field,
        isValid: Bool,
        autocap: Bool,
        keyboard: UIKeyboardType = .default
    ) -> some View {
        let isFocused = focusedField == field
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isFocused ? Color("PangyiAccent") : .secondary)
                .frame(width: 20)

            TextField(placeholder, text: text)
                .font(.body)
                .keyboardType(keyboard)
                .textInputAutocapitalization(autocap ? .words : .never)
                .autocorrectionDisabled(!autocap)
                .focused($focusedField, equals: field)

            if isValid {
                Image(systemName: "checkmark.circle.fill")
                    .font(.subheadline)
                    .foregroundStyle(.green)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            Color(.tertiarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isFocused ? Color("PangyiAccent").opacity(0.85) : Color.primary.opacity(0.06),
                    lineWidth: isFocused ? 1.5 : 1
                )
        )
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }

    private func luxuryPasswordField(placeholder: String) -> some View {
        let isFocused = focusedField == .password
        return HStack(spacing: 12) {
            Image(systemName: "lock.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isFocused ? Color("PangyiAccent") : .secondary)
                .frame(width: 20)

            Group {
                if showPassword {
                    TextField(placeholder, text: $password)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } else {
                    SecureField(placeholder, text: $password)
                }
            }
            .font(.body)
            .focused($focusedField, equals: .password)

            Button {
                showPassword.toggle()
            } label: {
                Image(systemName: showPassword ? "eye.slash.fill" : "eye.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(showPassword ? (ru ? "Скрыть пароль" : "隐藏密码") : (ru ? "Показать пароль" : "显示密码"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .background(
            Color(.tertiarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    isFocused ? Color("PangyiAccent").opacity(0.85) : Color.primary.opacity(0.06),
                    lineWidth: isFocused ? 1.5 : 1
                )
        )
        .animation(.easeOut(duration: 0.18), value: isFocused)
    }

    // MARK: - Personalization Card (Register)

    private var personalizeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(ru ? "Выберите русский аватар" : "挑一个俄风专属头像")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(selectedAvatar.title(ru: ru))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(Color("PangyiAccent"))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(PangyiAvatar.allCases) { av in
                        let picked = selectedAvatar == av
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                selectedAvatar = av
                            }
                            if AppPreferencesStore.load().hapticsEnabled {
                                UISelectionFeedbackGenerator().selectionChanged()
                            }
                        } label: {
                            Text(av.emoji)
                                .font(.title2)
                                .frame(width: 48, height: 48)
                                .background(
                                    picked ? Color("PangyiAccent").opacity(0.20) : Color(.tertiarySystemGroupedBackground),
                                    in: Circle()
                                )
                                .overlay(
                                    Circle().strokeBorder(
                                        picked ? Color("PangyiAccent") : Color.clear,
                                        lineWidth: 2
                                    )
                                )
                                .scaleEffect(picked ? 1.08 : 1.0)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 2)
            }

            Text(ru ? "Ваша цель в русском" : "你的俄语主攻目标")
                .font(.subheadline.weight(.semibold))
                .padding(.top, 2)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(PangyiStudyGoal.selectableGoals) { goal in
                        let picked = selectedGoal == goal
                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) {
                                selectedGoal = goal
                            }
                        } label: {
                            Text(goal.title(ru: ru))
                                .font(.caption.weight(picked ? .bold : .medium))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 8)
                                .background(
                                    picked ? Color("PangyiAccent") : Color(.tertiarySystemGroupedBackground),
                                    in: Capsule()
                                )
                                .foregroundStyle(picked ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(18)
        .background(
            Color(.secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.25 : 0.05), radius: 16, y: 6)
    }

    // MARK: - Error Pill & Submit CTA

    private func errorPill(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.circle.fill")
                .foregroundStyle(.red)
            Text(message)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.red.opacity(0.25), lineWidth: 1)
        )
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var primarySubmitButton: some View {
        Button {
            focusedField = nil
            Task {
                let ok: Bool
                if mode == .login {
                    ok = await account.login(identifier: identifier, password: password, ru: ru)
                } else {
                    ok = await account.register(
                        username: username,
                        email: email,
                        password: password,
                        displayName: displayName,
                        avatar: selectedAvatar,
                        goal: selectedGoal,
                        mottoRu: mottoRu,
                        ru: ru
                    )
                }
                if ok {
                    if AppPreferencesStore.load().hapticsEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    dismiss()
                } else if AppPreferencesStore.load().hapticsEnabled {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
            }
        } label: {
            HStack(spacing: 8) {
                if account.isBusy {
                    ProgressView()
                        .tint(.white)
                }
                Text(mode == .login
                     ? (ru ? "Войти в аккаунт" : "立即登录")
                     : (ru ? "Создать аккаунт и начать путь" : "立即注册 · 登车自习榜"))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                LinearGradient(
                    colors: canSubmit
                        ? [Color("PangyiAccent"), Color.indigo]
                        : [Color.gray.opacity(0.45), Color.gray.opacity(0.35)],
                    startPoint: .leading,
                    endPoint: .trailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .shadow(
                color: canSubmit ? Color("PangyiAccent").opacity(0.35) : .clear,
                radius: 14,
                y: 6
            )
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
    }

    private var guestSkipButton: some View {
        Button {
            dismiss()
        } label: {
            Text(ru ? "Продолжить как гость" : "暂不登录，先以游客体验")
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Luxury Profile Editor Sheet (Live Boarding Pass Preview)

struct ProfileEditorSheetView: View {
    @EnvironmentObject private var account: AccountSessionObservable
    @Environment(\.dismiss) private var dismiss
    let ru: Bool

    @State private var displayName = ""
    @State private var selectedAvatar: PangyiAvatar = .matryoshka
    @State private var selectedGoal: PangyiStudyGoal = .cet4
    @State private var mottoRu = PangyiRussianMottos.all[0].ruStressed
    @State private var isAnonymous = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    liveBoardingPassPreview
                    avatarGridCard
                    detailsCard
                    privacyCard

                    if let err = account.errorMessage {
                        Text(err)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Карточка участника" : "编辑俄语名片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Отмена" : "取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Сохранить" : "保存") {
                        Task {
                            let ok = await account.updateProfile(
                                displayName: displayName,
                                avatar: selectedAvatar,
                                goal: selectedGoal,
                                mottoRu: mottoRu,
                                isAnonymous: isAnonymous,
                                ru: ru
                            )
                            if ok {
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                                dismiss()
                            }
                        }
                    }
                    .fontWeight(.semibold)
                    .disabled(account.isBusy || displayName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if let u = account.session?.user {
                    displayName = u.displayName
                    selectedAvatar = u.avatar
                    selectedGoal = u.goal
                    mottoRu = u.mottoRu
                    isAnonymous = u.isAnonymousOnBoard
                }
            }
        }
    }

    private var liveBoardingPassPreview: some View {
        HStack(spacing: 14) {
            Text(selectedAvatar.emoji)
                .font(.system(size: 38))
                .frame(width: 60, height: 60)
                .background(.white.opacity(0.16), in: Circle())
                .overlay(Circle().strokeBorder(.yellow.opacity(0.55), lineWidth: 1.5))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(displayName.isEmpty ? (ru ? "Участник" : "旁译俄语学子") : displayName)
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(selectedGoal.title(ru: ru))
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(.white.opacity(0.16), in: Capsule())
                        .foregroundStyle(.yellow)
                }
                Text("\(account.currentStation.emoji) \(account.currentStation.name(ru: ru))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white.opacity(0.85))
                Text("«\(mottoRu)»")
                    .font(.caption2)
                    .italic()
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.17, blue: 0.31), Color(red: 0.22, green: 0.24, blue: 0.44)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private var avatarGridCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Русский аватар" : "俄风趣味头像")
                .font(.subheadline.weight(.semibold))

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(PangyiAvatar.allCases) { av in
                    let picked = selectedAvatar == av
                    Button {
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.72)) {
                            selectedAvatar = av
                        }
                        if AppPreferencesStore.load().hapticsEnabled {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                    } label: {
                        VStack(spacing: 4) {
                            Text(av.emoji)
                                .font(.title2)
                                .frame(width: 48, height: 48)
                                .background(
                                    picked ? Color("PangyiAccent").opacity(0.22) : Color(.tertiarySystemGroupedBackground),
                                    in: Circle()
                                )
                                .overlay(
                                    Circle().strokeBorder(picked ? Color("PangyiAccent") : .clear, lineWidth: 2)
                                )
                            Text(av.title(ru: ru))
                                .font(.caption2)
                                .lineLimit(1)
                                .foregroundStyle(picked ? Color("PangyiAccent") : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var detailsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ru ? "Никнейм" : "榜单昵称")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                TextField(ru ? "Никнейм" : "输入昵称", text: $displayName)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(ru ? "Цель обучения" : "主攻目标")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(PangyiStudyGoal.selectableGoals) { goal in
                            let picked = selectedGoal == goal
                            Button {
                                selectedGoal = goal
                            } label: {
                                Text(goal.title(ru: ru))
                                    .font(.caption.weight(picked ? .bold : .medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(picked ? Color("PangyiAccent") : Color(.tertiarySystemGroupedBackground), in: Capsule())
                                    .foregroundStyle(picked ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ru ? "Девиз на русском" : "俄语学习宣言")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        if let pick = PangyiRussianMottos.all.randomElement() {
                            mottoRu = pick.ruStressed
                        }
                    } label: {
                        Label(ru ? "Случайная" : "随机换一句", systemImage: "dice")
                            .font(.caption.weight(.semibold))
                    }
                }
                TextField("Терпе́ние и труд всё перетру́т", text: $mottoRu)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var privacyCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle(ru ? "Режим невидимки в рейтинге" : "榜单隐身模式", isOn: $isAnonymous)
                .font(.subheadline.weight(.medium))
            Text(ru
                 ? "Ваши часы и станция сохраняются, но другие участники не увидят вас в общем списке."
                 : "开启后你的学时与西伯利亚段位照常记录，但不会出现在其他人的公开榜单中。")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}


// MARK: - Unified Leaderboard Privacy Settings (我的 → 隐私设置 → 公开参与学习排行榜)

struct LeaderboardPrivacySettingsView: View {
    @EnvironmentObject private var account: AccountSessionObservable
    let ru: Bool

    @State private var isPublicOnBoard: Bool = false
    @State private var showEnableConfirm = false
    @State private var isSaving = false
    @State private var statusMessage: String?
    @State private var isErrorState = false

    private var currentUser: AuthUserProfile? { account.session?.user }

    var body: some View {
        List {
            Section {
                Toggle(isOn: Binding(
                    get: { isPublicOnBoard },
                    set: { newValue in
                        if newValue {
                            showEnableConfirm = true
                        } else {
                            Task { await commitPrivacyChange(false) }
                        }
                    }
                )) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ru ? "Участвовать в открытых рейтингах" : "公开参与学习排行榜")
                            .font(.body.weight(.semibold))
                        Text(
                            ru
                                ? "По умолчанию отключено. Вы сами решаете, показывать ли профиль в рейтингах."
                                : "默认关闭，仅在你明确开启后才会在公开排行榜中展示。"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                }
                .disabled(isSaving || currentUser == nil)

                Text(
                    ru
                        ? "Если включить эту настройку, ваше публичное имя, аватар и учебные результаты будут отображаться в рейтингах. После отключения вы скроетесь из всех открытых рейтингов, а личный прогресс обучения сохранится."
                        : "开启后，你的公开昵称、头像及相关学习成绩将显示在排行榜中。关闭后，你将从所有公开排行榜中隐藏，个人学习记录不受影响。"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.vertical, 2)

                if isSaving {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(ru ? "Сохраняем настройку на сервере…" : "正在保存至云端…")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } else if let statusMessage {
                    Label(
                        statusMessage,
                        systemImage: isErrorState ? "exclamationmark.triangle.fill" : "checkmark.circle.fill"
                    )
                    .font(.caption)
                    .foregroundStyle(isErrorState ? .red : .green)
                }
            } header: {
                Text(ru ? "Настройки приватности" : "隐私设置")
            }

            if let user = currentUser {
                Section {
                    HStack(spacing: 12) {
                        Text(user.avatar.emoji)
                            .font(.system(size: 30))
                            .frame(width: 46, height: 46)
                            .background(Color.accentColor.opacity(0.12), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            Text(user.displayName)
                                .font(.headline)
                            Text(ru ? "Цель: \(user.goal.title(ru: true))" : "学习目标：\(user.goal.title(ru: false))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(
                                isPublicOnBoard
                                    ? (ru ? "Статус: открыто для рейтингов" : "当前状态：已公开参与排行榜")
                                    : (ru ? "Статус: скрыто из всех рейтингов" : "当前状态：已从所有公开排行榜隐藏")
                            )
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isPublicOnBoard ? .green : .secondary)
                        }
                    }
                    .padding(.vertical, 4)

                    Text(
                        ru
                            ? "Почта, телефон, логин, идентификатор устройства и личные заметки никогда не публикуются."
                            : "仅展示上述公开昵称、头像与学习成绩；你的邮箱、手机号、登录账号、设备标识及私人笔记绝不会公开。"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                } header: {
                    Text(ru ? "Предпросмотр публичного профиля" : "公开资料预览")
                }
            } else {
                Section {
                    Text(ru ? "Войдите в аккаунт, чтобы управлять видимостью в рейтингах." : "登录后即可管理跨设备同步的排行榜隐私设置。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(ru ? "Приватность" : "隐私设置")
        .onAppear {
            isPublicOnBoard = currentUser?.isLeaderboardPublic ?? false
        }
        .alert(
            ru ? "Открыть участие в рейтингах?" : "确认公开参与学习排行榜？",
            isPresented: $showEnableConfirm
        ) {
            Button(ru ? "Отмена" : "取消", role: .cancel) {
                isPublicOnBoard = currentUser?.isLeaderboardPublic ?? false
            }
            Button(ru ? "Подтвердить и включить" : "确认开启") {
                Task { await commitPrivacyChange(true) }
            }
        } message: {
            Text(
                ru
                    ? "После подтверждения ваше публичное имя, аватар и учебные результаты появятся в открытых рейтингах. Вы можете отключить это в любой момент."
                    : "开启后，你的公开昵称、头像及相关学习成绩将显示在排行榜中。你可以随时关闭以立即隐藏。"
            )
        }
    }

    private func commitPrivacyChange(_ nextValue: Bool) async {
        isSaving = true
        statusMessage = nil
        isErrorState = false
        let result = await account.updateLeaderboardPrivacy(leaderboardPublic: nextValue, ru: ru)
        isSaving = false
        switch result {
        case .success(let savedValue):
            isPublicOnBoard = savedValue
            isErrorState = false
            statusMessage = savedValue
                ? (ru ? "Сохранено: профиль открыт для рейтингов." : "已保存：已开启公开参与学习排行榜。")
                : (ru ? "Сохранено: вы скрыты из всех открытых рейтингов." : "已保存：已立即从所有公开排行榜隐藏，个人记录不受影响。")
        case .failure:
            // Revert to last verified state; never fake success!
            isPublicOnBoard = currentUser?.isLeaderboardPublic ?? false
            isErrorState = true
            statusMessage = ru
                ? "Ошибка сети: не удалось сохранить настройку. Прежнее состояние сохранено."
                : "网络异常，保存失败（未生效，已恢复原状态）。请检查网络后重试。"
        }
    }
}
