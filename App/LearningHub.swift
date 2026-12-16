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
                            SavedWords(store: store)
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
                            SpeakingScenarioView(ru: locale.usesRussian, api: api, session: speaking)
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
                            MistakesReviewView(ru: locale.usesRussian, api: api, session: exams)
                        } else if id == "scanQuestion" {
                            ScanQuestionView(ru: locale.usesRussian, api: api, session: exams, store: store)
                        } else if id == "camera" {
                            CameraTranslateView(ru: locale.usesRussian, api: api, store: store)
                        } else if id == "alternatives" {
                            TranslationAlternativesView(ru: locale.usesRussian, api: api)
                        } else if id == "document" {
                            DocumentTranslateView(ru: locale.usesRussian, api: api, store: store)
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
                            DialectsMapView(ru: locale.usesRussian)
                        } else if id == "transcription" {
                            TranscriptionSyllablesView(ru: locale.usesRussian)
                        } else if id == "roots" {
                            WordRootsView(ru: locale.usesRussian, api: api, store: store, session: lexiconExtensions)
                        } else if id == "context" {
                            ContextDisambiguationView(ru: locale.usesRussian, api: api, store: store, session: lexiconExtensions)
                        } else if id == "accentMark" {
                            AccentMarkView(ru: locale.usesRussian, api: api, session: lexiconExtensions)
                        } else if id == "aiTranslate" {
                            AITranslateAssistView(ru: locale.usesRussian, api: api)
                        } else if id == "syntax" {
                            SyntaxAnalysisView(ru: locale.usesRussian, api: api)
                        } else if id == "writing" {
                            WritingCorrectionView(ru: locale.usesRussian, api: api)
                        } else if id == "tutor" {
                            GrammarTutorView(ru: locale.usesRussian, api: api, session: assist)
                        } else if id == "dialogue" {
                            DialoguePartnerView(ru: locale.usesRussian, api: api, session: assist)
                        } else if id == "slavic" {
                            SlavicComparisonView(ru: locale.usesRussian, api: api, session: assist)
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
