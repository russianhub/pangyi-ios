import SwiftUI
import UIKit
import PangyiCore

struct StudyHome: View {
    let store: StudyRepository
    let api: APIClient
    let openTab: (String) -> Void
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase

    @State private var saved = 0
    @State private var due = 0
    @State private var lastFeatureID: String? = StudyRecordsEngine.loadLastOpenedFeature()
    @State private var showingSearch = false

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var large: Bool { size.isAccessibilitySize }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: large ? 1 : (ru || size > .xLarge ? 2 : 4))
    }

    private static let pinnedFeatureIDs: Set<String> = [
        "translate", "listenSample", "readingSample",
        "alphabet", "spelling", "grammar", "stress",
        "wordbooks", "favorites", "review",
        "scenario", "mock", "plan", "checkIn"
    ]

    private var extraSections: [(group: LearningGroup, features: [LearningFeature])] {
        let order: [LearningGroup] = [.dictionary, .study, .audio, .reading, .exams, .translate, .tools, .social]
        return order.compactMap { group in
            let items = LearningFeature.all.filter {
                $0.group == group && !Self.pinnedFeatureIDs.contains($0.id)
            }
            return items.isEmpty ? nil : (group, items)
        }
    }

    private var heroGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.16, green: 0.38, blue: 0.89),
                     Color(red: 0, green: 0.60, blue: 0.64)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                header
                challenge
                continueCard
                practice
                notebook
                advancedPractice
                ForEach(extraSections, id: \.group.id) { section in
                    categoryCard(section.group, features: section.features)
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 36)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .clipped()
        .safeAreaInset(edge: .top, spacing: 0) {
            Color.clear
                .frame(height: 0)
                .background(heroGradient.ignoresSafeArea(edges: .top))
        }
        .background {
            let base = Color(uiColor: .systemGroupedBackground)
            ZStack(alignment: .top) {
                base
                heroGradient
                    .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.58),
                                                   .init(color: base, location: 1)],
                                            startPoint: .top, endPoint: .bottom))
                    .frame(height: large ? 840 : (ru || size > .xLarge ? 560 : 430))
            }.ignoresSafeArea()
        }
        .navigationTitle(ru ? "Главная" : "旁译")
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showingSearch) {
            HomeSearchSheet(api: api, store: store, ru: ru)
        }
        .onAppear(perform: refresh)
        .onChange(of: phase) { if phase == .active { refresh() } }
    }

    private func refresh() {
        saved = store.allItems().count
        due = store.dueItems().count
        lastFeatureID = StudyRecordsEngine.loadLastOpenedFeature()
    }

    private var header: some View {
        VStack(spacing: 18) {
            Button {
                showingSearch = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").fontWeight(.semibold)
                    Text(ru ? "Поиск по словарю (RU / ZH)" : "查单词，输入俄语或中文")
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.right").font(.subheadline)
                }
                .foregroundStyle(colorScheme == .dark ? Color.primary : Color(red: 0.22, green: 0.32, blue: 0.47))
                .padding(.horizontal, 16).padding(.vertical, 13)
                .background(
                    colorScheme == .dark
                        ? Color(uiColor: .secondarySystemGroupedBackground).opacity(0.95)
                        : Color.white.opacity(0.96),
                    in: RoundedRectangle(cornerRadius: 17)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 17)
                        .stroke(Color.white.opacity(colorScheme == .dark ? 0.14 : 0), lineWidth: 1)
                )
            }
            .accessibilityIdentifier("home.lookup")

            LazyVGrid(columns: columns, spacing: 16) {
                shortcut(.feature("translate"), "character.bubble.fill", ru ? "Перевод" : "翻译", "home.translate")
                shortcut(.feature("listenSample"), "headphones", ru ? "Аудио" : "听读", "home.listen")
                shortcut(.feature("readingSample"), "book.fill", ru ? "Чтение" : "阅读", "home.read")
                shortcut(.hub, "square.grid.2x2.fill", ru ? "Все разделы" : "全部功能", "learning.open")
            }
            .foregroundStyle(.white)
        }.padding(.bottom, 4)
    }

    private func shortcut(_ route: LearningRoute, _ icon: String, _ title: String, _ id: String,
                          color: Color? = nil) -> some View {
        NavigationLink(value: route) {
            VStack(spacing: 7) {
                Group {
                    if id == "quick.alphabet" {
                        Text("Ая").font(.system(.title2, design: .rounded, weight: .bold))
                    } else {
                        Image(systemName: icon)
                    }
                }
                .font(.system(size: color == nil ? 28 : 22, weight: .semibold))
                .foregroundStyle(color ?? .white)
                .frame(width: 46, height: color == nil ? 34 : 46)
                .background((color ?? .clear).opacity(colorScheme == .dark ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 15))
                Text(title)
                    .font(color == nil ? .subheadline.weight(.semibold) : .caption.weight(.semibold))
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: color == nil ? 0 : 16)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }.accessibilityIdentifier(id)
    }

    private func categoryCard(_ group: LearningGroup, features: [LearningFeature]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(group.title(ru)).font(.headline)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(features) { feature in
                    if feature.id == "dictionary" {
                        Button {
                            showingSearch = true
                        } label: {
                            featureTile(feature, color: group.homeTint)
                        }
                        .accessibilityIdentifier("home.grid.\(feature.id)")
                    } else {
                        NavigationLink(value: LearningRoute.feature(feature.id)) {
                            featureTile(feature, color: group.homeTint)
                        }
                        .accessibilityIdentifier("home.grid.\(feature.id)")
                    }
                }
            }
        }
        .homePanel(dark: colorScheme == .dark)
    }

    private func featureTile(_ feature: LearningFeature, color: Color) -> some View {
        VStack(spacing: 7) {
            Image(systemName: feature.icon)
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 46, height: 46)
                .background(color.opacity(colorScheme == .dark ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 15))
            Text(feature.title(ru))
                .font(.caption.weight(.semibold))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private var challenge: some View {
        NavigationLink(value: LearningRoute.feature("stress")) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 9) {
                    Text(ru ? "Контекст · Ударение и формы" : "语境训练  ·  重音与词形")
                        .font(.caption.bold())
                        .foregroundStyle(colorScheme == .dark ? Color(red: 1.0, green: 0.78, blue: 0.52) : Color(red: 0.65, green: 0.23, blue: 0.08))
                    Text(ru ? "Где ударение?" : "重音落在哪？")
                        .font(.title2.bold())
                    Text("замок").font(.system(.title3, design: .rounded, weight: .medium))
                    Label(ru ? "Начать" : "开始挑战", systemImage: "play.fill")
                        .font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 17).frame(minHeight: 42)
                        .background(Color(red: 0.83, green: 0.23, blue: 0.09), in: Capsule())
                }.padding(.leading, 18).padding(.vertical, 17).layoutPriority(1)
                Spacer(minLength: 0)
                if !large {
                    Image("StudyFox").resizable().scaledToFit()
                        .frame(maxWidth: 180).accessibilityHidden(true)
                }
            }
            .foregroundStyle(colorScheme == .dark ? Color.white : Color(red: 0.28, green: 0.15, blue: 0.12))
            .background(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(red: 0.34, green: 0.20, blue: 0.13), Color(red: 0.24, green: 0.15, blue: 0.11)]
                        : [Color(red: 1, green: 0.96, blue: 0.85), Color(red: 1, green: 0.81, blue: 0.54)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 23)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 23)
                    .stroke(Color.orange.opacity(colorScheme == .dark ? 0.28 : 0), lineWidth: 1)
            )
        }.accessibilityIdentifier("quick.stress")
    }

    @ViewBuilder
    private var continueCard: some View {
        if let id = lastFeatureID,
           let feature = LearningFeature.all.first(where: { $0.id == id }) {
            NavigationLink(value: LearningRoute.feature(feature.id)) {
                HStack(spacing: 12) {
                    Image(systemName: feature.icon)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(width: 40, height: 40)
                        .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ru ? "Продолжить обучение" : "继续上次学习")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(feature.title(ru))
                            .font(.headline)
                            .foregroundStyle(.primary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .homePanel(dark: colorScheme == .dark)
            }
            .accessibilityIdentifier("home.continue")
        } else if due > 0 {
            Button { openTab("review") } label: {
                HStack(spacing: 12) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.blue)
                        .frame(width: 40, height: 40)
                        .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(ru ? "План на сегодня" : "今日待复习")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text(ru ? "К повторению: \(due)" : "有 \(due) 条收藏等待复习")
                            .font(.headline)
                            .foregroundStyle(.primary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                }
                .homePanel(dark: colorScheme == .dark)
            }
            .accessibilityIdentifier("home.continue.due")
        }
    }

    private var practice: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ru ? "Мини-уроки" : "入门练习").font(.headline)
            LazyVGrid(columns: columns, spacing: 15) {
                shortcut(.feature("alphabet"), "textformat", ru ? "Алфавит" : "认字母", "quick.alphabet", color: .orange)
                shortcut(.feature("spelling"), "pencil.and.outline", ru ? "Правописание" : "练拼写", "quick.spelling", color: .blue)
                shortcut(.feature("grammar"), "text.book.closed.fill", ru ? "Грамматика" : "学语法", "quick.grammar", color: .teal)
                shortcut(.feature("stress"), "waveform", ru ? "Ударение" : "辨重音", "home.stress", color: .purple)
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private var advancedPractice: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(ru ? "Практика и план" : "进阶与计划").font(.headline)
            LazyVGrid(columns: columns, spacing: 15) {
                shortcut(.feature("scenario"), "bubble.left.and.bubble.right.fill", ru ? "Диалоги" : "情景口语", "home.scenario", color: .mint)
                shortcut(.feature("mock"), "checklist", ru ? "Экзамен" : "模拟考试", "home.mock", color: .red)
                shortcut(.feature("plan"), "calendar.badge.clock", ru ? "План дня" : "每日计划", "home.plan", color: .indigo)
                shortcut(.feature("checkIn"), "flame.fill", ru ? "Отметка" : "学习打卡", "home.checkIn", color: .orange)
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private var notebook: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Мои карточки" : "我的学习").font(.headline)
            NavigationLink(value: LearningRoute.feature("wordbooks")) {
                HStack(spacing: 12) {
                    Image(systemName: "books.vertical.fill").font(.title2).foregroundStyle(.indigo)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ru ? "Мои наборы слов" : "我的词书").font(.headline)
                        Text(ru ? "A1–A2 · 100 слов · Карточки и тесты" : "A1–A2 · 100 词 · 翻卡记忆与自测")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                }.padding(12).background(Color.indigo.opacity(colorScheme == .dark ? 0.20 : 0.09), in: RoundedRectangle(cornerRadius: 14))
            }.accessibilityIdentifier("home.wordbooks")
            let layout = large || ru ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
            layout {
                NavigationLink(value: LearningRoute.feature("favorites")) {
                    counter("bookmark.fill", ru ? "Избранное" : "我的收藏", saved, .orange)
                }
                .accessibilityIdentifier("home.favorites")
                Button { openTab("review") } label: {
                    counter("calendar", ru ? "К повторению" : "待复习", due, .blue)
                }
                .accessibilityIdentifier("home.due")
            }
        }.homePanel(dark: colorScheme == .dark)
    }

    private func counter(_ icon: String, _ title: String, _ count: Int, _ tint: Color) -> some View {
        HStack(spacing: 7) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(title).font(.subheadline)
            Spacer(minLength: 0)
            Text(String(count)).font(.headline.monospacedDigit())
        }
        .padding(12)
        .frame(minHeight: 48)
        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14))
    }
}

/// Dedicated Learning tab ("学习") consolidating structured study modules without duplicating screens.
struct LearningDashboardView: View {
    let store: StudyRepository
    let api: APIClient
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var size
    @State private var lastFeatureID: String? = StudyRecordsEngine.loadLastOpenedFeature()

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var large: Bool { size.isAccessibilitySize }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: large ? 1 : (ru || size > .xLarge ? 2 : 4))
    }

    private let sections: [LearningGroup] = [.study, .dictionary, .audio, .reading, .exams, .tools, .social]

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                NavigationLink(value: LearningRoute.feature("wordbooks")) {
                    HStack(spacing: 14) {
                        Image(systemName: "books.vertical.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(Color.indigo, in: RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(ru ? "Мои наборы слов" : "我的词书")
                                .font(.headline)
                            Text(ru ? "A1–A2 · 100 слов · Оффлайн" : "A1–A2 · 100 词 · 离线翻卡与自测")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .homePanel(dark: colorScheme == .dark)
                }
                .accessibilityIdentifier("learn.wordbooks")

                if let id = lastFeatureID,
                   let feature = LearningFeature.all.first(where: { $0.id == id }) {
                    NavigationLink(value: LearningRoute.feature(feature.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: feature.icon)
                                .foregroundStyle(Color("PangyiAccent"))
                                .frame(width: 36, height: 36)
                                .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ru ? "Продолжить" : "继续上次学习")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text(feature.title(ru))
                                    .font(.subheadline.weight(.semibold))
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(.secondary)
                        }
                        .homePanel(dark: colorScheme == .dark)
                    }
                }

                ForEach(sections) { group in
                    let items = LearningFeature.all.filter { $0.group == group }
                    if !items.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(group.title(ru)).font(.headline)
                            LazyVGrid(columns: columns, spacing: 14) {
                                ForEach(items) { feature in
                                    NavigationLink(value: LearningRoute.feature(feature.id)) {
                                        VStack(spacing: 7) {
                                            Image(systemName: feature.icon)
                                                .font(.system(size: 21, weight: .semibold))
                                                .foregroundStyle(group.homeTint)
                                                .frame(width: 46, height: 46)
                                                .background(group.homeTint.opacity(colorScheme == .dark ? 0.22 : 0.13), in: RoundedRectangle(cornerRadius: 15))
                                            Text(feature.title(ru))
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(2)
                                                .multilineTextAlignment(.center)
                                                .foregroundStyle(.primary)
                                        }
                                        .frame(maxWidth: .infinity)
                                    }
                                    .accessibilityIdentifier("learn.grid.\(feature.id)")
                                }
                            }
                        }
                        .homePanel(dark: colorScheme == .dark)
                    }
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(ru ? "Учёба" : "学习")
        .onAppear { lastFeatureID = StudyRecordsEngine.loadLastOpenedFeature() }
    }
}

private extension LearningGroup {
    var homeTint: Color {
        switch self {
        case .dictionary: return .blue
        case .study: return .purple
        case .audio: return .mint
        case .reading: return .teal
        case .exams: return .red
        case .translate: return .indigo
        case .tools: return .orange
        case .social: return .pink
        }
    }
}

/// Independent home search overlay (does NOT force-switch to the Dictionary tab).
/// Supports continuous in-place search even while viewing a ProDictionaryDetailView!
struct HomeSearchSheet: View {
    let api: APIClient
    let store: StudyRepository
    let ru: Bool

    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var results: [Lexeme] = []
    @State private var selectedEntry: Lexeme?
    @State private var isEditingQuery = true
    @State private var offlineIndex: OfflineLexiconIndex = OfflineLexiconIndex.loadFromMainBundle()
    @State private var lookupSession: DictionaryLookupSession?
    @State private var onlineTask: Task<Void, Never>?
    @State private var isSupplementing = false
    @State private var history: [LookupHistoryEntry] = []
    @State private var favoritedIDs: Set<String> = []
    @StateObject private var speech = SpeechPlayer()

    var body: some View {
        VStack(spacing: 0) {
            // Persistent editable search bar (remains directly editable even inside word detail!)
            HStack(spacing: 10) {
                if selectedEntry != nil {
                    Button {
                        selectedEntry = nil
                        isEditingQuery = true
                    } label: {
                        Image(systemName: "chevron.left")
                            .font(.body.weight(.semibold))
                            .frame(width: 28, height: 32)
                    }
                    .accessibilityIdentifier("homeSearch.backToList")
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.secondary)
                    TextField(
                        ru ? "Русский или китайский..." : "输入俄语、变格或中文",
                        text: $query
                    )
                    .focused($searchFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.search)
                    .accessibilityIdentifier("homeSearch.input")
                    .onChange(of: searchFocused) { _, focused in
                        if focused { isEditingQuery = true }
                    }
                    if !query.isEmpty {
                        Button {
                            query = ""
                            results = []
                            selectedEntry = nil
                            isEditingQuery = true
                            onlineTask?.cancel()
                            searchFocused = true
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityIdentifier("homeSearch.clear")
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

                Button(ru ? "Готово" : "取消") {
                    onlineTask?.cancel()
                    speech.stop()
                    dismiss()
                }
                .font(.body.weight(.medium))
                .accessibilityIdentifier("homeSearch.dismiss")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(uiColor: .systemGroupedBackground))

            if let entry = selectedEntry, !isEditingQuery {
                ProDictionaryDetailView(
                    entry: entry,
                    profile: ProDictionaryCatalog.profile(for: entry),
                    store: store,
                    ru: ru,
                    speech: speech,
                    isFavorited: favoritedIDs.contains(StudyItem.fromLexeme(entry).id),
                    onToggleFavorite: { toggleFavorite(entry) },
                    onLookupWord: { word in
                        query = word
                        performSearch(word)
                        if let hit = offlineIndex.search(word).first {
                            selectedEntry = hit
                            isEditingQuery = false
                            searchFocused = false
                        } else {
                            selectedEntry = nil
                            isEditingQuery = true
                        }
                    }
                )
            } else {
                searchResultsList
            }
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .onChange(of: query) { _, newValue in
            performSearch(newValue)
            if selectedEntry != nil && searchFocused {
                isEditingQuery = true
            }
        }
        .onAppear {
            if lookupSession == nil {
                lookupSession = DictionaryLookupSession(api: api)
            }
            history = LookupHistoryStore.load()
            favoritedIDs = Set(store.allItems().map(\.id))
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                searchFocused = true
            }
        }
        .onDisappear {
            onlineTask?.cancel()
            speech.stop()
        }
    }

    private var searchResultsList: some View {
        List {
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !history.isEmpty {
                    Section(ru ? "История поиска" : "搜索历史") {
                        ForEach(history) { item in
                            Button {
                                query = item.lemma
                                performSearch(item.lemma)
                            } label: {
                                HStack {
                                    Text(item.lemma).font(.body.weight(.medium)).foregroundStyle(.primary)
                                    Spacer()
                                    Text(item.chineseMeaning).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ru ? "Быстрый оффлайн-поиск" : "中俄双向实时查词")
                                .font(.headline)
                            Text(ru ? "Попробуйте: привет, замок, идти, 你好, 大学" : "支持俄语原形、重音/无重音、е/ё 兼容、同形异音词区分与中文反查。试试：привет、замок、идти、你好、大学")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
            } else if results.isEmpty && !isSupplementing {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(ru ? "Совпадений не найдено" : "本地词库暂未找到匹配词条")
                            .font(.subheadline.weight(.medium))
                        Text(ru ? "Проверьте написание или попробуйте начальную форму." : "请检查拼写，或尝试输入不带重音的原形。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            } else {
                Section {
                    ForEach(results) { entry in
                        Button {
                            selectedEntry = entry
                            isEditingQuery = false
                            searchFocused = false
                            history = LookupHistoryStore.record(lemma: entry.lemma, chineseMeaning: entry.gloss)
                        } label: {
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(entry.stress ?? entry.lemma)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        if ProDictionaryCatalog.profile(for: entry) != nil {
                                            Text(ru ? "Подробно" : "详释")
                                                .font(.caption2.weight(.semibold))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                                .foregroundStyle(Color("PangyiAccent"))
                                        }
                                    }
                                    Text(entry.gloss)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 2)
                        }
                        .accessibilityIdentifier("homeSearch.result.\(entry.lemma)")
                    }
                } header: {
                    HStack {
                        Text(ru ? "Результаты" : "查询结果")
                        if isSupplementing {
                            ProgressView().controlSize(.small)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
    }

    private func toggleFavorite(_ entry: Lexeme) {
        let candidate = StudyItem.fromLexeme(entry)
        if store.toggleFavorite(candidate) {
            favoritedIDs.insert(candidate.id)
        } else {
            favoritedIDs.remove(candidate.id)
        }
    }

    private func performSearch(_ raw: String) {
        onlineTask?.cancel()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isSupplementing = false
            return
        }
        let localHits = offlineIndex.search(trimmed)
        results = localHits

        guard api.isConfigured else { return }
        let session = lookupSession ?? DictionaryLookupSession(api: api)
        lookupSession = session
        isSupplementing = true
        onlineTask = Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            do {
                let remoteHits = try await session.lookup(trimmed)
                guard !Task.isCancelled else { return }
                results = OfflineLexiconIndex.mergeAndDeduplicate(local: localHits, remote: remoteHits, query: trimmed)
            } catch {
                // Keep local hits cleanly on network failure/cancellation
            }
            if !Task.isCancelled {
                isSupplementing = false
            }
        }
    }
}

/// Professional Dictionary Detail View V2.0 (hides empty modules, supports quick-jump anchors).
struct ProDictionaryDetailView: View {
    let entry: Lexeme
    let profile: ProLexemeProfile?
    let store: StudyRepository
    let ru: Bool
    @ObservedObject var speech: SpeechPlayer
    let isFavorited: Bool
    let onToggleFavorite: () -> Void
    let onLookupWord: (String) -> Void

    @State private var localFav = false
    @State private var copiedTip = false

    private var anchors: [(id: String, title: String)] {
        var items: [(String, String)] = []
        items.append(("senses", ru ? "Значения" : "释义"))
        if let p = profile, !p.allExamples.isEmpty { items.append(("examples", ru ? "Примеры" : "例句")) }
        else if let exs = entry.examples, !exs.isEmpty { items.append(("examples", ru ? "Примеры" : "例句")) }
        if profile?.hasGrammarTable == true || (entry.forms?.isEmpty == false) {
            items.append(("grammar", ru ? "Формы" : "变格变位"))
        }
        if let p = profile, !p.collocations.isEmpty { items.append(("collocations", ru ? "Сочетания" : "搭配")) }
        if let p = profile, !p.comparisons.isEmpty { items.append(("comparisons", ru ? "Сравнение" : "辨析")) }
        if let p = profile, !p.relations.isEmpty { items.append(("relations", ru ? "Связи" : "关联")) }
        if profile != nil { items.append(("explain", ru ? "Разбор" : "讲解")) }
        return items
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Header Card
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(profile?.stressed ?? entry.stress ?? entry.lemma)
                                .font(.largeTitle.bold())
                            Spacer()
                            Button {
                                UIPasteboard.general.string = entry.lemma
                                copiedTip = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copiedTip = false }
                            } label: {
                                Image(systemName: copiedTip ? "checkmark" : "doc.on.doc")
                                    .frame(width: 34, height: 34)
                            }
                            .accessibilityLabel(ru ? "Копировать" : "复制单词")
                            Button {
                                onToggleFavorite()
                                localFav.toggle()
                            } label: {
                                Image(systemName: localFav ? "bookmark.fill" : "bookmark")
                                    .frame(width: 34, height: 34)
                            }
                            .accessibilityLabel("study.favorite")
                            Button {
                                _ = speech.play(entry.lemma)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .frame(width: 34, height: 34)
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .accessibilityLabel("speech.play")
                        }

                        Text(profile?.shortGlossZh ?? entry.gloss)
                            .font(.title3.weight(.medium))

                        HStack(spacing: 8) {
                            if let pos = profile?.posZh, !pos.isEmpty {
                                Text(pos)
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color.blue.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.blue)
                            }
                            if let tag = profile?.grammar?.summaryTag {
                                Text(tag)
                                    .font(.caption)
                                    .padding(.horizontal, 8).padding(.vertical, 4)
                                    .background(Color.purple.opacity(0.12), in: Capsule())
                                    .foregroundStyle(.purple)
                            }
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))

                    // Quick-jump Anchor Strip (only displays populated sections)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(anchors, id: \.id) { anchor in
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) {
                                        proxy.scrollTo(anchor.id, anchor: .top)
                                    }
                                } label: {
                                    Text(anchor.title)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 1. Senses
                    sectionCard(id: "senses", title: ru ? "Значения" : "完整释义") {
                        if let p = profile {
                            ForEach(Array(p.senses.enumerated()), id: \.element.id) { idx, sense in
                                VStack(alignment: .leading, spacing: 5) {
                                    HStack(spacing: 6) {
                                        Text("\(idx + 1). \(sense.partOfSpeechZh)")
                                            .font(.caption.bold())
                                            .foregroundStyle(Color("PangyiAccent"))
                                        if let reg = sense.register {
                                            Text(reg)
                                                .font(.caption2)
                                                .padding(.horizontal, 6).padding(.vertical, 2)
                                                .background(Color.orange.opacity(0.14), in: Capsule())
                                                .foregroundStyle(.orange)
                                        }
                                    }
                                    Text(sense.glossZh).font(.body.weight(.medium))
                                    if let scene = sense.scene {
                                        Text("\(ru ? "Контекст" : "场景")：\(scene)").font(.caption).foregroundStyle(.secondary)
                                    }
                                    if let gn = sense.grammarNote {
                                        Text("\(ru ? "Примечание" : "语法说明")：\(gn)").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                if idx < p.senses.count - 1 { Divider() }
                            }
                        } else {
                            Text(entry.gloss).font(.body)
                        }
                    }

                    // 2. Examples
                    if let p = profile, !p.allExamples.isEmpty {
                        sectionCard(id: "examples", title: ru ? "Примеры" : "实用双语例句") {
                            ForEach(Array(p.allExamples.enumerated()), id: \.element.id) { idx, ex in
                                HStack(alignment: .top, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(ex.russian).font(.body).textSelection(.enabled)
                                        Text(ex.chinese).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 4)
                                    Button {
                                        _ = speech.play(ex.russian)
                                    } label: {
                                        Image(systemName: "speaker.wave.1").foregroundStyle(Color("PangyiAccent"))
                                    }
                                    .buttonStyle(.borderless)
                                }
                                if idx < p.allExamples.count - 1 { Divider() }
                            }
                        }
                    } else if let exs = entry.examples, !exs.isEmpty {
                        sectionCard(id: "examples", title: ru ? "Примеры" : "双语例句") {
                            ForEach(exs.indices, id: \.self) { idx in
                                HStack(alignment: .top, spacing: 8) {
                                    Text(exs[idx]).font(.body).textSelection(.enabled)
                                    Spacer()
                                    Button {
                                        _ = speech.play(exs[idx].components(separatedBy: "\n").first ?? exs[idx])
                                    } label: {
                                        Image(systemName: "speaker.wave.1").foregroundStyle(Color("PangyiAccent"))
                                    }
                                    .buttonStyle(.borderless)
                                }
                                if idx < exs.count - 1 { Divider() }
                            }
                        }
                    }

                    // 3. Dynamic Grammar Table
                    if let g = profile?.grammar {
                        sectionCard(id: "grammar", title: ru ? "Грамматика и формы" : "语法变化") {
                            if let rows = g.nounCases, !rows.isEmpty {
                                HStack {
                                    Text(ru ? "Падеж" : "格").font(.caption.bold()).frame(width: 90, alignment: .leading)
                                    Text(ru ? "Ед. ч." : "单数").font(.caption.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(ru ? "Мн. ч." : "复数").font(.caption.bold()).frame(maxWidth: .infinity, alignment: .leading)
                                }.foregroundStyle(.secondary)
                                ForEach(rows) { row in
                                    HStack {
                                        Text(row.caseName).font(.caption).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
                                        Text(row.singular).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                                        Text(row.plural).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                    Divider()
                                }
                                if let irr = g.irregularNote {
                                    Text(irr).font(.caption).foregroundStyle(.orange)
                                }
                            }
                            if let aspect = g.aspect {
                                LabeledContent(ru ? "Вид" : "动词体", value: aspect + (g.aspectPair.map { " / 对应：\($0)" } ?? ""))
                            }
                            if let gov = g.governance {
                                LabeledContent(ru ? "Управление" : "支配关系", value: gov)
                            }
                            if let conj = g.verbConjugation, !conj.isEmpty {
                                ForEach(conj.indices, id: \.self) { i in
                                    LabeledContent(conj[i].label, value: conj[i].surface)
                                }
                            }
                            if let past = g.pastForms {
                                LabeledContent(ru ? "Прошедшее время" : "过去时", value: past)
                            }
                            if let imp = g.imperative {
                                LabeledContent(ru ? "Повелительное" : "命令式", value: imp)
                            }
                            if let adj = g.adjectiveForms, !adj.isEmpty {
                                ForEach(adj.indices, id: \.self) { i in
                                    LabeledContent(adj[i].label, value: adj[i].surface)
                                }
                            }
                            if let rule = g.usageRule {
                                Text(rule).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    } else if let forms = entry.forms, !forms.isEmpty {
                        sectionCard(id: "grammar", title: ru ? "Формы слова" : "常见词形变化") {
                            ForEach(forms.indices, id: \.self) { i in
                                LabeledContent(forms[i].label, value: forms[i].surface)
                            }
                        }
                    }

                    // 4. Collocations
                    if let cols = profile?.collocations, !cols.isEmpty {
                        sectionCard(id: "collocations", title: ru ? "Сочетания" : "常用搭配") {
                            ForEach(cols) { col in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(col.phrase).font(.subheadline.weight(.semibold))
                                    Text(col.meaningZh + (col.note.map { "（\($0)）" } ?? ""))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    // 5. Comparisons
                    if let cmps = profile?.comparisons, !cmps.isEmpty {
                        sectionCard(id: "comparisons", title: ru ? "Различия" : "近义与易混词辨析") {
                            ForEach(cmps) { cmp in
                                VStack(alignment: .leading, spacing: 4) {
                                    Button {
                                        onLookupWord(cmp.targetWord)
                                    } label: {
                                        Text("\(ru ? "Сравнить с" : "对比") \(cmp.stressed) →")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color("PangyiAccent"))
                                    }
                                    Text(cmp.difference).font(.subheadline)
                                    Text("\(cmp.exampleRu)\n\(cmp.exampleZh)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }

                    // 6. Relations (explicitly typed: derived / synonym / antonym / rootFamily / expression)
                    if let rels = profile?.relations, !rels.isEmpty {
                        sectionCard(id: "relations", title: ru ? "Связанные слова" : "关联词汇") {
                            ForEach(rels) { rel in
                                Button {
                                    onLookupWord(rel.word)
                                } label: {
                                    HStack {
                                        Text(rel.type.label(ru: ru))
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 6).padding(.vertical, 3)
                                            .background(Color.teal.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.teal)
                                        Text(rel.stressed).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                        Text(rel.meaningZh).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                        Spacer()
                                        Image(systemName: "magnifyingglass").font(.caption2).foregroundStyle(.tertiary)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 7. Structured Local Explanation & Memory Tip
                    if let p = profile {
                        sectionCard(id: "explain", title: ru ? "Структурный разбор (локально)" : "本地结构化讲解") {
                            ForEach(p.structuredExplanationLines, id: \.self) { line in
                                Text("• \(line)").font(.subheadline)
                            }
                            Text(ru ? "Сформировано на основе проверенных локальных данных словаря без вызова платного ИИ." : "基于已核验本地结构化词典数据生成，不依赖付费 AI 接口。")
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                                .padding(.top, 2)
                        }
                    }

                    // 8. Legal External Dictionary Links (HTTPS only, opens externally, zero scraping)
                    sectionCard(id: "external", title: ru ? "Внешние словари" : "外部权威词典（外链）") {
                        ForEach(ExternalDictionarySource.allCases) { source in
                            if let url = source.url(for: entry.lemma) {
                                Link(destination: url) {
                                    HStack {
                                        Text(source.title(ru: ru))
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(.primary)
                                        Text(source.licenseLabel)
                                            .font(.caption2)
                                            .padding(.horizontal, 6).padding(.vertical, 2)
                                            .background(Color.secondary.opacity(0.14), in: Capsule())
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Image(systemName: "arrow.up.right.square")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                        Text(ru ? "Открывается во внешнем браузере и не влияет на оффлайн-поиск." : "点击将在浏览器打开开放词典页面，不影响离线查词。")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .padding(.bottom, 28)
            }
        }
        .onAppear { localFav = isFavorited }
        .onChange(of: entry.id) { _, _ in localFav = isFavorited }
    }

    private func sectionCard<Content: View>(id: String, title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            content()
        }
        .id(id)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18))
    }
}

private extension View {
    func homePanel(dark: Bool) -> some View {
        padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22))
            .overlay(
                RoundedRectangle(cornerRadius: 22)
                    .stroke(Color.primary.opacity(dark ? 0.12 : 0.04), lineWidth: 1)
            )
            .shadow(color: .black.opacity(dark ? 0.18 : 0.035), radius: 6, y: 3)
    }
}
