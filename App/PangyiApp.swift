import SwiftUI
import PangyiCore

@main
struct PangyiApp: App {
    @AppStorage("interfaceLanguage", store: PangyiApp.interfaceDefaults)
    private var interfaceLanguage = InterfaceLanguage.system
    private static let defaultAPIBaseURL: URL? = URL(string: "https://pangyi-ios-api.knm376870.workers.dev")
    private static let sharedAPI: APIClient = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            if ProcessInfo.processInfo.environment["PANGYI_TEST_TIMEOUT"] == "1" {
                let config = URLSessionConfiguration.ephemeral
                config.protocolClasses = [TranslationTimeoutFixture.self]
                return APIClient(baseURL: URL(string: "https://fixture.invalid"),
                                 session: URLSession(configuration: config))
            }
            if ProcessInfo.processInfo.environment["PANGYI_TEST_ALPHABET"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_GRAMMAR"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_WORDBOOKS"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_MORPHOLOGY"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_LISTENING"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_READING"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_SPEAKING"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_EXAMS"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_LEXICON"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_ASSIST"] == "1" ||
                ProcessInfo.processInfo.environment["PANGYI_TEST_RESOURCES"] == "1" {
                let config = URLSessionConfiguration.ephemeral
                config.protocolClasses = [CourseFixture.self]
                return APIClient(baseURL: URL(string: "https://fixture.invalid"),
                                 session: URLSession(configuration: config))
            }
            return APIClient(baseURL: nil)
        }
        #endif
        let raw = (Bundle.main.object(forInfoDictionaryKey: "PangyiAPIBaseURL") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolved = (raw.flatMap { value -> URL? in
            guard !value.isEmpty, !value.contains("$("),
                  let url = URL(string: value), url.scheme == "https", url.host != nil else {
                return nil
            }
            return url
        }) ?? PangyiApp.defaultAPIBaseURL
        let protocols: [AnyClass] = [OfflineCourseFallbackProtocol.self]
        return APIClient(
            baseURL: resolved,
            session: APIClient.makeSecureSession(protocolClasses: protocols)
        )
    }()
    private let studyRepository: StudyRepository = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            return StudyRepository(persistence: InMemoryStudyPersistence())
        }
        #endif
        return StudyRepository()
    }()

    private static let interfaceDefaults: UserDefaults = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1",
           let defaults = UserDefaults(suiteName: "PangyiUITest") {
            defaults.set(InterfaceLanguage.chinese.rawValue, forKey: "interfaceLanguage")
            return defaults
        }
        #endif
        return .standard
    }()

    @StateObject private var grammar = GrammarSession()
    @StateObject private var wordBooks = WordBooksSession()
    @StateObject private var morphology = MorphologySession()
    @StateObject private var listening = ListeningSession()
    @StateObject private var reading = ReadingSession()
    @StateObject private var speaking = SpeakingSession()
    @StateObject private var exams = ExamsSession()
    @StateObject private var studyLoop = StudyLoopSession()
    @StateObject private var lexiconExtensions = LexiconExtensionsSession()
    @StateObject private var assist = AssistSession()
    @StateObject private var resources = ResourcesSession()
    private let api: APIClient = PangyiApp.sharedAPI
    @StateObject private var appPrefs = AppPreferencesObservable()
    @StateObject private var accountSession = AccountSessionObservable(api: PangyiApp.sharedAPI)
    @StateObject private var proManager = ProMembershipManager(api: PangyiApp.sharedAPI)
    @State private var tab = "translate"
    @State private var routes: [String: [LearningRoute]] = [:]

    private func stack<Content: View>(_ key: String, @ViewBuilder content: @escaping () -> Content) -> some View {
        let path = Binding<[LearningRoute]>(
            get: { routes[key] ?? [] },
            set: { routes[key] = $0 }
        )
        return LearningStack(path: path, openTab: { destination in
            let target = destination == "dictionary" ? "translate" : destination
            routes[target] = []
            tab = target
        }, api: api, store: studyRepository, wordBooks: wordBooks, grammar: grammar, morphology: morphology, listening: listening, reading: reading, speaking: speaking, exams: exams, studyLoop: studyLoop, lexiconExtensions: lexiconExtensions, assist: assist, resources: resources, content: content)
    }

    var body: some Scene {
        WindowGroup {
            TabView(selection: $tab) {
                stack("translate") {
                    StudyHome(store: studyRepository, api: api) { destination in
                        let target = destination == "dictionary" ? "translate" : destination
                        routes[target] = []
                        tab = target
                    }
                }
                .tag("translate")
                .tabItem { Label("tab.home", systemImage: "house.fill") }

                stack("learn") {
                    LearningDashboardView(store: studyRepository, api: api)
                }
                .tag("learn")
                .tabItem { Label("tab.learn", systemImage: "books.vertical.fill") }

                stack("review") {
                    ReviewScreen(api: api, studyRepository: studyRepository)
                }
                .tag("review")
                .tabItem { Label("tab.review", systemImage: "calendar") }

                stack("profile") {
                    SettingsScreen(language: $interfaceLanguage, api: api,
                                   studyRepository: studyRepository, appPrefs: appPrefs)
                }
                .tag("profile")
                .tabItem { Label("tab.profile", systemImage: "person.crop.circle") }
            }
            .tint(Color("PangyiAccent"))
            .preferredColorScheme(appPrefs.preferredColorScheme)
            .dynamicTypeSize(appPrefs.dynamicTypeSize)
            .environment(\.locale, interfaceLanguage.locale)
            .environmentObject(accountSession)
            .environmentObject(proManager)
            .onChange(of: tab) { _, newTab in
                switch newTab {
                case "translate": accountSession.recordActivity(.lookup)
                case "review": accountSession.recordActivity(.review)
                default: accountSession.recordActivity(.general)
                }
            }
            .onChange(of: accountSession.session?.token) { _, newToken in
                Task {
                    if let token = ProEntitlementStore.cloudBearerToken(newToken) {
                        await proManager.refreshAll(bearerToken: token)
                    } else {
                        proManager.clearCloudOnLogout()
                    }
                }
            }
            .task {
                accountSession.recordActivity(.general)
                await accountSession.refreshMe()
                await proManager.refreshAll(
                    bearerToken: ProEntitlementStore.cloudBearerToken(accountSession.session?.token)
                )
            }
        }
    }
}

enum InterfaceLanguage: String, CaseIterable, Identifiable {
    case system, chinese, russian
    var id: String { rawValue }

    var locale: Locale {
        switch self {
        case .system: .autoupdatingCurrent
        case .chinese: Locale(identifier: "zh-Hans")
        case .russian: Locale(identifier: "ru")
        }
    }

    var label: LocalizedStringKey {
        switch self {
        case .system: "language.system"
        case .chinese: "language.chinese"
        case .russian: "language.russian"
        }
    }
}

@MainActor
final class AppPreferencesObservable: ObservableObject {
    @Published var prefs: AppPreferences {
        didSet {
            AppPreferencesStore.save(prefs)
        }
    }

    init() {
        self.prefs = AppPreferencesStore.load()
    }

    var preferredColorScheme: ColorScheme? {
        switch prefs.theme {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    var dynamicTypeSize: DynamicTypeSize {
        switch prefs.fontScale {
        case .standard: return .large
        case .large: return .xxLarge
        case .extraLarge: return .xxxLarge
        }
    }

    func reset() {
        prefs = AppPreferencesStore.reset()
    }
}

struct SettingsScreen: View {
    @Binding var language: InterfaceLanguage
    let api: APIClient
    let studyRepository: StudyRepository
    @ObservedObject var appPrefs: AppPreferencesObservable
    @StateObject private var previewSpeech = SpeechPlayer()
    @Environment(\.locale) private var locale
    @EnvironmentObject private var account: AccountSessionObservable
    @EnvironmentObject private var proManager: ProMembershipManager
    @State private var confirmsClear = false
    @State private var showAuthSheet = false
    @State private var showProfileEditor = false
    @State private var showProPaywall = false
    @State private var confirmsLogout = false
    @State private var confirmsDeleteAccount = false
    @State private var lexiconTotalCount = 0
    @State private var lookupHistoryCount = LookupHistoryStore.load().count
    @State private var simultaneousHistoryCount = SimultaneousHistoryStore.load().count
    @State private var voiceConversationCount = VoiceConversationHistoryStore.load().count
    @State private var hasCapturedMediaTexts = MediaLocalTextCleaner.hasAnyCapturedText()
    @State private var learnerProfile = LearnerProfileStore.load()

    private var isRussianUI: Bool {
        language == .russian || (language == .system && locale.language.languageCode?.identifier == "ru")
    }

    private var appVersionLabel: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "v\(short) (\(build))"
    }

    var body: some View {
        let savedItems = studyRepository.allItems()
        let mastered = savedItems.filter { $0.reviewState.streak >= 3 }.count
        let streak = StudyRecordsEngine.currentStreak(dates: StudyRecordsEngine.loadCheckInDates())
        let rank = EbbinghausReviewEngine.memoryRank(masteredCount: mastered, streakDays: streak)
        let lexiconTotal = lexiconTotalCount

        Form {
            Section {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color("PangyiAccent"), .indigo],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 48, height: 48)
                            Image(systemName: rank.iconName)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.white)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(isRussianUI ? "Паньи · \(rank.titleRu)" : "旁译俄语 · \(rank.titleZh)")
                                .font(.headline)
                            Text(isRussianUI ? "Полностью оффлайн-приватность" : rank.nextMilestoneZh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    HStack(spacing: 8) {
                        profileStatPill(
                            title: isRussianUI ? "Серия" : "连签",
                            value: isRussianUI ? "\(streak) дн." : "\(streak) 天",
                            tint: .orange
                        )
                        profileStatPill(
                            title: isRussianUI ? "Словарь" : "收藏",
                            value: "\(savedItems.count)",
                            tint: .blue
                        )
                        profileStatPill(
                            title: isRussianUI ? "Оффлайн-база" : "本地词库",
                            value: lexiconTotal >= 10000
                                ? (isRussianUI ? "\(lexiconTotal / 1000)K+" : "\(lexiconTotal / 10000)万+")
                                : "\(lexiconTotal)",
                            tint: .green
                        )
                    }
                }
                .padding(.vertical, 4)
            }

            Section(isRussianUI ? "Pangyi Pro" : "旁译 Pro 会员中心") {
                Button {
                    showProPaywall = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: proManager.isPro ? "crown.fill" : "sparkles")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                            .frame(width: 40, height: 40)
                            .background(
                                LinearGradient(
                                    colors: proManager.isPro
                                        ? [Color.orange, Color.pink]
                                        : [Color("PangyiAccent"), Color.teal],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text(proManager.isPro
                                 ? (isRussianUI ? "Pangyi Pro активен" : "旁译 Pro 会员生效中")
                                 : (isRussianUI ? "Открыть Pangyi Pro" : "升级旁译 Pro · 解锁全量权益"))
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.primary)
                            Text(proManager.isPro
                                 ? proManager.entitlement.formattedExpiry(ru: isRussianUI)
                                 : (isRussianUI
                                    ? "100 переводов/день · iOS ⇄ Android синхронизация"
                                    : "每日 100 次在线翻译 · 无限词典引擎 · 双端会员互通"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }
                .accessibilityIdentifier("settings.proMembership")
            }

            Section(isRussianUI ? "Язык интерфейса" : "界面语言") {
                Picker("settings.language", selection: $language) {
                ForEach(InterfaceLanguage.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
                .pickerStyle(.menu)
                .accessibilityIdentifier("settings.interfaceLanguage")
            }

            Section(isRussianUI ? "Настройки приложения" : "软件设置与离线词库") {
                NavigationLink {
                    AppPreferencesSettingsView(ru: isRussianUI, appPrefs: appPrefs, previewSpeech: previewSpeech)
                } label: {
                    Label(
                        isRussianUI ? "Настройки: тема, речь, Эббингауз" : "软件设置（主题 · 字号 · 语速 · 艾宾浩斯）",
                        systemImage: "slider.horizontal.3"
                    )
                }
                .accessibilityIdentifier("settings.appPreferences")

                NavigationLink {
                    OfflineLexiconManagerView(ru: isRussianUI)
                } label: {
                    Label(
                        isRussianUI ? "Управление оффлайн-словарями" : "离线词库包管理（21万词预装）",
                        systemImage: "books.vertical"
                    )
                }
                .accessibilityIdentifier("settings.offlineLexicon")
            }

            Section("settings.service") {
                Label(api.isConfigured ? "service.configured" : "service.unconfigured",
                      systemImage: api.isConfigured ? "network" : "network.slash")
                if api.isConfigured { ServiceCheck(api: api, ru: isRussianUI) }
                Text("settings.privacy").foregroundStyle(.secondary)
            }
            Section(isRussianUI ? "Профиль обучения" : "学习目标与水平") {
                Picker(isRussianUI ? "Уровень" : "当前水平", selection: $learnerProfile.level) {
                    ForEach(LearnerLevel.allCases) { level in
                        Text(level.title(ru: isRussianUI)).tag(level)
                    }
                }
                .accessibilityIdentifier("settings.learnerLevel")
                Picker(isRussianUI ? "Цель" : "学习目标", selection: $learnerProfile.goal) {
                    ForEach(LearnerGoal.allCases) { goal in
                        Text(goal.title(ru: isRussianUI)).tag(goal)
                    }
                }
                .accessibilityIdentifier("settings.learnerGoal")
                Stepper(value: $learnerProfile.dailyMinutes, in: 5...120, step: 5) {
                    Text(
                        isRussianUI
                            ? "Цель в день: \(learnerProfile.dailyMinutes) мин"
                            : "每日目标：\(learnerProfile.dailyMinutes) 分钟"
                    )
                }
                .accessibilityIdentifier("settings.dailyMinutes")
            }
            .onChange(of: learnerProfile) {
                var updated = learnerProfile
                updated.isOnboarded = true
                LearnerProfileStore.save(updated)
            }
            Section(isRussianUI ? "Локальные учебные данные" : "本机练习数据") {
                Text(
                    isRussianUI
                        ? "Избранное, ошибки, прогресс по грамматике, прогресс по словарям и история поиска хранятся только на этом телефоне и не загружаются на сервер. Вход в аккаунт не требуется."
                        : "收藏、错题、语法进度、词书进度、查词历史都只保存在这台手机本地，不会上传服务器，也不需要登录账号。"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)

                Button(role: .destructive) {
                    LookupHistoryStore.clear()
                    TutorHistoryStore.clear()
                    lookupHistoryCount = 0
                } label: {
                    Text(
                        isRussianUI
                            ? "Очистить историю поиска и вопросов (\(lookupHistoryCount))"
                            : "清空查词与问答历史（查词 \(lookupHistoryCount) 条）"
                    )
                }
                .disabled(lookupHistoryCount == 0 && TutorHistoryStore.load().isEmpty)
                .accessibilityIdentifier("settings.clearLookupHistory")

                Button(role: .destructive) {
                    SimultaneousHistoryStore.clear()
                    simultaneousHistoryCount = 0
                } label: {
                    Text(
                        isRussianUI
                            ? "Очистить субтитры синхронного перевода (\(simultaneousHistoryCount))"
                            : "清空同声传译本机记录（当前 \(simultaneousHistoryCount) 条）"
                    )
                }
                .disabled(simultaneousHistoryCount == 0)
                .accessibilityIdentifier("settings.clearSimultaneousHistory")

                Button(role: .destructive) {
                    VoiceConversationHistoryStore.clear()
                    voiceConversationCount = 0
                } label: {
                    Text(
                        isRussianUI
                            ? "Очистить историю голосового перевода (\(voiceConversationCount))"
                            : "清空语音对译本机记录（当前 \(voiceConversationCount) 条）"
                    )
                }
                .disabled(voiceConversationCount == 0)
                .accessibilityIdentifier("settings.clearVoiceConversationHistory")

                Button(role: .destructive) {
                    MediaLocalTextCleaner.clearAllCapturedTexts()
                    hasCapturedMediaTexts = false
                } label: {
                    Text(
                        isRussianUI
                            ? "Очистить распознанный текст фото/документов/медиа"
                            : "清空拍照、文档、音视频留下的文字"
                    )
                }
                .disabled(!hasCapturedMediaTexts)
                .accessibilityIdentifier("settings.clearMediaCapturedTexts")
            }
            Section(isRussianUI ? "Аккаунт и Транссибирский рейтинг" : "旁译账号与西伯利亚自习风云榜") {
                if let user = account.session?.user {
                    HStack(spacing: 12) {
                        Text(user.avatar.emoji)
                            .font(.system(size: 32))
                            .frame(width: 48, height: 48)
                            .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(user.displayName)
                                    .font(.headline)
                                Text("@\(user.username)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Text("\(account.currentStation.emoji) \(account.currentStation.name(ru: isRussianUI))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color("PangyiAccent"))
                            Text(isRussianUI
                                 ? "Сегодня: \(StudyArenaFallbackBuilder.formatDuration(account.effectiveTodaySeconds, ru: true)) · Цель: \(user.goal.title(ru: true))"
                                 : "今日有效学时 \(StudyArenaFallbackBuilder.formatDuration(account.effectiveTodaySeconds, ru: false)) · 目标：\(user.goal.title(ru: false))")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 4)

                    NavigationLink(value: LearningRoute.feature("ranking")) {
                        Label(
                            isRussianUI ? "Открыть Транссибирский рейтинг" : "进入西伯利亚自习风云榜",
                            systemImage: "trophy.fill"
                        )
                        .foregroundStyle(Color("PangyiAccent"))
                    }

                    Button {
                        showProfileEditor = true
                    } label: {
                        Label(
                            isRussianUI ? "Редактировать аватар и девиз" : "编辑俄风头像、目标与宣言",
                            systemImage: "person.text.rectangle"
                        )
                    }

                    NavigationLink {
                        LeaderboardPrivacySettingsView(ru: isRussianUI)
                            .environmentObject(account)
                    } label: {
                        Label(
                            isRussianUI ? "Настройки приватности" : "隐私设置",
                            systemImage: "hand.raised.fill"
                        )
                    }

                    Button(role: .destructive) {
                        confirmsLogout = true
                    } label: {
                        Label(isRussianUI ? "Выйти из аккаунта" : "退出当前账号", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    .confirmationDialog(
                        isRussianUI ? "Выйти из аккаунта?" : "确定退出当前账号？",
                        isPresented: $confirmsLogout,
                        titleVisibility: .visible
                    ) {
                        Button(isRussianUI ? "Выйти" : "退出登录", role: .destructive) {
                            account.logout()
                        }
                    }

                    Button(role: .destructive) {
                        confirmsDeleteAccount = true
                    } label: {
                        Label(
                            isRussianUI ? "Удалить аккаунт навсегда" : "永久注销账号",
                            systemImage: "person.crop.circle.badge.xmark"
                        )
                    }
                    .disabled(account.isBusy)
                    .confirmationDialog(
                        isRussianUI
                            ? "Удалить аккаунт и все данные рейтинга без возможности восстановления?"
                            : "永久注销账号后，您的云端与本机账号信息将被彻底清除且无法恢复，确定继续吗？",
                        isPresented: $confirmsDeleteAccount,
                        titleVisibility: .visible
                    ) {
                        Button(
                            isRussianUI ? "Подтвердить удаление" : "确认永久注销",
                            role: .destructive
                        ) {
                            Task { _ = await account.deleteCurrentAccount(ru: isRussianUI) }
                        }
                    }

                    if let accountError = account.errorMessage, !accountError.isEmpty {
                        Label(accountError, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isRussianUI ? "Гостевой режим" : "当前为游客模式（本地学时自动记录中）")
                            .font(.subheadline.weight(.semibold))
                        Text(isRussianUI
                             ? "Войдите, чтобы участвовать в Транссибирском рейтинге времени учёбы и сохранять прогресс."
                             : "注册或登录旁译账号后，即可登车西伯利亚自习风云榜，无损同步本机已学时长与段位。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)

                    Button {
                        showAuthSheet = true
                    } label: {
                        Label(
                            isRussianUI ? "Войти или зарегистрироваться" : "登录 / 注册旁译账号",
                            systemImage: "person.crop.circle.badge.plus"
                        )
                        .font(.subheadline.weight(.semibold))
                    }

                    NavigationLink(value: LearningRoute.feature("ranking")) {
                        Label(
                            isRussianUI ? "Посмотреть Транссибирский рейтинг" : "先逛西伯利亚自习风云榜",
                            systemImage: "trophy"
                        )
                    }
                }
            }
            Section(isRussianUI ? "Правовая информация и поддержка" : "法律合规、订阅管理与关于旁译") {
                if let websiteURL = URL(string: BillingLegalLinks.default.website) {
                    Link(destination: websiteURL) {
                        Label(isRussianUI ? "Официальный сайт Pangyi" : "旁译俄语官方网站", systemImage: "globe")
                    }
                }
                if let manageURL = URL(string: BillingLegalLinks.appleManageSubscriptions) {
                    Link(destination: manageURL) {
                        Label(isRussianUI ? "Управление подписками Apple" : "管理 Apple 订阅与续费", systemImage: "creditcard.fill")
                    }
                }
                if let privacyURL = URL(string: BillingLegalLinks.default.privacyPolicy) {
                    Link(destination: privacyURL) {
                        Label(isRussianUI ? "Политика конфиденциальности" : "隐私政策", systemImage: "checkmark.shield.fill")
                    }
                }
                if let termsURL = URL(string: BillingLegalLinks.default.termsOfService) {
                    Link(destination: termsURL) {
                        Label(isRussianUI ? "Условия использования и подписки" : "服务条款与自动续费说明", systemImage: "doc.text.fill")
                    }
                }
                if let supportURL = URL(string: BillingLegalLinks.default.support) {
                    Link(destination: supportURL) {
                        Label(isRussianUI ? "Центр поддержки" : "帮助中心与官方支持", systemImage: "questionmark.circle.fill")
                    }
                }
                HStack {
                    Label(isRussianUI ? "Версия приложения" : "当前版本", systemImage: "info.circle")
                    Spacer()
                    Text(appVersionLabel)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("settings.appVersion")
            }

            Section {
                Button("study.clear.all", role: .destructive) { confirmsClear = true }
                    .confirmationDialog("study.clear.all", isPresented: $confirmsClear, titleVisibility: .visible) {
                        Button("study.clear.all", role: .destructive) {
                            studyRepository.clearAllFavorites()
                            studyRepository.clearSessionHistory()
                            LookupHistoryStore.clear()
                            TutorHistoryStore.clear()
                            SimultaneousHistoryStore.clear()
                            VoiceConversationHistoryStore.clear()
                            MediaLocalTextCleaner.clearAllCapturedTexts()
                            LearnerProfileStore.reset()
                            learnerProfile = LearnerProfileStore.load()
                            refreshLocalCounts()
                        }
                    }
            }
        }
        .navigationTitle("tab.profile")
        .onAppear {
            refreshLocalCounts()
        }
        .sheet(isPresented: $showAuthSheet) {
            AuthSheetView(ru: isRussianUI)
                .environmentObject(account)
        }
        .sheet(isPresented: $showProfileEditor) {
            ProfileEditorSheetView(ru: isRussianUI)
                .environmentObject(account)
        }
        .sheet(isPresented: $showProPaywall) {
            PangyiProPaywallView(ru: isRussianUI)
                .environmentObject(proManager)
                .environmentObject(account)
        }
    }

    private func profileStatPill(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func refreshLocalCounts() {
        if lexiconTotalCount == 0 {
            lexiconTotalCount = OfflineLexiconIndex.loadFromMainBundle().count
        }
        lookupHistoryCount = LookupHistoryStore.load().count
        simultaneousHistoryCount = SimultaneousHistoryStore.load().count
        voiceConversationCount = VoiceConversationHistoryStore.load().count
        hasCapturedMediaTexts = MediaLocalTextCleaner.hasAnyCapturedText()
    }
}

#if DEBUG
private final class CourseFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        guard let url = request.url, request.httpMethod == "POST" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        if ["/v1/alphabet", "/v1/wordbooks", "/v1/grammar", "/v1/morphology", "/v1/listening", "/v1/speaking", "/v1/exams", "/v1/lexicon", "/v1/assist", "/v1/resources"].contains(url.path),
           let data = OfflineVaultStore.shared.resourceData(named: url.lastPathComponent, withExtension: "json"),
           let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        if url.path.hasPrefix("/v1/reading/"),
           let raw = OfflineVaultStore.shared.resourceData(named: "reading-articles", withExtension: "json"),
           let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
           let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil) {
            let out: [String: Any]?
            if url.path == "/v1/reading/news" {
                out = ["version": 1, "language": "ru", "items": json["newsItems"] ?? []]
            } else if url.path == "/v1/reading/list",
                      let sample = json["sampleArticle"] as? [String: Any],
                      let articles = json["articles"] as? [[String: Any]] {
                let summarize: ([String: Any]) -> [String: Any] = { item in
                    let paragraphs = (item["paragraphs"] as? [[String: Any]]) ?? []
                    let sentenceCount = paragraphs.reduce(0) { $0 + (((($1["sentences"] as? [[String: Any]]) ?? []).count)) }
                    return [
                        "id": item["id"] ?? "",
                        "version": item["version"] ?? 1,
                        "level": item["level"] ?? "A1",
                        "topicRu": item["topicRu"] ?? "",
                        "topicZh": item["topicZh"] ?? "",
                        "titleRu": item["titleRu"] ?? "",
                        "titleZh": item["titleZh"] ?? "",
                        "summaryRu": item["summaryRu"] ?? "",
                        "summaryZh": item["summaryZh"] ?? "",
                        "estimatedMinutes": item["estimatedMinutes"] ?? 2,
                        "paragraphCount": paragraphs.count,
                        "sentenceCount": sentenceCount,
                        "questionCount": ((item["questions"] as? [[String: Any]]) ?? []).count
                    ]
                }
                out = ["version": 1, "language": "ru", "sampleSummary": summarize(sample), "articles": articles.map(summarize)]
            } else if url.path == "/v1/reading/article" {
                let reqBody = (request.httpBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
                let targetID = (reqBody["id"] as? String) ?? "sample-clinic"
                let sample = json["sampleArticle"] as? [String: Any]
                let articles = (json["articles"] as? [[String: Any]]) ?? []
                let matched = (sample?["id"] as? String == targetID) ? sample : articles.first { ($0["id"] as? String) == targetID }
                out = matched.map { ["version": 1, "language": "ru", "article": $0] }
            } else {
                out = nil
            }
            if let out, let data = try? JSONSerialization.data(withJSONObject: out) {
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: data)
                client?.urlProtocolDidFinishLoading(self)
                return
            }
        }
        client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
    }
    override func stopLoading() {}
}

private final class TranslationTimeoutFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }
    override func stopLoading() {}

}
#endif

private struct ServiceCheck: View {
    let api: APIClient
    let ru: Bool
    @State private var checking = false
    @State private var results: [APIClient.Route: APIClient.Probe] = [:]
    @State private var summaryRefresh = 0

    var body: some View {
        Button {
            results.removeAll()
            checking = true
        } label: {
            if checking {
                ProgressView("check.running")
            } else {
                Label("check.start", systemImage: "network")
            }
        }
        .disabled(checking)
        .accessibilityIdentifier("service.check")
        .task(id: checking) {
            guard checking else { return }
            defer { checking = false }
            await withTaskGroup(of: (APIClient.Route, APIClient.Probe).self) { group in
                for route in APIClient.Route.allCases {
                    group.addTask { [api] in
                        let probe = try? await api.checkConnection(route)
                        return (route, probe ?? .unavailable)
                    }
                }
                for await (route, status) in group {
                    if !Task.isCancelled { results[route] = status }
                }
            }
        }
        ForEach(APIClient.Route.allCases, id: \.rawValue) { route in
            if let result = results[route] {
                HStack {
                    Text(LocalizedStringKey(route == .translate ? "tab.translate" : "tab.dictionary"))
                    Spacer()
                    description(result).foregroundStyle(.secondary)
                }
            }
        }
        if let summary = AnonymousDiagnosticsRecorder.shared.latencySummary(), summary.count > 0 || summaryRefresh >= 0 {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(ru ? "Анонимная статистика задержек (без текстов)" : "匿名耗时统计（仅含时长与状态，无原文）")
                        .font(.caption.weight(.semibold))
                    Spacer()
                    Button(ru ? "Очистить" : "清除") {
                        AnonymousDiagnosticsRecorder.shared.clear()
                        summaryRefresh += 1
                    }
                    .font(.caption)
                }
                Text(ru
                     ? "Запросов: \(summary.count) · Медиана: \(summary.medianMs) мс · P95: \(summary.p95Ms) мс"
                     : "样本 \(summary.count) · 中位 \(summary.medianMs) ms · P95 \(summary.p95Ms) ms")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 4)
        }
        Text("check.note").font(.footnote).foregroundStyle(.secondary)
    }

    private func description(_ status: APIClient.Probe) -> Text {
        switch status {
        case .reachable: Text("check.ok")
        case .timeout: Text("check.timeout")
        case .dns: Text("check.dns")
        case .connection: Text("check.connect")
        case .offline: Text("check.offline")
        case .tls: Text("check.tls")
        case .unexpectedHTTP(let code): Text(verbatim: "HTTP \(code)") + Text(" · ") + Text("check.unexpected")
        case .unavailable: Text("service.unavailable")
        }
    }
}


private enum OfflineCourseBundle {
    static let staticPaths: Set<String> = [
        "/v1/alphabet", "/v1/wordbooks", "/v1/grammar", "/v1/morphology",
        "/v1/listening", "/v1/speaking", "/v1/exams", "/v1/lexicon",
        "/v1/assist", "/v1/resources"
    ]

    static func canServe(path: String) -> Bool {
        staticPaths.contains(path) || path == "/v1/reading/list" || path == "/v1/reading/article" || path == "/v1/reading/news"
    }

    static func data(for url: URL, requestBody: Data?) -> Data? {
        if staticPaths.contains(url.path),
           let data = OfflineVaultStore.shared.resourceData(named: url.lastPathComponent, withExtension: "json") {
            return data
        }
        if url.path.hasPrefix("/v1/reading/"),
           let raw = OfflineVaultStore.shared.resourceData(named: "reading-articles", withExtension: "json"),
           let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
            let out: [String: Any]?
            if url.path == "/v1/reading/news" {
                out = ["version": 1, "language": "ru", "items": json["newsItems"] ?? []]
            } else if url.path == "/v1/reading/list",
                      let sample = json["sampleArticle"] as? [String: Any],
                      let articles = json["articles"] as? [[String: Any]] {
                let summarize: ([String: Any]) -> [String: Any] = { item in
                    let paragraphs = (item["paragraphs"] as? [[String: Any]]) ?? []
                    let sentenceCount = paragraphs.reduce(0) { $0 + (((($1["sentences"] as? [[String: Any]]) ?? []).count)) }
                    return [
                        "id": item["id"] ?? "",
                        "version": item["version"] ?? 1,
                        "level": item["level"] ?? "A1",
                        "topicRu": item["topicRu"] ?? "",
                        "topicZh": item["topicZh"] ?? "",
                        "titleRu": item["titleRu"] ?? "",
                        "titleZh": item["titleZh"] ?? "",
                        "summaryRu": item["summaryRu"] ?? "",
                        "summaryZh": item["summaryZh"] ?? "",
                        "estimatedMinutes": item["estimatedMinutes"] ?? 2,
                        "paragraphCount": paragraphs.count,
                        "sentenceCount": sentenceCount,
                        "questionCount": ((item["questions"] as? [[String: Any]]) ?? []).count
                    ]
                }
                out = ["version": 1, "language": "ru", "sampleSummary": summarize(sample), "articles": articles.map(summarize)]
            } else if url.path == "/v1/reading/article" {
                let reqBody = (requestBody.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }) ?? [:]
                let targetID = (reqBody["id"] as? String) ?? "sample-clinic"
                let sample = json["sampleArticle"] as? [String: Any]
                let articles = (json["articles"] as? [[String: Any]]) ?? []
                let matched = (sample?["id"] as? String == targetID) ? sample : articles.first { ($0["id"] as? String) == targetID }
                out = matched.map { ["version": 1, "language": "ru", "article": $0] }
            } else {
                out = nil
            }
            if let out {
                return try? JSONSerialization.data(withJSONObject: out)
            }
        }
        return nil
    }
}

private final class OfflineCourseFallbackProtocol: URLProtocol, @unchecked Sendable {
    private static let handledKey = "com.russianhub.pangyi.offlineFallbackHandled"
    private var activeTask: URLSessionDataTask?

    override class func canInit(with request: URLRequest) -> Bool {
        guard URLProtocol.property(forKey: handledKey, in: request) == nil,
              request.httpMethod == "POST",
              let path = request.url?.path else {
            return false
        }
        return OfflineCourseBundle.canServe(path: path)
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let mutable = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest ?? NSMutableURLRequest(url: url)
        URLProtocol.setProperty(true, forKey: Self.handledKey, in: mutable)
        mutable.timeoutInterval = min(request.timeoutInterval, 6)
        let bodyCopy = Self.readBody(from: request)

        // Offline-first: serve bundled course datasets immediately so core modules
        // (wordbooks, speaking, exams, grammar, etc.) work instantaneously offline
        // and are unaffected by outdated/unreachable Worker endpoints.
        if let localData = OfflineCourseBundle.data(for: url, requestBody: bodyCopy),
           let ok = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"]) {
            client?.urlProtocol(self, didReceive: ok, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: localData)
            client?.urlProtocolDidFinishLoading(self)
            return
        }

        let session = URLSession(configuration: .ephemeral)
        activeTask = session.dataTask(with: mutable as URLRequest) { [weak self] data, response, error in
            guard let self else { return }
            if let http = response as? HTTPURLResponse, http.statusCode == 200, let data, !data.isEmpty {
                self.client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
                self.client?.urlProtocol(self, didLoad: data)
                self.client?.urlProtocolDidFinishLoading(self)
                return
            }
            if let error {
                self.client?.urlProtocol(self, didFailWithError: error)
            } else {
                self.client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            }
        }
        activeTask?.resume()
    }

    override func stopLoading() {
        activeTask?.cancel()
        activeTask = nil
    }

    private static func readBody(from request: URLRequest) -> Data? {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var result = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            if count > 0 { result.append(buffer, count: count) } else { break }
        }
        return result.isEmpty ? nil : result
    }
}



private struct AppPreferencesSettingsView: View {
    let ru: Bool
    @ObservedObject var appPrefs: AppPreferencesObservable
    @ObservedObject var previewSpeech: SpeechPlayer

    var body: some View {
        Form {
            Section(ru ? "Оформление и чтение" : "外观与阅读排印") {
                Picker(ru ? "Тема оформления" : "界面主题", selection: $appPrefs.prefs.theme) {
                    ForEach(AppThemePreference.allCases) { mode in
                        Text(ru ? mode.titleRu : mode.titleZh).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker(ru ? "Размер текста" : "全局字号", selection: $appPrefs.prefs.fontScale) {
                    ForEach(AppFontScalePreference.allCases) { scale in
                        Text(ru ? scale.titleRu : scale.titleZh).tag(scale)
                    }
                }

                Toggle(
                    ru ? "Подсветка ударений в русском тексте" : "俄语重音红标高亮",
                    isOn: $appPrefs.prefs.showStressHighlights
                )
            }

            Section(ru ? "Озвучка и произношение" : "语音朗读引擎") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(ru ? "Скорость русской речи" : "默认俄语语速")
                        Spacer()
                        Text(String(format: "%.2f×", appPrefs.prefs.speechRate))
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    Slider(value: $appPrefs.prefs.speechRate, in: 0.65...1.15, step: 0.05)
                        .tint(Color("PangyiAccent"))
                    Button {
                        _ = previewSpeech.play("Привет! Добро пожаловать в Паньи.")
                    } label: {
                        Label(
                            ru ? "Прослушать текущую скорость" : "试听当前俄语语速",
                            systemImage: "speaker.wave.2.fill"
                        )
                        .font(.caption.weight(.semibold))
                    }
                }

                Toggle(
                    ru ? "Автоозвучка карточек при открытии" : "翻卡时自动朗读俄语",
                    isOn: $appPrefs.prefs.autoSpeakOnFlip
                )
            }

            Section(ru ? "Кривая Эббингауза и отклик" : "艾宾浩斯复习策略与触感") {
                Picker(ru ? "Ритм Эббингауза" : "记忆复习强度", selection: $appPrefs.prefs.ebbinghausIntensity) {
                    ForEach(EbbinghausIntensity.allCases) { mode in
                        Text(ru ? mode.titleRu : mode.titleZh).tag(mode)
                    }
                }

                Stepper(value: $appPrefs.prefs.dailyReviewGoal, in: 5...100, step: 5) {
                    Text(
                        ru
                            ? "Цель карточек в день: \(appPrefs.prefs.dailyReviewGoal)"
                            : "每日复习卡片目标：\(appPrefs.prefs.dailyReviewGoal) 张"
                    )
                }

                Toggle(
                    ru ? "Тактильный отклик (Haptics)" : "交互触感反馈（Haptics）",
                    isOn: $appPrefs.prefs.hapticsEnabled
                )
            }

            Section(ru ? "О приложении" : "关于旁译俄语 · Pangyi") {
                LabeledContent(ru ? "Режим работы" : "运行模式", value: ru ? "Оффлайн-ядро" : "全离线优先 · 本地隐私")
                Button(role: .destructive) {
                    appPrefs.reset()
                } label: {
                    Label(
                        ru ? "Сбросить настройки по умолчанию" : "恢复默认软件设置",
                        systemImage: "arrow.counterclockwise"
                    )
                }
            }
        }
        .navigationTitle(ru ? "Настройки" : "软件设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct OfflineLexiconManagerView: View {
    let ru: Bool

    @State private var bundledCount = 0
    @State private var installedPacks: [DownloadedLexiconPackPayload] = []
    @State private var manifestURLText = "https://github.com/russianhub/pangyi-ios/releases/download/lexicon-v2/manifest.json"
    @State private var remotePacks: [LexiconPackEntry] = []
    @State private var isLoadingManifest = false
    @State private var downloadingPackID: String?
    @State private var statusMessage: String?

    var body: some View {
        Form {
            Section(ru ? "Встроенный базовый словарь" : "已内置基础词库（离线常驻）") {
                LabeledContent(
                    ru ? "Всего локальных статей" : "当前本地可检索词条",
                    value: "\(bundledCount)"
                )
                Text(
                    ru
                        ? "Включает проверенные наборы слов A1–A2, 24 подробные словарные статьи с формами и 11 оффлайн-курсов. Работает без интернета."
                        : "包含已核验 A1–A2 词书、24 个高频精释词条及 11 份离线学习数据，永不失效且不依赖外部服务器。"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            Section(ru ? "Предустановленные оффлайн-базы (SQLite FTS5)" : "装机预装离线大词库（免下载 · 开箱即用）") {
                if installedPacks.isEmpty {
                    Label(
                        ru ? "Базовый оффлайн-словарь активен. Полная база 210K встраивается в релизный IPA." : "当前为基础离线词库；正式安装包已预装 21 万+ 俄汉/汉俄全量 SQLite 离线库，无需手动下载。",
                        systemImage: "checkmark.seal.fill"
                    )
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                } else {
                    ForEach(installedPacks, id: \.packId) { pack in
                        let isBundled = LexiconPackStore.shared.isBundledPack(id: pack.packId)
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(pack.packId).font(.headline)
                                if isBundled {
                                    Text(ru ? "Встроен" : "已随包预装")
                                        .font(.caption2.weight(.bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.green, in: Capsule())
                                }
                                Spacer()
                                Text("v\(pack.version) · \(pack.entryCount)")
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Text("\(pack.license) · \(pack.attribution)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if !isBundled {
                                Button(role: .destructive) {
                                    LexiconPackStore.shared.removePack(id: pack.packId)
                                    reloadLocalState()
                                } label: {
                                    Text(ru ? "Удалить пакет" : "移除该扩展包")
                                        .font(.caption.weight(.medium))
                                }
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            Section(ru ? "Дополнительно: ручное обновление по HTTPS" : "高级：手动拉取扩展更新包（可选）") {
                TextField(
                    ru ? "HTTPS-ссылка на manifest.json" : "输入开放词库清单 manifest.json（仅限 https://）",
                    text: $manifestURLText
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .accessibilityIdentifier("lexicon.manifestURL")

                Button {
                    Task { await fetchManifest() }
                } label: {
                    if isLoadingManifest {
                        ProgressView()
                    } else {
                        Label(ru ? "Проверить манифест" : "拉取并校验词库清单", systemImage: "arrow.down.circle")
                    }
                }
                .disabled(isLoadingManifest || manifestURLText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityIdentifier("lexicon.fetchManifest")

                if let statusMessage {
                    Text(statusMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(remotePacks) { pack in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(ru ? pack.titleRu : pack.titleZh).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("v\(pack.version)").font(.caption).foregroundStyle(.secondary)
                        }
                        Text("\(pack.license) · \(pack.entryCount) \(ru ? "статей" : "词条") · \(ByteCountFormatter.string(fromByteCount: pack.byteSize, countStyle: .file))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        let installedVer = installedPacks.first(where: { $0.packId == pack.id })?.version
                        Button {
                            Task { await downloadAndInstall(pack) }
                        } label: {
                            if downloadingPackID == pack.id {
                                ProgressView()
                            } else if let ver = installedVer, ver >= pack.version {
                                Text(ru ? "Установлена актуальная версия" : "已是最新版本")
                            } else {
                                Text(ru ? "Скачать и проверить SHA256" : "下载并校验 SHA256 安装")
                            }
                        }
                        .disabled(downloadingPackID != nil || (installedVer ?? 0) >= pack.version)
                    }
                    .padding(.vertical, 2)
                }
            }

            Section(ru ? "Защита данных и целостность" : "安全加密与防篡改保护") {
                let integrity = RuntimeIntegrityGuard.evaluate()
                HStack {
                    Label(ru ? "Оффлайн-хранилище PYV2" : "离线词库加密保险库 (PYV2)", systemImage: "lock.shield.fill")
                        .font(.subheadline)
                    Spacer()
                    Text(integrity.isVaultActive ? (ru ? "AES-256-GCM" : "已启用 AES-256") : (ru ? "Режим разработки" : "开发模式"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(integrity.isVaultActive ? .green : .secondary)
                }
                HStack {
                    Label(ru ? "Подпись API-запросов" : "服务端防爬与防重放签名", systemImage: "signature")
                        .font(.subheadline)
                    Spacer()
                    Text("PY-HMAC-V1")
                        .font(.caption.monospaced().weight(.semibold))
                        .foregroundStyle(.blue)
                }
                HStack {
                    Label(ru ? "Целостность среды" : "运行环境与硬件完整性", systemImage: "checkmark.seal.fill")
                        .font(.subheadline)
                    Spacer()
                    Text(
                        integrity.isTampered
                            ? (ru ? "Обнаружено вмешательство" : "检测到异常环境")
                            : (integrity.isAppAttestSupported ? (ru ? "App Attest" : "正常 · 支持 App Attest") : (ru ? "Норма" : "正常运行"))
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(integrity.isTampered ? .red : .green)
                }
            }

            Section(ru ? "Источники и лицензии" : "开放数据来源与许可署名") {
                if let url = URL(string: "https://creativecommons.org/licenses/by-sa/4.0/") {
                    Link("Wiktionary / Wiktextract — CC BY-SA 4.0", destination: url)
                }
                if let url = URL(string: "https://creativecommons.org/licenses/by-sa/3.0/") {
                    Link("OpenCorpora & UniMorph — CC BY-SA 3.0", destination: url)
                }
                Text(
                    ru
                        ? "Все загружаемые пакеты проверяются по HTTPS и SHA256 перед сохранением. Ошибка загрузки не затрагивает встроенный словарь."
                        : "所有按需扩展包均强制经过 HTTPS 与 SHA256 校验后原子替换；下载或校验失败绝不影响已内置的基础词库。"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                Text(
                    ru
                        ? "© 2026 Панъи (旁译俄语 · Pangyi). Все права на код, курсы и зашифрованные индексы защищены."
                        : "© 2026 旁译俄语 · Pangyi 保留所有权利。程序代码、自研课程、词书编排与加密索引受著作权保护，未经授权禁止提取或商业复用。"
                )
                .font(.caption2)
                .foregroundStyle(.tertiary)
            }
        }
        .navigationTitle(ru ? "Оффлайн-словари" : "离线词库管理")
        .onAppear(perform: reloadLocalState)
    }

    private func reloadLocalState() {
        installedPacks = LexiconPackStore.shared.loadAllInstalledPacks()
        bundledCount = OfflineLexiconIndex.loadFromMainBundle().count
    }

    @MainActor
    private func fetchManifest() async {
        statusMessage = nil
        remotePacks = []
        let trimmed = manifestURLText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.scheme == "https", url.host != nil else {
            statusMessage = ru ? "Допускаются только защищённые ссылки https://." : "仅支持有效的 https:// 清单地址。"
            return
        }
        isLoadingManifest = true
        defer { isLoadingManifest = false }
        do {
            let (data, response) = try await APIClient.makeSecureSession().data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                statusMessage = ru ? "Не удалось получить манифест." : "无法读取清单文件，请检查地址或网络。"
                return
            }
            let manifest = try LexiconPackManifest.decode(from: data)
            remotePacks = manifest.validatedPacks
            if remotePacks.isEmpty {
                statusMessage = ru ? "В манифесте нет пакетов, прошедших проверку." : "清单中没有通过 HTTPS 与 SHA256 校验的可用包。"
            }
        } catch {
            statusMessage = ru ? "Ошибка загрузки или разбора манифеста." : "清单下载或格式解析失败，已有本地词库未受影响。"
        }
    }

    @MainActor
    private func downloadAndInstall(_ pack: LexiconPackEntry) async {
        guard let url = URL(string: pack.downloadURL), url.scheme == "https" else { return }
        downloadingPackID = pack.id
        statusMessage = nil
        defer { downloadingPackID = nil }
        do {
            let (data, response) = try await APIClient.makeSecureSession().data(from: url)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                statusMessage = ru ? "Ошибка загрузки пакета." : "扩展包下载失败，原有数据已保留。"
                return
            }
            let installed = try LexiconPackStore.shared.install(data: data, manifestEntry: pack)
            reloadLocalState()
            statusMessage = ru
                ? "Установлен пакет \(installed.packId) (\(installed.entryCount) статей)."
                : "已通过 SHA256 校验并安装 \(installed.packId)（\(installed.entryCount) 词条）。"
        } catch {
            statusMessage = ru
                ? "Проверка целостности SHA256 не пройдена. Существующие данные сохранены."
                : "文件大小或 SHA256 校验未通过，已丢弃临时文件，原词库未受影响。"
        }
    }
}
