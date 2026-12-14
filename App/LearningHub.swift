import SwiftUI
import PangyiCore

private enum LearningRoute: Hashable {
    case hub
    case feature(String)
}

private extension Locale {
    var usesRussian: Bool { language.languageCode?.identifier == "ru" }
}

private extension LearningFeature {
    static let directTabs: Set<String> = ["translate", "dictionary", "review"]
    static let exercises: Set<String> = ["alphabet", "stress", "grammar", "spelling"]
    var available: Bool {
        Self.directTabs.contains(id) || Self.exercises.contains(id)
            || ["readingSample", "listenSample", "favorites"].contains(id)
    }
}

struct LearningStack<Content: View>: View {
    @Binding var tab: String
    let api: APIClient
    let store: StudyRepository
    @ViewBuilder let content: () -> Content
    @State private var path: [LearningRoute] = []
    @Environment(\.locale) private var locale

    var body: some View {
        NavigationStack(path: $path) {
            content()
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        NavigationLink(value: LearningRoute.hub) {
                            Label(locale.usesRussian ? "Все разделы" : "全部功能", systemImage: "square.grid.2x2")
                        }
                        .accessibilityIdentifier("learning.open")
                    }
                }
                .navigationDestination(for: LearningRoute.self) { route in
                    switch route {
                    case .hub:
                        LearningHub(ru: locale.usesRussian) { id in
                            if LearningFeature.directTabs.contains(id) {
                                path.removeAll()
                                tab = id
                            } else {
                                path.append(.feature(id))
                            }
                        }
                    case .feature(let id):
                        if LearningFeature.exercises.contains(id) {
                            LearningPractice(id: id, ru: locale.usesRussian)
                        } else if id == "favorites" {
                            SavedWords(store: store)
                        } else if id == "readingSample" || id == "listenSample" {
                            SentenceLesson(listening: id == "listenSample", ru: locale.usesRussian,
                                           api: api, store: store)
                        }
                    }
                }
        }
        .onChange(of: tab) { path.removeAll() }
    }
}

struct LearningShortcuts: View {
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var size
    private let links = ["stress", "listenSample", "readingSample", "grammar"]
    var body: some View {
        let ru = locale.usesRussian
        VStack(spacing: 16) {
            HStack {
                Text(ru ? "Мини-уроки" : "随手练习").font(.headline)
                Spacer()
                NavigationLink(value: LearningRoute.hub) {
                    HStack(spacing: 4) {
                        Text(ru ? "Все разделы" : "全部功能")
                        Image(systemName: "chevron.right").font(.caption)
                    }
                    .font(.subheadline)
                }.accessibilityIdentifier("learning.all")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: size.isAccessibilitySize ? 1 : (ru || size > .large ? 2 : 4)), spacing: 16) {
                ForEach(links, id: \.self) { id in
                    if let feature = LearningFeature.all.first(where: { $0.id == id }) {
                        NavigationLink(value: LearningRoute.feature(id)) {
                            VStack(spacing: 8) {
                                FeatureIcon(feature: feature)
                                Text(feature.title(ru)).font(.subheadline).multilineTextAlignment(.center)
                            }.frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("quick." + id)
                    }
                }
            }
        }.padding(.horizontal, 4)
    }
}

private struct FeatureIcon: View {
    let feature: LearningFeature
    private var color: Color {
        switch feature.group {
        case .study, .translate: Color("PangyiAccent")
        case .reading, .dictionary: .teal
        case .audio, .social: .indigo
        case .tools, .exams: .blue
        }
    }
    var body: some View {
        Image(systemName: feature.icon)
            .font(.title3.weight(.medium)).foregroundStyle(color)
            .frame(width: 44, height: 44)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
            .accessibilityHidden(true)
    }
}

private struct LearningHub: View {
    let ru: Bool
    let open: (String) -> Void
    @State private var search = ""
    @State private var availableOnly = false

    private var matches: [LearningFeature] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return LearningFeature.all.filter { feature in
            (!availableOnly || feature.available) && (query.isEmpty ||
                [feature.title(true), feature.title(false), feature.detail(true), feature.detail(false)]
                    .contains { $0.localizedCaseInsensitiveContains(query) })
        }
    }

    var body: some View {
        let visible = matches
        List {
            Toggle(ru ? "Только доступные" : "只看可体验功能", isOn: $availableOnly)
                .accessibilityIdentifier("learning.filter")
            if visible.isEmpty {
                ContentUnavailableView.search(text: search)
            }
            ForEach(LearningGroup.allCases) { group in
                let entries = visible.filter { $0.group == group }
                if !entries.isEmpty {
                    Section(group.title(ru)) {
                        ForEach(entries) { feature in
                            if feature.available {
                                Button { open(feature.id) } label: { row(feature) }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("feature." + feature.id)
                            } else {
                                row(feature)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Все разделы" : "全部功能")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $search, prompt: Text(ru ? "Поиск функций" : "搜索功能，如听写、变格"))
    }

    private func row(_ item: LearningFeature) -> some View {
        HStack(spacing: 12) {
            FeatureIcon(feature: item)
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title(ru)).font(.headline)
                Text(item.detail(ru)).font(.footnote).foregroundStyle(.secondary)
                if !item.available {
                    Text(ru ? "В планах" : "规划中").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                } else if LearningFeature.exercises.contains(item.id) || item.id.hasSuffix("Sample") {
                    Text(ru ? "Демо" : "示例体验").font(.caption.weight(.medium)).foregroundStyle(Color("PangyiAccent"))
                }
            }
            Spacer(minLength: 0)
            if item.available {
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

private struct SavedWords: View {
    let store: StudyRepository
    @State private var query = ""
    var body: some View {
        let items = store.allItems().filter {
            query.isEmpty || [$0.russianText, $0.chineseMeaning, $0.lemma ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
        List(items) { item in
            VStack(alignment: .leading, spacing: 6) {
                Text(item.stressedText ?? item.russianText).font(.headline)
                Text(item.chineseMeaning)
                if let context = item.contextSentence { Text(context).foregroundStyle(.secondary) }
            }
        }
        .overlay {
            if items.isEmpty {
                if query.isEmpty {
                    ContentUnavailableView("review.empty.title", systemImage: "bookmark", description: Text("review.empty.description"))
                } else {
                    ContentUnavailableView.search(text: query)
                }
            }
        }
        .navigationTitle("study.saved.list")
        .searchable(text: $query, prompt: Text("study.search"))
    }
}

private struct SentenceLesson: View {
    let listening: Bool
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @StateObject private var speech = SpeechPlayer()
    @State private var selected: Word?
    @State private var revealed: Set<Int> = []
    @State private var speechFailed = false
    private struct Word: Identifiable {
        let id = UUID()
        let token: RussianTextToken
        let sentence: String
    }
    private let lines = [
        ("Утром я проснулся с болью в горле.", "早上醒来时，我觉得喉咙疼。"),
        ("Мне нужно записаться к врачу.", "我需要预约看医生。"),
        ("Я позвонил в поликлинику.", "我给门诊部打了电话。"),
        ("Меня записали на три часа дня.", "他们给我约了下午三点。")
    ]

    var body: some View {
        List {
            Section {
                Text(ru ? "Запись к врачу" : "预约看医生").font(.title2.bold())
                Text(ru ? "Демо · Нажмите на слово для поиска. Озвучка системным голосом." : "示例体验 · 点词在线查义，使用系统语音朗读。")
                    .font(.subheadline).foregroundStyle(.secondary)
                if speechFailed { Text("speech.unavailable") }
            }
            ForEach(lines.indices, id: \.self) { index in
                let pair = lines[index]
                Section {
                    if !listening || revealed.contains(index) {
                        RussianInteractiveText(text: pair.0) { token in
                            speech.stop()
                            selected = Word(token: token, sentence: pair.0)
                        }
                    }
                    if revealed.contains(index) { Text(pair.1).foregroundStyle(.secondary) }
                    HStack {
                        Button {
                            speechFailed = !speech.play(pair.0)
                        } label: {
                            Label((ru ? "Фраза " : "朗读 ") + String(index + 1), systemImage: "speaker.wave.2")
                        }
                        Spacer()
                        Button {
                            if revealed.contains(index) { revealed.remove(index) } else { revealed.insert(index) }
                        } label: {
                            Text(revealed.contains(index) ? (ru ? "Скрыть" : "收起") :
                                 (ru ? "Показать" : (listening ? "显示原文和译文" : "显示译文")))
                        }
                    }.buttonStyle(.borderless)
                }
            }
        }
        .navigationTitle(listening ? (ru ? "Аудирование" : "逐句听读") : (ru ? "Чтение" : "阅读点词"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selected, onDismiss: { speech.stop() }) { word in
            WordLookupSheet(token: word.token, contextSentence: word.sentence, api: api,
                            studyRepository: store, onSpeak: { speech.play($0) })
        }
        .onDisappear { speech.stop() }
    }
}
