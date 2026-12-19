import SwiftUI
import UIKit
import PangyiCore

@MainActor
final class AccountSessionObservable: ObservableObject {
    @Published var session: AuthSessionPayload?
    @Published var isBusy = false
    @Published var errorMessage: String?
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
        guard let token = session?.token else { return }
        let delta = focusTracker.consumePendingSyncSeconds()
        guard delta > 0 else { return }
        do {
            let res = try await api.sendStudyHeartbeat(
                token: token,
                deltaSeconds: delta,
                activity: activeActivity
            )
            if let existing = session {
                let updated = AuthSessionPayload(token: existing.token, user: existing.user, stats: res.stats)
                session = updated
                AuthSessionStore.save(updated)
            }
        } catch {
            focusTracker.restorePendingSyncSeconds(delta)
        }
    }

    func refreshMe() async {
        guard !Self.isUITestMode, let token = session?.token else { return }
        do {
            let me = try await api.fetchCurrentAccount(token: token)
            let updated = AuthSessionPayload(token: token, user: me.user, stats: me.stats)
            session = updated
            AuthSessionStore.save(updated)
        } catch AuthAPIError.service(.authorization) {
            logout()
        } catch {
            // Keep cached session offline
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
        defer { isBusy = false }

        do {
            let payload = try await api.registerAccount(
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                email: email.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password,
                displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                avatarId: avatar.rawValue,
                studyGoal: goal.rawValue,
                mottoRu: mottoRu.trimmingCharacters(in: .whitespacesAndNewlines),
                guestFocusSeconds: focusTracker.todaySeconds()
            )
            session = payload
            AuthSessionStore.save(payload)
            _ = focusTracker.consumePendingSyncSeconds()
            return true
        } catch let err as AuthAPIError {
            errorMessage = err.message(ru: ru)
            return false
        } catch {
            errorMessage = ru ? "Не удалось зарегистрироваться. Попробуйте позже." : "注册失败，请稍后重试。"
            return false
        }
    }

    func login(identifier: String, password: String, ru: Bool) async -> Bool {
        isBusy = true
        errorMessage = nil
        defer { isBusy = false }

        do {
            let payload = try await api.loginAccount(
                identifier: identifier.trimmingCharacters(in: .whitespacesAndNewlines),
                password: password
            )
            session = payload
            AuthSessionStore.save(payload)
            await flushPendingHeartbeatIfLoggedIn()
            return true
        } catch let err as AuthAPIError {
            errorMessage = err.message(ru: ru)
            return false
        } catch {
            errorMessage = ru ? "Не удалось войти. Проверьте сеть." : "登录失败，请检查网络后重试。"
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

        do {
            let me = try await api.updateAccountProfile(
                token: current.token,
                displayName: displayName.trimmingCharacters(in: .whitespacesAndNewlines),
                avatarId: avatar.rawValue,
                studyGoal: goal.rawValue,
                mottoRu: mottoRu.trimmingCharacters(in: .whitespacesAndNewlines),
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

    func logout() {
        session = nil
        AuthSessionStore.clear()
        errorMessage = nil
    }
}

// MARK: - Login / Register Sheet

struct AuthSheetView: View {
    @EnvironmentObject private var account: AccountSessionObservable
    @Environment(\.dismiss) private var dismiss
    let ru: Bool

    enum Mode: Int, CaseIterable {
        case login = 0
        case register = 1
    }

    @State private var mode: Mode = .register
    @State private var identifier = ""
    @State private var username = ""
    @State private var email = ""
    @State private var password = ""
    @State private var displayName = ""
    @State private var selectedAvatar: PangyiAvatar = .cosmonaut
    @State private var selectedGoal: PangyiStudyGoal = .cet4
    @State private var mottoRu = PangyiRussianMottos.all[0].ruStressed

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 10) {
                            Text(selectedAvatar.emoji)
                                .font(.system(size: 40))
                                .frame(width: 56, height: 56)
                                .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                            VStack(alignment: .leading, spacing: 3) {
                                Text(ru ? "Панъи · Клуб учёбы" : "旁译俄语 · 账号与风云榜")
                                    .font(.headline)
                                Text(ru ? "Войдите, чтобы участвовать в Транссибирской лиге и сохранять часы учёбы." : "登录后即可加入西伯利亚自习风云榜，实时同步有效学时与段位。")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if account.todayFocusSeconds >= 60 && mode == .register {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .foregroundStyle(Color("PangyiAccent"))
                                Text(ru
                                     ? "Локальные \(account.todayFocusSeconds / 60) мин сегодня перенесутся автоматически."
                                     : "注册后将自动把你本机今天已学的 \(account.todayFocusSeconds / 60) 分钟无损同步上云！")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color("PangyiAccent").opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.vertical, 4)

                    Picker("", selection: $mode) {
                        Text(ru ? "Регистрация" : "注册新账号").tag(Mode.register)
                        Text(ru ? "Вход" : "已有账号登录").tag(Mode.login)
                    }
                    .pickerStyle(.segmented)
                    .onChange(of: mode) { _, _ in
                        account.errorMessage = nil
                    }
                }

                if mode == .login {
                    Section(ru ? "Данные входа" : "账号信息") {
                        TextField(ru ? "Логин или email" : "用户名或邮箱", text: $identifier)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField(ru ? "Пароль" : "密码", text: $password)
                    }
                } else {
                    Section(ru ? "Создание аккаунта" : "基础注册信息") {
                        TextField(ru ? "Логин (3–24 латинских символа)" : "用户名（3–24位字母/数字/_）", text: $username)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField(ru ? "Никнейм в рейтинге (необязательно)" : "榜单昵称（选填，支持中文/俄文）", text: $displayName)
                        TextField(ru ? "Email (необязательно)" : "邮箱（选填）", text: $email)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        SecureField(ru ? "Пароль (от 6 символов)" : "设置密码（至少 6 位）", text: $password)
                    }

                    Section(ru ? "Аватар и цель" : "挑一个俄风头像与学习目标") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(PangyiAvatar.allCases) { av in
                                    Button {
                                        selectedAvatar = av
                                    } label: {
                                        VStack(spacing: 4) {
                                            Text(av.emoji)
                                                .font(.title2)
                                                .frame(width: 46, height: 46)
                                                .background(
                                                    selectedAvatar == av
                                                    ? Color("PangyiAccent").opacity(0.22)
                                                    : Color(.secondarySystemFill),
                                                    in: Circle()
                                                )
                                                .overlay(
                                                    Circle()
                                                        .stroke(
                                                            selectedAvatar == av ? Color("PangyiAccent") : .clear,
                                                            lineWidth: 2
                                                        )
                                                )
                                            Text(av.title(ru: ru))
                                                .font(.caption2)
                                                .lineLimit(1)
                                                .foregroundStyle(selectedAvatar == av ? Color("PangyiAccent") : .secondary)
                                        }
                                        .frame(width: 66)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }

                        Picker(ru ? "Цель обучения" : "当前俄语目标", selection: $selectedGoal) {
                            ForEach(PangyiStudyGoal.selectableGoals) { goal in
                                Text(goal.title(ru: ru)).tag(goal)
                            }
                        }
                    }
                }

                if let err = account.errorMessage {
                    Section {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .font(.subheadline)
                            .foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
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
                            }
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if account.isBusy {
                                ProgressView()
                                    .padding(.trailing, 6)
                            }
                            Text(mode == .login
                                 ? (ru ? "Войти" : "立即登录")
                                 : (ru ? "Создать аккаунт и вступить в лигу" : "注册并登车西伯利亚自习榜"))
                                .font(.headline)
                            Spacer()
                        }
                    }
                    .disabled(account.isBusy || password.count < 6 || (mode == .login ? identifier.trimmingCharacters(in: .whitespaces).isEmpty : username.trimmingCharacters(in: .whitespaces).count < 3))
                }
            }
            .navigationTitle(mode == .login ? (ru ? "Вход" : "登录旁译账号") : (ru ? "Регистрация" : "注册旁译账号"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Позже" : "先逛逛") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Profile Editor Sheet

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
            Form {
                Section(ru ? "Выберите аватар" : "俄风趣味头像") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(PangyiAvatar.allCases) { av in
                            Button {
                                selectedAvatar = av
                            } label: {
                                VStack(spacing: 4) {
                                    Text(av.emoji)
                                        .font(.title2)
                                        .frame(width: 48, height: 48)
                                        .background(
                                            selectedAvatar == av
                                            ? Color("PangyiAccent").opacity(0.22)
                                            : Color(.secondarySystemFill),
                                            in: Circle()
                                        )
                                        .overlay(
                                            Circle().stroke(selectedAvatar == av ? Color("PangyiAccent") : .clear, lineWidth: 2)
                                        )
                                    Text(av.title(ru: ru))
                                        .font(.caption2)
                                        .lineLimit(1)
                                        .foregroundStyle(selectedAvatar == av ? Color("PangyiAccent") : .secondary)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                }

                Section(ru ? "Профиль в рейтинге" : "风云榜名片") {
                    TextField(ru ? "Никнейм" : "榜单昵称", text: $displayName)
                    Picker(ru ? "Цель" : "学习目标", selection: $selectedGoal) {
                        ForEach(PangyiStudyGoal.selectableGoals) { goal in
                            Text(goal.title(ru: ru)).tag(goal)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(ru ? "Девиз на русском" : "俄语学习宣言")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField("Терпе́ние и труд всё перетру́т", text: $mottoRu)
                        Button {
                            if let pick = PangyiRussianMottos.all.randomElement() {
                                mottoRu = pick.ruStressed
                            }
                        } label: {
                            Label(ru ? "Случайная русская пословица" : "🎲 随机一句经典俄语座右铭", systemImage: "dice")
                                .font(.caption.weight(.medium))
                        }
                    }
                }

                Section(footer: Text(ru
                                     ? "В режиме невидимки ваш прогресс синхронизируется, но другие участники не увидят вас в публичном списке."
                                     : "开启隐身模式后，你的云端学习时长和铁路段位照常同步，但不会出现在其他人的公开排行榜中。")) {
                    Toggle(ru ? "Скрыть меня в публичном рейтинге" : "榜单隐身模式", isOn: $isAnonymous)
                }

                if let err = account.errorMessage {
                    Section {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(ru ? "Редактировать профиль" : "编辑俄语名片")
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
}
