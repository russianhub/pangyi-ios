import SwiftUI
import PangyiCore

enum LearningRoute: Hashable {
    case hub
    case feature(String)
}

private extension Locale {
    var usesRussian: Bool { language.languageCode?.identifier == "ru" }
}

private extension LearningFeature {
    static let directTabs: Set<String> = ["translate", "dictionary", "review"]
    static let exercises: Set<String> = ["alphabet", "stress", "spelling"]
    var available: Bool {
        Self.directTabs.contains(id) || Self.exercises.contains(id)
            || [
                "readingSample", "articles", "notes", "news",
                "listenSample", "playlist", "dictation", "mixedSpeech",
                "scenario", "pronunciation", "interpret", "simultaneous",
                "mock", "pastPapers", "topics", "mistakes", "scanQuestion",
                "camera", "alternatives", "document", "media",
                "plan", "drills", "games", "spelling",
                "phonics", "typing", "cursive", "names", "dialects", "transcription",
                "roots", "context", "accentMark",
                "aiTranslate", "syntax", "writing", "tutor", "dialogue", "slavic",
                "library", "videos", "filmWords", "podcasts",
                "statistics", "checkIn", "rewards", "widgets",
                "sync", "ranking", "teams",
                "favorites", "wordbooks", "grammar", "knowledge", "forms", "lookup"
            ].contains(id)
    }
}

struct LearningStack<Content: View>: View {
    @Binding var path: [LearningRoute]
    let openTab: (String) -> Void
    let api: APIClient
    let store: StudyRepository
    let wordBooks: WordBooksSession
    let grammar: GrammarSession
    let morphology: MorphologySession
    let listening: ListeningSession
    let reading: ReadingSession
    let speaking: SpeakingSession
    let exams: ExamsSession
    let studyLoop: StudyLoopSession
    let lexiconExtensions: LexiconExtensionsSession
    let assist: AssistSession
    let resources: ResourcesSession
    @ViewBuilder let content: () -> Content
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
                            if id == "translate" {
                                path = [.feature(id)]
                            } else if LearningFeature.directTabs.contains(id) {
                                path.removeAll()
                                openTab(id)
                            } else {
                                path.append(.feature(id))
                            }
                        }
                    case .feature(let id):
                        let _ = StudyRecordsEngine.saveLastOpenedFeature(id)
                        if id == "translate" {
                            TranslationScreen(api: api, studyRepository: store)
                        } else if id == "grammar" || id == "knowledge" {
                            GrammarCourseView(api: api, ru: locale.usesRussian, session: grammar, searchFirst: id == "knowledge", openFeature: { path.append(.feature($0)) })
                        } else if id == "grammarDemo" {
                            LearningPractice(id: "grammar", ru: locale.usesRussian)
                        } else if id == "forms" || id == "stress" {
                            MorphologyCourseView(api: api, ru: locale.usesRussian, session: morphology, startWithPractice: id == "stress")
                        } else if id == "stressDemo" {
                            LearningPractice(id: "stress", ru: locale.usesRussian)
                        } else if id == "wordbooks" {
                            WordBookCourse(api: api, ru: locale.usesRussian, store: store, session: wordBooks)
                        } else if id == "alphabet" {
                            AlphabetCourse(api: api, ru: locale.usesRussian)
                        } else if id == "alphabetDemo" {
                            LearningPractice(id: "alphabet", ru: locale.usesRussian)
                        } else if id == "spelling" {
                            SpellingTrainerView(ru: locale.usesRussian, api: api, store: store, openReview: { path.removeAll(); openTab("review") }, session: studyLoop)
                        } else if LearningFeature.exercises.contains(id) {
                            LearningPractice(id: id, ru: locale.usesRussian)
                        } else if id == "lookup" {
                            QuickLookupScreen(api: api, studyRepository: store, ru: locale.usesRussian)
                        } else if id == "favorites" {
                            SavedWords(store: store, api: api, ru: locale.usesRussian, openReview: { path.removeAll(); openTab("review") })
                        } else if id == "listenSample" {
                            ListeningCourseView(api: api, ru: locale.usesRussian, store: store, session: listening)
                        } else if id == "playlist" {
                            WordPlaylistView(ru: locale.usesRussian, store: store, api: api)
                        } else if id == "dictation" {
                            DictationPracticeView(ru: locale.usesRussian, session: listening, api: api)
                        } else if id == "mixedSpeech" {
                            MixedSpeechView(ru: locale.usesRussian, store: store)
                        } else if id == "readingSample" {
                            ReadingSampleView(ru: locale.usesRussian, api: api, store: store, session: reading)
                        } else if id == "articles" {
                            GradedArticlesView(ru: locale.usesRussian, api: api, store: store, session: reading)
                        } else if id == "notes" {
                            ReadingNotesView(ru: locale.usesRussian, api: api, store: store, session: reading)
                        } else if id == "news" {
                            NewsReadingView(ru: locale.usesRussian, api: api, store: store, session: reading)
                        } else if id == "scenario" {
                            SpeakingScenarioView(ru: locale.usesRussian, api: api, session: speaking, store: store)
                        } else if id == "pronunciation" {
                            PronunciationPracticeView(ru: locale.usesRussian, api: api, session: speaking)
                        } else if id == "interpret" {
                            VoiceInterpretView(ru: locale.usesRussian, api: api)
                        } else if id == "simultaneous" {
                            SimultaneousRehearsalView(ru: locale.usesRussian, api: api, session: speaking)
                        } else if id == "mock" {
                            MockExamView(ru: locale.usesRussian, api: api, session: exams)
                        } else if id == "pastPapers" {
                            PastPapersView(ru: locale.usesRussian, api: api, session: exams)
                        } else if id == "topics" {
                            GrammarTopicsExamView(ru: locale.usesRussian, api: api, session: exams)
                        } else if id == "mistakes" {
                            MistakesReviewView(ru: locale.usesRussian, api: api, session: exams, grammarSession: grammar, store: store)
                        } else if id == "scanQuestion" {
                            ScanQuestionView(ru: locale.usesRussian, api: api, session: exams, store: store)
                        } else if id == "camera" {
                            CameraTranslateView(ru: locale.usesRussian, api: api, store: store, listening: listening)
                        } else if id == "alternatives" {
                            TranslationAlternativesView(ru: locale.usesRussian, api: api, store: store)
                        } else if id == "document" {
                            DocumentTranslateView(ru: locale.usesRussian, api: api, store: store, listening: listening)
                        } else if id == "media" {
                            MediaTranslateView(ru: locale.usesRussian, api: api, store: store)
                        } else if id == "plan" {
                            StudyPlanView(ru: locale.usesRussian, api: api, store: store, openReview: { path.removeAll(); openTab("review") }, session: studyLoop)
                        } else if id == "drills" {
                            VocabDrillsView(ru: locale.usesRussian, api: api, store: store, openReview: { path.removeAll(); openTab("review") }, session: studyLoop)
                        } else if id == "games" {
                            WordGamesView(ru: locale.usesRussian, api: api, store: store, openReview: { path.removeAll(); openTab("review") }, session: studyLoop)
                        } else if id == "phonics" {
                            PhonicsPracticeView(ru: locale.usesRussian)
                        } else if id == "typing" {
                            RussianTypingView(ru: locale.usesRussian)
                        } else if id == "cursive" {
                            CursivePreviewView(ru: locale.usesRussian)
                        } else if id == "names" {
                            NameTransliterationView(ru: locale.usesRussian)
                        } else if id == "dialects" {
                            DialectsMapView(ru: locale.usesRussian, store: store)
                        } else if id == "transcription" {
                            TranscriptionSyllablesView(ru: locale.usesRussian)
                        } else if id == "roots" {
                            WordRootsView(ru: locale.usesRussian, api: api, store: store, session: lexiconExtensions)
                        } else if id == "context" {
                            ContextDisambiguationView(ru: locale.usesRussian, api: api, store: store, session: lexiconExtensions)
                        } else if id == "accentMark" {
                            AccentMarkView(ru: locale.usesRussian, api: api, session: lexiconExtensions)
                        } else if id == "aiTranslate" {
                            AITranslateAssistView(ru: locale.usesRussian, api: api, store: store)
                        } else if id == "syntax" {
                            SyntaxAnalysisView(ru: locale.usesRussian, api: api)
                        } else if id == "writing" {
                            WritingCorrectionView(ru: locale.usesRussian, api: api)
                        } else if id == "tutor" {
                            GrammarTutorView(ru: locale.usesRussian, api: api, session: assist, store: store)
                        } else if id == "dialogue" {
                            DialoguePartnerView(ru: locale.usesRussian, api: api, session: assist, store: store)
                        } else if id == "slavic" {
                            SlavicComparisonView(ru: locale.usesRussian, api: api, session: assist, store: store)
                        } else if id == "library" {
                            ResourceLibraryView(ru: locale.usesRussian, api: api, store: store, session: resources)
                        } else if id == "videos" {
                            ResourceVideosView(ru: locale.usesRussian, api: api, store: store, session: resources)
                        } else if id == "filmWords" {
                            ResourceFilmWordsView(ru: locale.usesRussian, api: api, store: store, session: resources)
                        } else if id == "podcasts" {
                            ResourcePodcastsView(ru: locale.usesRussian, api: api, store: store, session: resources)
                        } else if id == "statistics" {
                            StudyStatisticsView(ru: locale.usesRussian, store: store)
                        } else if id == "checkIn" {
                            CheckInView(ru: locale.usesRussian, store: store)
                        } else if id == "rewards" {
                            RewardsView(ru: locale.usesRussian, store: store)
                        } else if id == "widgets" {
                            WidgetsPreviewView(ru: locale.usesRussian, store: store)
                        } else if id == "sync" {
                            LocalSyncDemoView(ru: locale.usesRussian, store: store)
                        } else if id == "ranking" {
                            LocalRankingDemoView(ru: locale.usesRussian, store: store)
                        } else if id == "teams" {
                            LocalTeamsDemoView(ru: locale.usesRussian, store: store)
                        }
                    }
                }
        }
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
        let queryKey = RussianTextProcessor.normalizedSearchKey(for: search)
        return LearningFeature.all.filter { feature in
            (!availableOnly || feature.available) && (queryKey.isEmpty ||
                [feature.id, feature.title(true), feature.title(false), feature.detail(true), feature.detail(false)]
                    .contains { RussianTextProcessor.normalizedSearchKey(for: $0).contains(queryKey) })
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
                } else if item.id != "alphabet" && item.id != "stress" && item.id != "listenSample" && item.id != "readingSample" && item.id != "spelling" && (LearningFeature.exercises.contains(item.id) || item.id.hasSuffix("Sample")) {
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
    enum FilterKind: String, CaseIterable, Identifiable {
        case all, word, sentence, dueToday
        var id: String { rawValue }
        func label(ru: Bool) -> String {
            switch self {
            case .all: return ru ? "Все" : "全部"
            case .word: return ru ? "Слова" : "单词"
            case .sentence: return ru ? "Фразы" : "句子"
            case .dueToday: return ru ? "На сегодня" : "今日到期"
            }
        }
    }

    let store: StudyRepository
    let api: APIClient
    let ru: Bool
    let openReview: () -> Void

    @State private var query = ""
    enum SortOrder: String, CaseIterable, Identifiable {
        case defaultOrder, dueFirst, newestFirst
        var id: String { rawValue }
        func label(ru: Bool) -> String {
            switch self {
            case .defaultOrder: return ru ? "По умолчанию" : "默认"
            case .dueFirst: return ru ? "Сначала на сегодня" : "今日到期优先"
            case .newestFirst: return ru ? "Сначала новые" : "最近加入"
            }
        }
    }

    @State private var filter: FilterKind = .all
    @State private var sortOrder: SortOrder = .defaultOrder
    @State private var selectedArticleID = "ALL"
    @State private var items: [StudyItem] = []

    private var sourceArticles: [(id: String, title: String)] {
        var seen = Set<String>()
        var result: [(id: String, title: String)] = []
        for item in items {
            if let aid = item.sourceArticleID, !aid.isEmpty, seen.insert(aid).inserted {
                result.append((id: aid, title: item.sourceArticleTitle ?? aid))
            }
        }
        return result
    }
    private struct LookupSelection: Identifiable {
        let id = UUID()
        let token: RussianTextToken
        let context: String
    }

    @State private var lookupSelection: LookupSelection?
    @StateObject private var speech = SpeechPlayer()

    private var visibleItems: [StudyItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let filtered = items.filter { item in
            let kindOK: Bool = {
                switch filter {
                case .all: return true
                case .word: return item.kind == .word
                case .sentence: return item.kind == .sentence
                case .dueToday: return item.isDue()
                }
            }()
            guard kindOK else { return false }
            if selectedArticleID != "ALL", item.sourceArticleID != selectedArticleID {
                return false
            }
            let queryKey = RussianTextProcessor.normalizedSearchKey(for: q)
            guard !queryKey.isEmpty else { return true }
            return [item.russianText, item.stressedText ?? "", item.chineseMeaning, item.lemma ?? ""]
                .contains { RussianTextProcessor.normalizedSearchKey(for: $0).contains(queryKey) }
        }
        switch sortOrder {
        case .defaultOrder:
            return filtered
        case .dueFirst:
            return filtered.sorted { lhs, rhs in
                let lDue = lhs.isDue()
                let rDue = rhs.isDue()
                if lDue != rDue { return lDue && !rDue }
                return lhs.createdAt > rhs.createdAt
            }
        case .newestFirst:
            return filtered.sorted { $0.createdAt > $1.createdAt }
        }
    }

    var body: some View {
        List {
            Section {
                Picker(ru ? "Тип" : "筛选类型", selection: $filter) {
                    ForEach(FilterKind.allCases) { f in
                        Text(f.label(ru: ru)).tag(f)
                    }
                }
                .pickerStyle(.segmented)

                if !sourceArticles.isEmpty {
                    Picker(ru ? "Статья" : "来源文章", selection: $selectedArticleID) {
                        Text(ru ? "Все источники" : "全部来源").tag("ALL")
                        ForEach(sourceArticles, id: \.id) { art in
                            Text(art.title).tag(art.id)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }

            if visibleItems.isEmpty {
                Section {
                    if query.isEmpty && filter == .dueToday {
                        ContentUnavailableView(
                            ru ? "На сегодня всё повторено" : "今日暂无到期收藏",
                            systemImage: "checkmark.seal",
                            description: Text(ru ? "Переключитесь на «Все» или добавьте новые слова из чтения и словаря." : "当前没有今天到期需要复习的条目，可切换「全部」查看或去词典/阅读收藏新词。")
                        )
                    } else if query.isEmpty {
                        ContentUnavailableView("review.empty.title", systemImage: "bookmark", description: Text("review.empty.description"))
                    } else {
                        ContentUnavailableView.search(text: query)
                    }
                }
            } else {
                Section(ru ? "Записи (\(visibleItems.count))" : "收藏条目（\(visibleItems.count)）") {
                    ForEach(visibleItems) { item in
                        Button {
                            if item.kind == .word {
                                let tok = RussianTextProcessor.tokenize(item.russianText).first { $0.kind == .russianWord }
                                if let tok {
                                    lookupSelection = LookupSelection(
                                        token: tok,
                                        context: item.contextSentence ?? item.russianText
                                    )
                                } else {
                                    openReview()
                                }
                            } else {
                                openReview()
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    Text(item.stressedText ?? item.russianText).font(.headline).foregroundStyle(.primary)
                                    Spacer()
                                    if item.kind == .sentence {
                                        Button {
                                            _ = speech.play(item.russianText)
                                        } label: {
                                            Image(systemName: "speaker.wave.2.fill")
                                                .foregroundStyle(Color("PangyiAccent"))
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel(ru ? "Прослушать фразу" : "朗读收藏句子")
                                    }
                                    Text(item.kind == .word ? (ru ? "слово" : "单词") : (ru ? "фраза" : "句子"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                                Text(item.chineseMeaning).foregroundStyle(.secondary)
                                if let title = item.sourceArticleTitle, !title.isEmpty {
                                    Label(ru ? "Из статьи: \(title)" : "来源文章：\(title)", systemImage: "doc.text")
                                        .font(.caption2)
                                        .foregroundStyle(.teal)
                                }
                                if let context = item.contextSentence, !context.isEmpty {
                                    Text(context).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                        .buttonStyle(.plain)
                    }
                    .onDelete { offsets in
                        let ids = Set(offsets.map { visibleItems[$0].id })
                        store.removeItems(ids: ids)
                        items = store.allItems()
                    }
                }
            }
        }
        .navigationTitle("study.saved.list")
        .accessibilityIdentifier("screen.favorites")
        .searchable(text: $query, prompt: Text("study.search"))
        .onAppear { items = store.allItems() }
        .sheet(item: $lookupSelection, onDismiss: { speech.stop() }) { selection in
            WordLookupSheet(
                token: selection.token,
                contextSentence: selection.context,
                api: api,
                studyRepository: store,
                onSpeak: { speech.play($0) }
            )
        }
        .onDisappear { speech.stop() }
    }
}
