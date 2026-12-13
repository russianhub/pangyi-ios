import SwiftUI
import PangyiCore

@main
struct PangyiApp: App {
    @AppStorage("interfaceLanguage", store: PangyiApp.interfaceDefaults)
    private var interfaceLanguage = InterfaceLanguage.system
    private static let defaultAPIBaseURL = URL(string: "https://pangyi-ios-api.knm376870.workers.dev")!
    private let api: APIClient = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] == "1" {
            if ProcessInfo.processInfo.environment["PANGYI_TEST_TIMEOUT"] == "1" {
                let config = URLSessionConfiguration.ephemeral
                config.protocolClasses = [TranslationTimeoutFixture.self]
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
        return APIClient(baseURL: resolved)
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

    var body: some Scene {
        WindowGroup {
            TabView {
                NavigationStack {
                    TranslationScreen(api: api, studyRepository: studyRepository)
                }
                .tabItem { Label("tab.translate", systemImage: "character.bubble") }

                NavigationStack {
                    DictionaryScreen(api: api, studyRepository: studyRepository)
                }
                .tabItem { Label("tab.dictionary", systemImage: "book") }

                NavigationStack {
                    ReviewScreen(api: api, studyRepository: studyRepository)
                }
                .tabItem { Label("tab.review", systemImage: "calendar") }

                NavigationStack {
                    SettingsScreen(language: $interfaceLanguage, apiAvailable: api.isConfigured,
                                   studyRepository: studyRepository)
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
    let studyRepository: StudyRepository
    @State private var confirmsClear = false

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
            Section {
                Button("study.clear.all", role: .destructive) { confirmsClear = true }
                    .confirmationDialog("study.clear.all", isPresented: $confirmsClear, titleVisibility: .visible) {
                        Button("study.clear.all", role: .destructive) {
                            studyRepository.clearAllFavorites()
                            studyRepository.clearSessionHistory()
                        }
                    }
            }
        }
        .navigationTitle("tab.profile")
    }
}

#if DEBUG
private final class TranslationTimeoutFixture: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.timedOut))
    }
    override func stopLoading() {}
}
#endif
