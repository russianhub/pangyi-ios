import SwiftUI
import PangyiCore

@main
struct PangyiApp: App {
    @AppStorage("interfaceLanguage", store: PangyiApp.interfaceDefaults)
    private var interfaceLanguage = InterfaceLanguage.system
    private let api = APIClient(baseURL: (Bundle.main.object(forInfoDictionaryKey: "PangyiAPIBaseURL") as? String)
        .flatMap { URL(string: $0) })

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

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    TranslationScreen(api: api)
                }
                .tabItem { Label("tab.translate", systemImage: "character.bubble") }

                NavigationStack {
                    DictionaryScreen(api: api)
                }
                .tabItem { Label("tab.dictionary", systemImage: "book") }

                NavigationStack {
                    ContentUnavailableView("review.pending", systemImage: "calendar",
                                           description: Text("review.description"))
                        .navigationTitle("tab.review")
                }
                .tabItem { Label("tab.review", systemImage: "calendar") }

                NavigationStack {
                    SettingsScreen(language: $interfaceLanguage, apiAvailable: api.isConfigured)
                }
                .tabItem { Label("tab.profile", systemImage: "person.crop.circle") }
            }
            .tint(Color("PangyiAccent"))
            .environment(\.locale, interfaceLanguage.locale)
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

struct SettingsScreen: View {
    @Binding var language: InterfaceLanguage
    let apiAvailable: Bool

    var body: some View {
        Form {
            Picker("settings.language", selection: $language) {
                ForEach(InterfaceLanguage.allCases) { option in
                    Text(option.label).tag(option)
                }
            }
            .pickerStyle(.menu)
                .accessibilityIdentifier("settings.interfaceLanguage")
            Section("settings.service") {
                Label(apiAvailable ? "service.configured" : "service.unconfigured",
                      systemImage: apiAvailable ? "network" : "network.slash")
                Text("settings.privacy").foregroundStyle(.secondary)
            }
            Section("settings.account") {
                Text("settings.account.pending").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("tab.profile")
    }
}
