import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

// MARK: - Trans-Siberian Railway Stations (7 Tiers)

public enum TransSiberianStation: String, CaseIterable, Codable, Sendable, Identifiable {
    case vladivostok
    case baikal
    case ural
    case kazan
    case spb
    case moscow
    case baikonur

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .vladivostok: return "🚂"
        case .baikal: return "🌲"
        case .ural: return "🏔️"
        case .kazan: return "🎻"
        case .spb: return "🏛️"
        case .moscow: return "⭐️"
        case .baikonur: return "🌌"
        }
    }

    public var minMinutes: Int {
        switch self {
        case .vladivostok: return 0
        case .baikal: return 60
        case .ural: return 180
        case .kazan: return 420
        case .spb: return 900
        case .moscow: return 1800
        case .baikonur: return 3600
        }
    }

    public func name(ru: Bool) -> String {
        switch self {
        case .vladivostok: return ru ? "Владивосток · Старт" : "符拉迪沃斯托克 · 启程站"
        case .baikal: return ru ? "Байкал · Лёд" : "贝加尔湖 · 冰封站"
        case .ural: return ru ? "Урал · Рубеж" : "乌拉尔山 · 界碑站"
        case .kazan: return ru ? "Казань · Волга" : "喀山 · 伏尔加站"
        case .spb: return ru ? "Санкт-Петербург · Нева" : "圣彼得堡 · 涅瓦河站"
        case .moscow: return ru ? "Москва · Красная площадь" : "莫斯科 · 红场站"
        case .baikonur: return ru ? "Байконур · Космонавт" : "拜科努尔 · 宇航员"
        }
    }

    public func shortName(ru: Bool) -> String {
        switch self {
        case .vladivostok: return ru ? "Владивосток" : "启程站"
        case .baikal: return ru ? "Байкал" : "贝加尔湖"
        case .ural: return ru ? "Урал" : "乌拉尔山"
        case .kazan: return ru ? "Казань" : "喀山站"
        case .spb: return ru ? "Петербург" : "圣彼得堡"
        case .moscow: return ru ? "Москва" : "莫斯科"
        case .baikonur: return ru ? "Байконур" : "拜科努尔"
        }
    }

    public var nextStation: TransSiberianStation? {
        let all = Self.allCases
        guard let idx = all.firstIndex(of: self), idx + 1 < all.count else { return nil }
        return all[idx + 1]
    }

    public static func station(forTotalSeconds totalSeconds: Int) -> TransSiberianStation {
        let minutes = max(0, totalSeconds / 60)
        var current: TransSiberianStation = .vladivostok
        for s in Self.allCases {
            if minutes >= s.minMinutes {
                current = s
            }
        }
        return current
    }

    public func progressToNext(totalSeconds: Int) -> Double {
        guard let next = nextStation else { return 1.0 }
        let minutes = Double(max(0, totalSeconds)) / 60.0
        let span = Double(max(1, next.minMinutes - minMinutes))
        return min(1.0, max(0.0, (minutes - Double(minMinutes)) / span))
    }

    public func minutesToNext(totalSeconds: Int) -> Int {
        guard let next = nextStation else { return 0 }
        let minutes = max(0, totalSeconds / 60)
        return max(0, next.minMinutes - minutes)
    }
}

// MARK: - Avatars, Goals, Activities, Badges & Cheers

public enum PangyiAvatar: String, CaseIterable, Codable, Sendable, Identifiable {
    case matryoshka, bear, cosmonaut, samovar, balalaika, husky
    case cat, bread, train, swan, owl, rocket

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .matryoshka: return "🪆"
        case .bear: return "🐻"
        case .cosmonaut: return "👩‍🚀"
        case .samovar: return "🫖"
        case .balalaika: return "🎸"
        case .husky: return "🐺"
        case .cat: return "🐱"
        case .bread: return "🍞"
        case .train: return "🚂"
        case .swan: return "🦢"
        case .owl: return "🦉"
        case .rocket: return "🚀"
        }
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .matryoshka: return ru ? "Матрёшка" : "俄罗斯套娃"
        case .bear: return ru ? "Сибирский медведь" : "西伯利亚棕熊"
        case .cosmonaut: return ru ? "Космонавт" : "拜科努尔宇航员"
        case .samovar: return ru ? "Самовар" : "俄式茶炊"
        case .balalaika: return ru ? "Балалайка" : "巴拉莱卡琴"
        case .husky: return ru ? "Хаски" : "贝加尔雪橇犬"
        case .cat: return ru ? "Эрмитажный кот" : "冬宫馆猫"
        case .bread: return ru ? "Каравай" : "莫斯科大列巴"
        case .train: return ru ? "Транссиб" : "西伯利亚特快"
        case .swan: return ru ? "Лебедь" : "天鹅湖领舞"
        case .owl: return ru ? "Сова МГУ" : "莫大夜读猫头鹰"
        case .rocket: return ru ? "Восток-1" : "东方一号"
        }
    }

    public static func resolved(_ raw: String) -> PangyiAvatar {
        PangyiAvatar(rawValue: raw) ?? .matryoshka
    }
}

public enum PangyiStudyGoal: String, CaseIterable, Codable, Sendable, Identifiable {
    case all, cet4, tem4, trki, abroad, hobby

    public var id: String { rawValue }

    public static var selectableGoals: [PangyiStudyGoal] {
        [.cet4, .tem4, .trki, .abroad, .hobby]
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .all: return ru ? "Все цели" : "全部目标"
        case .cet4: return ru ? "Универ. (4/6)" : "大学俄语四六级"
        case .tem4: return ru ? "Спец. (4/8)" : "俄语专四/专八"
        case .trki: return ru ? "ТРКИ" : "ТРКИ 考级"
        case .abroad: return ru ? "Учёба/работа" : "留学与工作"
        case .hobby: return ru ? "Для души" : "兴趣与旅行"
        }
    }

    public static func resolved(_ raw: String) -> PangyiStudyGoal {
        PangyiStudyGoal(rawValue: raw) ?? .cet4
    }
}

public enum StudyLiveActivity: String, CaseIterable, Codable, Sendable {
    case idle, general, lookup, flashcard, review
    case listening, reading, speaking, writing, grammar, exam

    public var emoji: String {
        switch self {
        case .idle: return "☕️"
        case .general: return "📚"
        case .lookup: return "🔍"
        case .flashcard: return "🃏"
        case .review: return "🔥"
        case .listening: return "🎧"
        case .reading: return "📖"
        case .speaking: return "🎙️"
        case .writing: return "✍️"
        case .grammar: return "🧩"
        case .exam: return "📝"
        }
    }

    public func liveLabel(ru: Bool) -> String {
        switch self {
        case .idle: return ru ? "Отдыхает" : "小憩中"
        case .general: return ru ? "Учит русский" : "专注学俄语中"
        case .lookup: return ru ? "Ищет слова" : "深度查词中"
        case .flashcard: return ru ? "Учит карточки" : "刷词卡中"
        case .review: return ru ? "Повторяет по Эббингаузу" : "艾宾浩斯复习中"
        case .listening: return ru ? "Тренирует слух" : "盲听精听中"
        case .reading: return ru ? "Читает тексты" : "双语精读中"
        case .speaking: return ru ? "Говорит вслух" : "口语跟读中"
        case .writing: return ru ? "Пишет прописью" : "练花体书写中"
        case .grammar: return ru ? "Штурмует падежи" : "攻克六格变格中"
        case .exam: return ru ? "Решает тест" : "刷真题模考中"
        }
    }

    public static func resolved(_ raw: String) -> StudyLiveActivity {
        StudyLiveActivity(rawValue: raw) ?? .general
    }
}

public enum StudyArenaBadge: String, CaseIterable, Codable, Sendable, Identifiable {
    case proExpress = "pro_express"
    case morningOwl = "morning_owl"
    case nightOwl = "night_owl"
    case declensionCrusher = "declension_crusher"
    case popularBuddy = "popular_buddy"
    case streakFire = "streak_fire"

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .proExpress: return "🚄"
        case .morningOwl: return "🌅"
        case .nightOwl: return "🦉"
        case .declensionCrusher: return "🔥"
        case .popularBuddy: return "🍵"
        case .streakFire: return "⚡️"
        }
    }

    public func title(ru: Bool) -> String {
        switch self {
        case .proExpress: return ru ? "Pro Экспресс" : "Pro 特快"
        case .morningOwl: return ru ? "Утро Невы" : "涅瓦晨光"
        case .nightOwl: return ru ? "Сова Москвы" : "莫斯科夜猫"
        case .declensionCrusher: return ru ? "Гроза падежей" : "变格粉碎机"
        case .popularBuddy: return ru ? "Душа зала" : "人气伴学王"
        case .streakFire: return ru ? "Серия огня" : "连击达人"
        }
    }
}

public enum StudyCheerType: String, CaseIterable, Codable, Sendable, Identifiable {
    case tea
    case kvass
    case molodets

    public var id: String { rawValue }

    public var emoji: String {
        switch self {
        case .tea: return "🍵"
        case .kvass: return "🍺"
        case .molodets: return "👏"
        }
    }

    public func label(ru: Bool) -> String {
        switch self {
        case .tea: return ru ? "Чай" : "递红茶"
        case .kvass: return ru ? "Квас" : "递格瓦斯"
        case .molodets: return ru ? "Молодец!" : "赞一句"
        }
    }

    public func toast(target: String, ru: Bool) -> String {
        switch self {
        case .tea: return ru ? "Вы угостили \(target) чаем!" : "已给 \(target) 递上一杯热乎的俄式红茶 🍵"
        case .kvass: return ru ? "Вы угостили \(target) квасом!" : "已给 \(target) 送上一杯冰爽格瓦斯 🍺"
        case .molodets: return ru ? "Вы сказали \(target): Молодец!" : "已对 \(target) 喊出一声 Молодец! 👏"
        }
    }
}

public struct PangyiRussianMotto: Equatable, Sendable, Identifiable {
    public let id: String
    public let ruStressed: String
    public let zh: String

    public init(id: String, ruStressed: String, zh: String) {
        self.id = id
        self.ruStressed = ruStressed
        self.zh = zh
    }
}

public enum PangyiRussianMottos {
    public static let all: [PangyiRussianMotto] = [
        .init(id: "m1", ruStressed: "Терпе́ние и труд всё перетру́т", zh: "只要功夫深，铁杵磨成针"),
        .init(id: "m2", ruStressed: "Век живи́ — век учи́сь", zh: "活到老，学到老"),
        .init(id: "m3", ruStressed: "Повторе́ние — мать уче́ния", zh: "温故而知新，复习乃学习之母"),
        .init(id: "m4", ruStressed: "Доро́гу оси́лит иду́щий", zh: "行者常至，为者常成"),
        .init(id: "m5", ruStressed: "Глаза́ боя́тся, а ру́ки де́лают", zh: "眼高手低不如动手去做"),
        .init(id: "m6", ruStressed: "Тяжело́ в уче́нии — легко́ в бою́", zh: "平时多流汗，考场少流泪"),
        .init(id: "m7", ruStressed: "Зна́ние — си́ла", zh: "知识就是力量"),
        .init(id: "m8", ruStressed: "Уче́нье — свет, а неуче́нье — тьма", zh: "学海明灯，不学则昧")
    ]
}

// MARK: - Auth & Leaderboard API Models

public struct AuthStationPayload: Codable, Equatable, Sendable {
    public let id: String
    public let nameZh: String
    public let nameRu: String
    public let minMinutes: Int
    public let nextStationId: String?
    public let minutesToNext: Int

    public init(
        id: String,
        nameZh: String,
        nameRu: String,
        minMinutes: Int,
        nextStationId: String?,
        minutesToNext: Int
    ) {
        self.id = id
        self.nameZh = nameZh
        self.nameRu = nameRu
        self.minMinutes = minMinutes
        self.nextStationId = nextStationId
        self.minutesToNext = minutesToNext
    }

    public static func from(totalSeconds: Int) -> AuthStationPayload {
        let st = TransSiberianStation.station(forTotalSeconds: totalSeconds)
        return AuthStationPayload(
            id: st.rawValue,
            nameZh: st.name(ru: false),
            nameRu: st.name(ru: true),
            minMinutes: st.minMinutes,
            nextStationId: st.nextStation?.rawValue,
            minutesToNext: st.minutesToNext(totalSeconds: totalSeconds)
        )
    }
}

public struct AuthUserProfile: Codable, Equatable, Sendable {
    public let id: String
    public let username: String
    public let email: String?
    public let displayName: String
    public let avatarId: String
    public let studyGoal: String
    public let mottoRu: String
    public let isAnonymousOnBoard: Bool
    public let leaderboardPublic: Bool?
    public let leaderboardPublicUpdatedAt: String?
    public let currentActivity: String
    public let cheersReceived: Int
    public let createdAt: String?

    public init(
        id: String,
        username: String,
        email: String? = nil,
        displayName: String,
        avatarId: String = "matryoshka",
        studyGoal: String = "cet4",
        mottoRu: String = "Терпе́ние и труд всё перетру́т",
        isAnonymousOnBoard: Bool = true,
        leaderboardPublic: Bool? = false,
        leaderboardPublicUpdatedAt: String? = nil,
        currentActivity: String = "general",
        cheersReceived: Int = 0,
        createdAt: String? = nil
    ) {
        self.id = id
        self.username = username
        self.email = email
        self.displayName = displayName
        self.avatarId = avatarId
        self.studyGoal = studyGoal
        self.mottoRu = mottoRu
        self.isAnonymousOnBoard = isAnonymousOnBoard
        self.leaderboardPublic = leaderboardPublic
        self.leaderboardPublicUpdatedAt = leaderboardPublicUpdatedAt
        self.currentActivity = currentActivity
        self.cheersReceived = cheersReceived
        self.createdAt = createdAt
    }

    /// Fail-closed unified leaderboard visibility: true ONLY when explicitly opted in.
    public var isLeaderboardPublic: Bool {
        (leaderboardPublic ?? false) && !isAnonymousOnBoard
    }

    public var avatar: PangyiAvatar { PangyiAvatar.resolved(avatarId) }
    public var goal: PangyiStudyGoal { PangyiStudyGoal.resolved(studyGoal) }
}


public struct LeaderboardPrivacyResponse: Codable, Equatable, Sendable {
    public let ok: Bool?
    public let leaderboardPublic: Bool
    public let isAnonymousOnBoard: Bool?
    public let updatedAt: String?
    public let degraded: Bool?
    public let user: AuthUserProfile?
}

public struct AuthStudyStats: Codable, Equatable, Sendable {
    public let todaySeconds: Int
    public let weekSeconds: Int
    public let totalSeconds: Int
    public let activeDays: Int
    public let station: AuthStationPayload

    public init(
        todaySeconds: Int,
        weekSeconds: Int,
        totalSeconds: Int,
        activeDays: Int,
        station: AuthStationPayload
    ) {
        self.todaySeconds = todaySeconds
        self.weekSeconds = weekSeconds
        self.totalSeconds = totalSeconds
        self.activeDays = activeDays
        self.station = station
    }
}

public struct AuthSessionPayload: Codable, Equatable, Sendable {
    public let token: String
    public let user: AuthUserProfile
    public let stats: AuthStudyStats

    public var isLocalOfflineAccount: Bool { token.hasPrefix("local_offline_") }

    public init(token: String, user: AuthUserProfile, stats: AuthStudyStats) {
        self.token = token
        self.user = user
        self.stats = stats
    }
}

public struct AuthMeResponse: Codable, Equatable, Sendable {
    public let user: AuthUserProfile
    public let stats: AuthStudyStats
}

public struct HeartbeatResponse: Codable, Equatable, Sendable {
    public let acceptedDeltaSeconds: Int
    public let activity: String
    public let stats: AuthStudyStats
}

public enum LeaderboardScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case today
    case week
    case league
    case total

    public var id: String { rawValue }

    public func title(ru: Bool) -> String {
        switch self {
        case .today: return ru ? "Сегодня" : "今日风云"
        case .week: return ru ? "Неделя" : "本周热榜"
        case .league: return ru ? "Лига станций" : "同站联赛"
        case .total: return ru ? "Всего" : "总学时榜"
        }
    }
}

public struct LeaderboardEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: String { userId }
    public let rank: Int
    public let userId: String
    public let displayName: String
    public let avatarId: String
    public let studyGoal: String
    public let mottoRu: String
    public let focusSeconds: Int
    public let todaySeconds: Int
    public let weekSeconds: Int
    public let totalSeconds: Int
    public let station: AuthStationPayload
    public let currentActivity: String
    public let isLiveNow: Bool
    public let badges: [String]
    public let cheersReceived: Int
    public let cheeredByMeToday: Bool
    public let isMe: Bool
    public let isPro: Bool

    public init(
        rank: Int,
        userId: String,
        displayName: String,
        avatarId: String,
        studyGoal: String,
        mottoRu: String,
        focusSeconds: Int,
        todaySeconds: Int,
        weekSeconds: Int,
        totalSeconds: Int,
        station: AuthStationPayload,
        currentActivity: String,
        isLiveNow: Bool,
        badges: [String],
        cheersReceived: Int,
        cheeredByMeToday: Bool,
        isMe: Bool,
        isPro: Bool = false
    ) {
        self.rank = rank
        self.userId = userId
        self.displayName = displayName
        self.avatarId = avatarId
        self.studyGoal = studyGoal
        self.mottoRu = mottoRu
        self.focusSeconds = focusSeconds
        self.todaySeconds = todaySeconds
        self.weekSeconds = weekSeconds
        self.totalSeconds = totalSeconds
        self.station = station
        self.currentActivity = currentActivity
        self.isLiveNow = isLiveNow
        self.badges = badges
        self.cheersReceived = cheersReceived
        self.cheeredByMeToday = cheeredByMeToday
        self.isMe = isMe
        self.isPro = isPro
    }

    private enum CodingKeys: String, CodingKey {
        case rank, userId, displayName, avatarId, studyGoal, mottoRu
        case focusSeconds, todaySeconds, weekSeconds, totalSeconds
        case station, currentActivity, isLiveNow, badges
        case cheersReceived, cheeredByMeToday, isMe, isPro
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rank = try c.decode(Int.self, forKey: .rank)
        userId = try c.decode(String.self, forKey: .userId)
        displayName = try c.decode(String.self, forKey: .displayName)
        avatarId = try c.decode(String.self, forKey: .avatarId)
        studyGoal = try c.decode(String.self, forKey: .studyGoal)
        mottoRu = try c.decode(String.self, forKey: .mottoRu)
        focusSeconds = try c.decode(Int.self, forKey: .focusSeconds)
        todaySeconds = try c.decode(Int.self, forKey: .todaySeconds)
        weekSeconds = try c.decode(Int.self, forKey: .weekSeconds)
        totalSeconds = try c.decode(Int.self, forKey: .totalSeconds)
        station = try c.decode(AuthStationPayload.self, forKey: .station)
        currentActivity = try c.decode(String.self, forKey: .currentActivity)
        isLiveNow = try c.decode(Bool.self, forKey: .isLiveNow)
        badges = try c.decodeIfPresent([String].self, forKey: .badges) ?? []
        cheersReceived = try c.decodeIfPresent(Int.self, forKey: .cheersReceived) ?? 0
        cheeredByMeToday = try c.decodeIfPresent(Bool.self, forKey: .cheeredByMeToday) ?? false
        isMe = try c.decodeIfPresent(Bool.self, forKey: .isMe) ?? false
        isPro = try c.decodeIfPresent(Bool.self, forKey: .isPro) ?? false
    }

    public var avatar: PangyiAvatar { PangyiAvatar.resolved(avatarId) }
    public var goal: PangyiStudyGoal { PangyiStudyGoal.resolved(studyGoal) }
    public var activity: StudyLiveActivity { StudyLiveActivity.resolved(currentActivity) }
    public var parsedBadges: [StudyArenaBadge] { badges.compactMap(StudyArenaBadge.init(rawValue:)) }
}

public struct LeaderboardResponse: Codable, Equatable, Sendable {
    public let scope: String
    public let goal: String
    public let leagueStation: String?
    public let serverTime: String
    public let totalLearners: Int
    public let myEntry: LeaderboardEntry?
    public let nextTargetGapSeconds: Int
    public let nextTargetName: String?
    public let entries: [LeaderboardEntry]
    public var isOfflineFallback: Bool { _isOfflineFallback ?? false }
    private let _isOfflineFallback: Bool?

    enum CodingKeys: String, CodingKey {
        case scope, goal, leagueStation, serverTime, totalLearners
        case myEntry, nextTargetGapSeconds, nextTargetName, entries
        case _isOfflineFallback = "isOfflineFallback"
    }

    public init(
        scope: String,
        goal: String,
        leagueStation: String?,
        serverTime: String,
        totalLearners: Int,
        myEntry: LeaderboardEntry?,
        nextTargetGapSeconds: Int,
        nextTargetName: String?,
        entries: [LeaderboardEntry],
        isOfflineFallback: Bool = false
    ) {
        self.scope = scope
        self.goal = goal
        self.leagueStation = leagueStation
        self.serverTime = serverTime
        self.totalLearners = totalLearners
        self.myEntry = myEntry
        self.nextTargetGapSeconds = nextTargetGapSeconds
        self.nextTargetName = nextTargetName
        self.entries = entries
        self._isOfflineFallback = isOfflineFallback
    }
}

public struct CheerResponse: Codable, Equatable, Sendable {
    public let ok: Bool
    public let cheerType: String
    public let cheersReceived: Int
}

// MARK: - Persistent Auth Session Store (Keychain-backed token storage)

/// Abstraction over hardware-bound Keychain storage so production sessions keep
/// Bearer tokens out of plaintext `UserDefaults` while unit tests remain isolated.
public struct PangyiSecretBacking: Sendable {
    public let save: @Sendable (_ value: String, _ account: String) -> Bool
    public let load: @Sendable (_ account: String) -> String?
    public let delete: @Sendable (_ account: String) -> Void

    public init(
        save: @escaping @Sendable (_ value: String, _ account: String) -> Bool,
        load: @escaping @Sendable (_ account: String) -> String?,
        delete: @escaping @Sendable (_ account: String) -> Void
    ) {
        self.save = save
        self.load = load
        self.delete = delete
    }

    public static let keychain = PangyiSecretBacking(
        save: { value, account in PangyiKeychainStore.save(value, account: account) },
        load: { account in PangyiKeychainStore.load(account: account) },
        delete: { account in PangyiKeychainStore.delete(account: account) }
    )

    public static let disabled = PangyiSecretBacking(
        save: { _, _ in false },
        load: { _ in nil },
        delete: { _ in }
    )
}

public enum AuthSessionStore {
    private static let sessionKey = "pangyi.auth.session.v1"
    private static let legacyCloudTokenKey = "pangyi.cloud.token"
    public static let sessionTokenKeychainAccount = "pangyi.auth.session.token.v1"
    public static let cloudTokenKeychainAccount = "pangyi.cloud.token.v1"

    private static func resolvedSecretStore(
        for defaults: UserDefaults,
        override: PangyiSecretBacking?
    ) -> PangyiSecretBacking {
        if let override { return override }
        return defaults === UserDefaults.standard ? .keychain : .disabled
    }

    public static func load(
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) -> AuthSessionPayload? {
        guard let data = defaults.data(forKey: sessionKey),
              let decoded = try? JSONDecoder().decode(AuthSessionPayload.self, from: data) else {
            return nil
        }
        let backing = resolvedSecretStore(for: defaults, override: secretStore)

        // Legacy plaintext migration: move existing UserDefaults token into Keychain and redact UserDefaults.
        if !decoded.token.isEmpty {
            if backing.save(decoded.token, sessionTokenKeychainAccount) {
                let redacted = AuthSessionPayload(token: "", user: decoded.user, stats: decoded.stats)
                if let redactedData = try? JSONEncoder().encode(redacted) {
                    defaults.set(redactedData, forKey: sessionKey)
                }
                if let cloudBearer = ProEntitlementStore.cloudBearerToken(decoded.token) {
                    _ = backing.save(cloudBearer, cloudTokenKeychainAccount)
                } else {
                    backing.delete(cloudTokenKeychainAccount)
                }
                defaults.removeObject(forKey: legacyCloudTokenKey)
            }
            return decoded
        }

        // Redacted record in UserDefaults: hydrate live token from Keychain (fail-closed if missing).
        guard let secretToken = backing.load(sessionTokenKeychainAccount),
              !secretToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        return AuthSessionPayload(token: secretToken, user: decoded.user, stats: decoded.stats)
    }

    public static func save(
        _ session: AuthSessionPayload,
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) {
        let backing = resolvedSecretStore(for: defaults, override: secretStore)
        let storedInKeychain = !session.token.isEmpty && backing.save(session.token, sessionTokenKeychainAccount)

        if storedInKeychain {
            let redacted = AuthSessionPayload(token: "", user: session.user, stats: session.stats)
            if let data = try? JSONEncoder().encode(redacted) {
                defaults.set(data, forKey: sessionKey)
            }
            if let cloudBearer = ProEntitlementStore.cloudBearerToken(session.token) {
                _ = backing.save(cloudBearer, cloudTokenKeychainAccount)
            } else {
                backing.delete(cloudTokenKeychainAccount)
            }
            defaults.removeObject(forKey: legacyCloudTokenKey)
        } else if let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: sessionKey)
        }
    }

    public static func clear(
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) {
        let backing = resolvedSecretStore(for: defaults, override: secretStore)
        defaults.removeObject(forKey: sessionKey)
        defaults.removeObject(forKey: legacyCloudTokenKey)
        backing.delete(sessionTokenKeychainAccount)
        backing.delete(cloudTokenKeychainAccount)
    }

    /// Loads the cloud Bearer token from Keychain, transparently migrating & scrubbing
    /// any legacy plaintext `"pangyi.cloud.token"` entry from `UserDefaults`.
    public static func loadCloudToken(
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) -> String? {
        let backing = resolvedSecretStore(for: defaults, override: secretStore)
        if let fromKeychain = ProEntitlementStore.cloudBearerToken(backing.load(cloudTokenKeychainAccount)) {
            if defaults.object(forKey: legacyCloudTokenKey) != nil {
                defaults.removeObject(forKey: legacyCloudTokenKey)
            }
            return fromKeychain
        }
        if let legacy = ProEntitlementStore.cloudBearerToken(defaults.string(forKey: legacyCloudTokenKey)) {
            if backing.save(legacy, cloudTokenKeychainAccount) {
                defaults.removeObject(forKey: legacyCloudTokenKey)
            }
            return legacy
        }
        return ProEntitlementStore.cloudBearerToken(load(defaults: defaults, secretStore: secretStore)?.token)
    }

    public static func saveCloudToken(
        _ token: String?,
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) {
        let backing = resolvedSecretStore(for: defaults, override: secretStore)
        guard let valid = ProEntitlementStore.cloudBearerToken(token) else {
            clearCloudToken(defaults: defaults, secretStore: secretStore)
            return
        }
        if backing.save(valid, cloudTokenKeychainAccount) {
            defaults.removeObject(forKey: legacyCloudTokenKey)
        } else {
            defaults.set(valid, forKey: legacyCloudTokenKey)
        }
    }

    public static func clearCloudToken(
        defaults: UserDefaults = .standard,
        secretStore: PangyiSecretBacking? = nil
    ) {
        let backing = resolvedSecretStore(for: defaults, override: secretStore)
        backing.delete(cloudTokenKeychainAccount)
        defaults.removeObject(forKey: legacyCloudTokenKey)
    }
}

// MARK: - Anti-AFK Effective Study Focus Tracker

public final class StudyFocusTracker: @unchecked Sendable {
    private let defaults: UserDefaults
    private let lock = NSLock()
    private let dailyMapKey = "pangyi.focus.dailySeconds.v1"
    private let pendingKey = "pangyi.focus.pendingSyncSeconds.v1"
    private let cheeredKeyPrefix = "pangyi.arena.cheered."

    private var lastInteractionAt: Date?
    private var lastTickAt: Date?
    private var currentActivity: StudyLiveActivity = .general

    public static let defaultIdleThresholdSeconds: TimeInterval = 90

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public static func utcDayKey(for date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public func recordInteraction(activity: StudyLiveActivity, at now: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        currentActivity = activity
        lastInteractionAt = now
        if lastTickAt == nil {
            lastTickAt = now
        }
    }

    public var activeActivity: StudyLiveActivity {
        lock.lock()
        defer { lock.unlock() }
        return currentActivity
    }

    /// Advances effective focus clock if user interacted within `idleThresholdSeconds` (default 90s).
    /// Returns true if counting, false if auto-paused due to inactivity (anti-AFK).
    @discardableResult
    public func tick(
        now: Date = Date(),
        idleThresholdSeconds: TimeInterval = StudyFocusTracker.defaultIdleThresholdSeconds
    ) -> Bool {
        lock.lock()
        defer { lock.unlock() }

        guard let lastInteract = lastInteractionAt else {
            lastTickAt = now
            return false
        }

        let idleDuration = now.timeIntervalSince(lastInteract)
        guard idleDuration >= 0, idleDuration <= idleThresholdSeconds else {
            lastTickAt = now
            return false
        }

        let prevTick = lastTickAt ?? now
        let rawDelta = Int(now.timeIntervalSince(prevTick))
        lastTickAt = now

        guard rawDelta > 0 else { return true }
        let safeDelta = min(30, rawDelta)
        addFocusedSecondsLocked(safeDelta, on: now)
        return true
    }

    public func addFocusedSeconds(_ seconds: Int, on date: Date = Date()) {
        guard seconds > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        addFocusedSecondsLocked(seconds, on: date)
    }

    private func addFocusedSecondsLocked(_ seconds: Int, on date: Date) {
        let day = Self.utcDayKey(for: date)
        var map = loadDailyMapLocked()
        let updated = min(16 * 3600, (map[day] ?? 0) + seconds)
        map[day] = updated
        saveDailyMapLocked(map)

        let pending = defaults.integer(forKey: pendingKey) + seconds
        defaults.set(min(3600, pending), forKey: pendingKey)
    }

    public func consumePendingSyncSeconds() -> Int {
        lock.lock()
        defer { lock.unlock() }
        let pending = defaults.integer(forKey: pendingKey)
        if pending > 0 {
            defaults.set(0, forKey: pendingKey)
        }
        return pending
    }

    public func restorePendingSyncSeconds(_ seconds: Int) {
        guard seconds > 0 else { return }
        lock.lock()
        defer { lock.unlock() }
        let current = defaults.integer(forKey: pendingKey)
        defaults.set(min(3600, current + seconds), forKey: pendingKey)
    }

    public func todaySeconds(on date: Date = Date()) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let map = loadDailyMapLocked()
        return map[Self.utcDayKey(for: date)] ?? 0
    }

    public func weekSeconds(endingOn date: Date = Date()) -> Int {
        lock.lock()
        defer { lock.unlock() }
        let map = loadDailyMapLocked()
        var sum = 0
        for offset in 0..<7 {
            let d = date.addingTimeInterval(TimeInterval(-offset * 86_400))
            sum += map[Self.utcDayKey(for: d)] ?? 0
        }
        return sum
    }

    public func totalSeconds() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return loadDailyMapLocked().values.reduce(0, +)
    }

    public func activeDaysCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return loadDailyMapLocked().values.filter { $0 >= 60 }.count
    }

    // Local cheer tracking for offline companion board
    public func hasCheeredLocally(userId: String, on date: Date = Date()) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let key = cheeredKeyPrefix + Self.utcDayKey(for: date)
        let list = defaults.stringArray(forKey: key) ?? []
        return list.contains(userId)
    }

    public func markCheeredLocally(userId: String, on date: Date = Date()) {
        lock.lock()
        defer { lock.unlock() }
        let key = cheeredKeyPrefix + Self.utcDayKey(for: date)
        var list = defaults.stringArray(forKey: key) ?? []
        if !list.contains(userId) {
            list.append(userId)
            defaults.set(list, forKey: key)
        }
    }

    private func loadDailyMapLocked() -> [String: Int] {
        guard let data = defaults.data(forKey: dailyMapKey),
              let decoded = try? JSONDecoder().decode([String: Int].self, from: data) else {
            return [:]
        }
        return decoded
    }

    private func saveDailyMapLocked(_ map: [String: Int]) {
        if let data = try? JSONEncoder().encode(map) {
            defaults.set(data, forKey: dailyMapKey)
        }
    }
}

// MARK: - Offline Companion Study Arena Fallback Builder

public enum StudyArenaFallbackBuilder {
    private struct CompanionSeed {
        let id: String
        let name: String
        let avatar: PangyiAvatar
        let goal: PangyiStudyGoal
        let motto: String
        let todayMin: Int
        let weekMin: Int
        let totalMin: Int
        let activity: StudyLiveActivity
        let isLive: Bool
        let badges: [StudyArenaBadge]
        let cheers: Int
    }

    private static let companions: [CompanionSeed] = [
        .init(id: "peer_neva", name: "涅瓦河畔的林同学", avatar: .cat, goal: .tem4,
              motto: "Терпе́ние и труд всё перетру́т", todayMin: 78, weekMin: 412, totalMin: 1960,
              activity: .review, isLive: true, badges: [.declensionCrusher, .morningOwl], cheers: 14),
        .init(id: "peer_baikal", name: "贝加尔冰蓝", avatar: .husky, goal: .trki,
              motto: "Доро́гу оси́лит иду́щий", todayMin: 64, weekMin: 355, totalMin: 1120,
              activity: .listening, isLive: true, badges: [.declensionCrusher, .popularBuddy], cheers: 11),
        .init(id: "peer_mgu", name: "莫大夜读星", avatar: .owl, goal: .abroad,
              motto: "Век живи́ — век учи́сь", todayMin: 52, weekMin: 290, totalMin: 980,
              activity: .reading, isLive: true, badges: [.nightOwl], cheers: 8),
        .init(id: "peer_kazan", name: "喀山拉手风琴的陈", avatar: .balalaika, goal: .cet4,
              motto: "Повторе́ние — мать уче́ния", todayMin: 41, weekMin: 220, totalMin: 510,
              activity: .flashcard, isLive: true, badges: [.streakFire], cheers: 7),
        .init(id: "peer_ural", name: "乌拉尔山谷", avatar: .bear, goal: .tem4,
              motto: "Тяжело́ в уче́нии — легко́ в бою́", todayMin: 33, weekMin: 185, totalMin: 260,
              activity: .grammar, isLive: false, badges: [], cheers: 5),
        .init(id: "peer_tea", name: "大列巴配红茶", avatar: .samovar, goal: .hobby,
              motto: "Глаза́ боя́тся, а ру́ки де́лают", todayMin: 24, weekMin: 132, totalMin: 140,
              activity: .speaking, isLive: true, badges: [.popularBuddy], cheers: 9),
        .init(id: "peer_train", name: "西伯利亚慢车", avatar: .train, goal: .cet4,
              motto: "Зна́ние — си́ла", todayMin: 15, weekMin: 86, totalMin: 75,
              activity: .writing, isLive: false, badges: [], cheers: 3),
        .init(id: "peer_start", name: "初识西里尔的小舟", avatar: .matryoshka, goal: .hobby,
              motto: "Уче́нье — свет, а неуче́нье — тьма", todayMin: 8, weekMin: 42, totalMin: 42,
              activity: .lookup, isLive: true, badges: [], cheers: 2)
    ]

    public static func build(
        scope: LeaderboardScope,
        goal: PangyiStudyGoal,
        meUser: AuthUserProfile?,
        myTodaySeconds: Int,
        myWeekSeconds: Int,
        myTotalSeconds: Int,
        myActivity: StudyLiveActivity,
        cheeredIds: Set<String> = [],
        ru: Bool = false
    ) -> LeaderboardResponse {
        let myId = meUser?.id ?? "local_me"
        let myName = meUser?.displayName ?? (ru ? "Вы (Гость)" : "我（游客伴学）")
        let myAvatar = meUser?.avatarId ?? PangyiAvatar.cosmonaut.rawValue
        let myGoal = meUser?.studyGoal ?? PangyiStudyGoal.cet4.rawValue
        let myMotto = meUser?.mottoRu ?? PangyiRussianMottos.all[0].ruStressed
        let myCheers = meUser?.cheersReceived ?? 0

        var myBadges: [String] = []
        if myTodaySeconds >= 3600 { myBadges.append(StudyArenaBadge.declensionCrusher.rawValue) }
        if myWeekSeconds >= 7 * 900 { myBadges.append(StudyArenaBadge.streakFire.rawValue) }

        func metric(_ today: Int, _ week: Int, _ total: Int) -> Int {
            switch scope {
            case .today: return today
            case .week, .league: return week
            case .total: return total
            }
        }

        let myStation = AuthStationPayload.from(totalSeconds: myTotalSeconds)
        var rawEntries: [LeaderboardEntry] = [
            LeaderboardEntry(
                rank: 0,
                userId: myId,
                displayName: myName,
                avatarId: myAvatar,
                studyGoal: myGoal,
                mottoRu: myMotto,
                focusSeconds: metric(myTodaySeconds, myWeekSeconds, myTotalSeconds),
                todaySeconds: myTodaySeconds,
                weekSeconds: myWeekSeconds,
                totalSeconds: myTotalSeconds,
                station: myStation,
                currentActivity: myActivity.rawValue,
                isLiveNow: true,
                badges: myBadges,
                cheersReceived: myCheers,
                cheeredByMeToday: false,
                isMe: true
            )
        ]

        for peer in companions {
            let tSec = peer.todayMin * 60
            let wSec = peer.weekMin * 60
            let totSec = peer.totalMin * 60
            let bonusCheer = cheeredIds.contains(peer.id) ? 1 : 0
            rawEntries.append(
                LeaderboardEntry(
                    rank: 0,
                    userId: peer.id,
                    displayName: peer.name,
                    avatarId: peer.avatar.rawValue,
                    studyGoal: peer.goal.rawValue,
                    mottoRu: peer.motto,
                    focusSeconds: metric(tSec, wSec, totSec),
                    todaySeconds: tSec,
                    weekSeconds: wSec,
                    totalSeconds: totSec,
                    station: AuthStationPayload.from(totalSeconds: totSec),
                    currentActivity: peer.activity.rawValue,
                    isLiveNow: peer.isLive,
                    badges: peer.badges.map(\.rawValue),
                    cheersReceived: peer.cheers + bonusCheer,
                    cheeredByMeToday: cheeredIds.contains(peer.id),
                    isMe: false
                )
            )
        }

        let filtered = rawEntries.filter { entry in
            if goal != .all && entry.studyGoal != goal.rawValue && !entry.isMe {
                return false
            }
            if scope == .league && entry.station.id != myStation.id && !entry.isMe {
                return false
            }
            return true
        }

        let sorted = filtered.sorted { lhs, rhs in
            if lhs.focusSeconds != rhs.focusSeconds { return lhs.focusSeconds > rhs.focusSeconds }
            if lhs.totalSeconds != rhs.totalSeconds { return lhs.totalSeconds > rhs.totalSeconds }
            return lhs.displayName < rhs.displayName
        }

        let ranked: [LeaderboardEntry] = sorted.enumerated().map { idx, e in
            LeaderboardEntry(
                rank: idx + 1,
                userId: e.userId,
                displayName: e.displayName,
                avatarId: e.avatarId,
                studyGoal: e.studyGoal,
                mottoRu: e.mottoRu,
                focusSeconds: e.focusSeconds,
                todaySeconds: e.todaySeconds,
                weekSeconds: e.weekSeconds,
                totalSeconds: e.totalSeconds,
                station: e.station,
                currentActivity: e.currentActivity,
                isLiveNow: e.isLiveNow,
                badges: e.badges,
                cheersReceived: e.cheersReceived,
                cheeredByMeToday: e.cheeredByMeToday,
                isMe: e.isMe
            )
        }

        let myRanked = ranked.first(where: \.isMe)
        var gapSec = 0
        var targetName: String? = nil
        if let me = myRanked, me.rank > 1 {
            let ahead = ranked[me.rank - 2]
            gapSec = max(60, ahead.focusSeconds - me.focusSeconds + 60)
            targetName = ahead.displayName
        }

        return LeaderboardResponse(
            scope: scope.rawValue,
            goal: goal.rawValue,
            leagueStation: scope == .league ? myStation.id : nil,
            serverTime: ISO8601DateFormatter().string(from: Date()),
            totalLearners: ranked.count,
            myEntry: myRanked,
            nextTargetGapSeconds: gapSec,
            nextTargetName: targetName,
            entries: ranked,
            isOfflineFallback: true
        )
    }

    public static func formatDuration(_ seconds: Int, ru: Bool) -> String {
        let totalMin = max(0, seconds / 60)
        let h = totalMin / 60
        let m = totalMin % 60
        if h > 0 {
            return ru ? "\(h) ч \(m) мин" : "\(h)小时\(m)分"
        }
        return ru ? "\(m) мин" : "\(m)分钟"
    }
}


// MARK: - Local-First Offline Account Registry (Seamless Fallback Before Cloud Deploy)

public enum LocalOfflineAccountRegistry {
    private struct StoredAccount: Codable {
        let user: AuthUserProfile
        let salt: String
        let passwordHash: String
        let initialFocusSeconds: Int
    }

    private static let accountsKey = "pangyi.auth.localAccounts.v1"
    private static let hashV2Prefix = "v2:"
    private static let hashV2Rounds = 10_000

    private static func legacyHashV1(password: String, salt: String) -> String {
        let input = Data((salt + ":" + password).utf8)
        #if canImport(CryptoKit)
        let digest = SHA256.hash(data: input)
        return digest.map { String(format: "%02x", $0) }.joined()
        #else
        return input.base64EncodedString()
        #endif
    }

    private static func hashV2(password: String, salt: String) -> String {
        #if canImport(CryptoKit)
        let key = SymmetricKey(data: Data(salt.utf8))
        var state = Data(HMAC<SHA256>.authenticationCode(for: Data(("pangyi-local-v2:" + password).utf8), using: key))
        for _ in 1..<hashV2Rounds {
            state = Data(HMAC<SHA256>.authenticationCode(for: state, using: key))
        }
        return hashV2Prefix + state.map { String(format: "%02x", $0) }.joined()
        #else
        return legacyHashV1(password: password, salt: salt)
        #endif
    }

    private static func constantTimeEqual(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        guard a.count == b.count else { return false }
        var diff: UInt8 = 0
        for i in 0..<a.count {
            diff |= a[i] ^ b[i]
        }
        return diff == 0
    }

    private static func verify(password: String, salt: String, storedHash: String) -> (matched: Bool, needsUpgrade: Bool) {
        if storedHash.hasPrefix(hashV2Prefix) {
            return (constantTimeEqual(hashV2(password: password, salt: salt), storedHash), false)
        }
        let legacyMatch = constantTimeEqual(legacyHashV1(password: password, salt: salt), storedHash)
        return (legacyMatch, legacyMatch)
    }

    private static func loadAll(defaults: UserDefaults) -> [StoredAccount] {
        guard let data = defaults.data(forKey: accountsKey),
              let decoded = try? JSONDecoder().decode([StoredAccount].self, from: data) else {
            return []
        }
        return decoded
    }

    private static func saveAll(_ items: [StoredAccount], defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(items) {
            defaults.set(data, forKey: accountsKey)
        }
    }

    public static func register(
        username: String,
        email: String?,
        password: String,
        displayName: String?,
        avatarId: String,
        studyGoal: String,
        mottoRu: String,
        guestFocusSeconds: Int,
        defaults: UserDefaults = .standard
    ) throws -> AuthSessionPayload {
        let cleanUser = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = email?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validUserPattern = #"^[A-Za-z0-9_.\-]{3,24}$"#
        guard cleanUser.range(of: validUserPattern, options: .regularExpression) != nil else {
            throw AuthAPIError.invalidUsername
        }
        if let cleanEmail, !cleanEmail.isEmpty {
            let emailPattern = #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#
            guard cleanEmail.range(of: emailPattern, options: .regularExpression) != nil else {
                throw AuthAPIError.invalidEmail
            }
        }
        guard password.count >= 6, password.count <= 72 else {
            throw AuthAPIError.invalidPassword
        }

        var existing = loadAll(defaults: defaults)
        let lowerUser = cleanUser.lowercased()
        let lowerEmail = cleanEmail.flatMap { $0.isEmpty ? nil : $0.lowercased() }

        if existing.contains(where: { $0.user.username.lowercased() == lowerUser }) {
            throw AuthAPIError.usernameTaken
        }
        if let lowerEmail, existing.contains(where: { $0.user.email?.lowercased() == lowerEmail }) {
            throw AuthAPIError.emailTaken
        }

        let userId = "local_u_" + UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(12)
        let resolvedName = (displayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? cleanUser
        let resolvedMotto = mottoRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? PangyiRussianMottos.all[0].ruStressed
            : mottoRu.trimmingCharacters(in: .whitespacesAndNewlines)
        let nowIso = ISO8601DateFormatter().string(from: Date())
        let user = AuthUserProfile(
            id: String(userId),
            username: cleanUser,
            email: (cleanEmail?.isEmpty == false) ? cleanEmail : nil,
            displayName: String(resolvedName.prefix(24)),
            avatarId: avatarId,
            studyGoal: studyGoal,
            mottoRu: String(resolvedMotto.prefix(80)),
            isAnonymousOnBoard: true,
            leaderboardPublic: false,
            currentActivity: "general",
            cheersReceived: 0,
            createdAt: nowIso
        )
        let salt = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let record = StoredAccount(
            user: user,
            salt: salt,
            passwordHash: hashV2(password: password, salt: salt),
            initialFocusSeconds: max(0, guestFocusSeconds)
        )
        existing.append(record)
        saveAll(existing, defaults: defaults)

        let stats = AuthStudyStats(
            todaySeconds: max(0, guestFocusSeconds),
            weekSeconds: max(0, guestFocusSeconds),
            totalSeconds: max(0, guestFocusSeconds),
            activeDays: guestFocusSeconds >= 60 ? 1 : 0,
            station: AuthStationPayload.from(totalSeconds: max(0, guestFocusSeconds))
        )
        return AuthSessionPayload(token: "local_offline_\(user.id)", user: user, stats: stats)
    }

    public static func login(
        identifier: String,
        password: String,
        tracker: StudyFocusTracker,
        defaults: UserDefaults = .standard
    ) throws -> AuthSessionPayload {
        let lowerId = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowerId.isEmpty, !password.isEmpty else {
            throw AuthAPIError.invalidCredentials
        }
        var accounts = loadAll(defaults: defaults)
        guard let idx = accounts.firstIndex(where: {
            $0.user.username.lowercased() == lowerId || $0.user.email?.lowercased() == lowerId
        }) else {
            throw AuthAPIError.invalidCredentials
        }
        let found = accounts[idx]
        let check = verify(password: password, salt: found.salt, storedHash: found.passwordHash)
        guard check.matched else {
            throw AuthAPIError.invalidCredentials
        }
        if check.needsUpgrade {
            accounts[idx] = StoredAccount(
                user: found.user,
                salt: found.salt,
                passwordHash: hashV2(password: password, salt: found.salt),
                initialFocusSeconds: found.initialFocusSeconds
            )
            saveAll(accounts, defaults: defaults)
        }
        let today = max(tracker.todaySeconds(), found.initialFocusSeconds)
        let week = max(tracker.weekSeconds(), found.initialFocusSeconds)
        let total = max(tracker.totalSeconds(), found.initialFocusSeconds)
        let stats = AuthStudyStats(
            todaySeconds: today,
            weekSeconds: week,
            totalSeconds: total,
            activeDays: max(1, tracker.activeDaysCount()),
            station: AuthStationPayload.from(totalSeconds: total)
        )
        return AuthSessionPayload(token: "local_offline_\(found.user.id)", user: found.user, stats: stats)
    }

    public static func updateProfile(
        userId: String,
        displayName: String,
        avatarId: String,
        studyGoal: String,
        mottoRu: String,
        isAnonymousOnBoard: Bool,
        defaults: UserDefaults = .standard
    ) -> AuthUserProfile? {
        var accounts = loadAll(defaults: defaults)
        guard let idx = accounts.firstIndex(where: { $0.user.id == userId }) else { return nil }
        let old = accounts[idx]
        let updatedUser = AuthUserProfile(
            id: old.user.id,
            username: old.user.username,
            email: old.user.email,
            displayName: String(displayName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(24)),
            avatarId: avatarId,
            studyGoal: studyGoal,
            mottoRu: String(mottoRu.trimmingCharacters(in: .whitespacesAndNewlines).prefix(80)),
            isAnonymousOnBoard: isAnonymousOnBoard,
            leaderboardPublic: old.user.leaderboardPublic,
            currentActivity: old.user.currentActivity,
            cheersReceived: old.user.cheersReceived,
            createdAt: old.user.createdAt
        )
        accounts[idx] = StoredAccount(
            user: updatedUser,
            salt: old.salt,
            passwordHash: old.passwordHash,
            initialFocusSeconds: old.initialFocusSeconds
        )
        saveAll(accounts, defaults: defaults)
        return updatedUser
    }

    public static func deleteAccount(userId: String, defaults: UserDefaults = .standard) {
        let remaining = loadAll(defaults: defaults).filter { $0.user.id != userId }
        saveAll(remaining, defaults: defaults)
    }
}
