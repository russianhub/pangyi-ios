import Foundation

public enum AppThemePreference: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case system
    case light
    case dark

    public var id: String { rawValue }

    public var titleZh: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色日间"
        case .dark: return "深色护眼"
        }
    }

    public var titleRu: String {
        switch self {
        case .system: return "Системная"
        case .light: return "Светлая"
        case .dark: return "Тёмная"
        }
    }
}

public enum AppFontScalePreference: String, CaseIterable, Identifiable, Codable, Sendable, Hashable {
    case standard
    case large
    case extraLarge

    public var id: String { rawValue }

    public var titleZh: String {
        switch self {
        case .standard: return "标准字号"
        case .large: return "舒适大字"
        case .extraLarge: return "护眼超大"
        }
    }

    public var titleRu: String {
        switch self {
        case .standard: return "Обычный"
        case .large: return "Крупный"
        case .extraLarge: return "Очень крупный"
        }
    }
}

public struct AppPreferences: Codable, Equatable, Sendable {
    public var theme: AppThemePreference
    public var showStressHighlights: Bool
    public var fontScale: AppFontScalePreference
    public var speechRate: Double
    public var autoSpeakOnFlip: Bool
    public var hapticsEnabled: Bool
    public var ebbinghausIntensity: EbbinghausIntensity
    public var dailyReviewGoal: Int

    public static let `default` = AppPreferences(
        theme: .system,
        showStressHighlights: true,
        fontScale: .standard,
        speechRate: 0.90,
        autoSpeakOnFlip: true,
        hapticsEnabled: true,
        ebbinghausIntensity: .standard,
        dailyReviewGoal: 15
    )

    public init(
        theme: AppThemePreference = .system,
        showStressHighlights: Bool = true,
        fontScale: AppFontScalePreference = .standard,
        speechRate: Double = 0.90,
        autoSpeakOnFlip: Bool = true,
        hapticsEnabled: Bool = true,
        ebbinghausIntensity: EbbinghausIntensity = .standard,
        dailyReviewGoal: Int = 15
    ) {
        self.theme = theme
        self.showStressHighlights = showStressHighlights
        self.fontScale = fontScale
        self.speechRate = min(1.15, max(0.65, speechRate))
        self.autoSpeakOnFlip = autoSpeakOnFlip
        self.hapticsEnabled = hapticsEnabled
        self.ebbinghausIntensity = ebbinghausIntensity
        self.dailyReviewGoal = min(100, max(5, dailyReviewGoal))
    }
}

public enum AppPreferencesStore {
    private static let key = "pangyi.appPreferences.v1"

    public static func load(defaults: UserDefaults = .standard) -> AppPreferences {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data) else {
            return .default
        }
        return decoded
    }

    public static func save(_ prefs: AppPreferences, defaults: UserDefaults = .standard) {
        let clamped = AppPreferences(
            theme: prefs.theme,
            showStressHighlights: prefs.showStressHighlights,
            fontScale: prefs.fontScale,
            speechRate: prefs.speechRate,
            autoSpeakOnFlip: prefs.autoSpeakOnFlip,
            hapticsEnabled: prefs.hapticsEnabled,
            ebbinghausIntensity: prefs.ebbinghausIntensity,
            dailyReviewGoal: prefs.dailyReviewGoal
        )
        if let data = try? JSONEncoder().encode(clamped) {
            defaults.set(data, forKey: key)
        }
        StudyPlanGoalStore.saveGoal(clamped.dailyReviewGoal)
    }

    public static func reset(defaults: UserDefaults = .standard) -> AppPreferences {
        defaults.removeObject(forKey: key)
        StudyPlanGoalStore.saveGoal(AppPreferences.default.dailyReviewGoal)
        return .default
    }
}
