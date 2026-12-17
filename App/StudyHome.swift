import SwiftUI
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

    /// Feature IDs already featured above the categorized directory cards to avoid duplicate entries.
    private static let pinnedFeatureIDs: Set<String> = [
        "translate", "listenSample", "readingSample",
        "alphabet", "spelling", "grammar", "stress",
        "wordbooks", "favorites", "review",
        "scenario", "mock", "plan", "checkIn"
    ]

    /// Real remaining features from LearningFeature.all grouped dynamically in card order.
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
            // Prevents scrolled content from visually colliding with the system status bar / Dynamic Island.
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

    private func tint(for group: LearningGroup) -> Color {
        switch group {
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

    private func categoryCard(_ group: LearningGroup, features: [LearningFeature]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(group.title(ru)).font(.headline)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(features) { feature in
                    if feature.id == "dictionary" {
                        Button {
                            showingSearch = true
                        } label: {
                            featureTile(feature, color: tint(for: group))
                        }
                        .accessibilityIdentifier("home.grid.\(feature.id)")
                    } else {
                        NavigationLink(value: LearningRoute.feature(feature.id)) {
                            featureTile(feature, color: tint(for: group))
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

/// Independent home search overlay (does NOT force-switch to the Dictionary tab).
/// Shares OfflineLexiconIndex + DictionaryLookupSession with the Dictionary tab.
struct HomeSearchSheet: View {
    let api: APIClient
    let store: StudyRepository
    let ru: Bool

    @Environment(\.dismiss) private var dismiss
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var results: [Lexeme] = []
    @State private var offlineIndex: OfflineLexiconIndex = OfflineLexiconIndex.loadFromMainBundle()
    @State private var lookupSession: DictionaryLookupSession?
    @State private var onlineTask: Task<Void, Never>?
    @State private var isSupplementing = false
    @State private var history: [LookupHistoryEntry] = []
    @State private var favoritedIDs: Set<String> = []
    @StateObject private var speech = SpeechPlayer()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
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
                        if !query.isEmpty {
                            Button {
                                query = ""
                                results = []
                                onlineTask?.cancel()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityIdentifier("homeSearch.clear")
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

                    Button(ru ? "Готово" : "取消") {
                        onlineTask?.cancel()
                        speech.stop()
                        dismiss()
                    }
                    .font(.body.weight(.medium))
                    .accessibilityIdentifier("homeSearch.dismiss")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(Color(uiColor: .systemGroupedBackground))

                List {
                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        if !history.isEmpty {
                            Section(ru ? "История поиска" : "搜索历史") {
                                ForEach(history) { item in
                                    Button {
                                        query = item.lemma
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
                                    Text(ru ? "Попробуйте: привет, спасибо, студента, 你好, 大学" : "支持俄语原形、重音/无重音、е/ё 兼容、常见变格变位和中文反查。试试：你好、谢谢、привет、студента")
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
                                NavigationLink {
                                    HomeSearchDetailView(
                                        entry: entry,
                                        store: store,
                                        ru: ru,
                                        speech: speech,
                                        isFavorited: favoritedIDs.contains(StudyItem.fromLexeme(entry).id),
                                        onToggleFavorite: { toggleFavorite(entry) }
                                    )
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.stress ?? entry.lemma)
                                            .font(.headline)
                                        Text(entry.gloss)
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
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
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationBarHidden(true)
            .onChange(of: query) { _, newValue in
                performSearch(newValue)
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
        // Instant local search (< 10ms)
        let localHits = offlineIndex.search(trimmed)
        results = localHits
        if let first = localHits.first {
            history = LookupHistoryStore.record(lemma: first.lemma, chineseMeaning: first.gloss)
        }

        // Debounced online supplement that cancels stale requests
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
                let merged = OfflineLexiconIndex.mergeAndDeduplicate(local: localHits, remote: remoteHits, query: trimmed)
                results = merged
                if let first = merged.first {
                    history = LookupHistoryStore.record(lemma: first.lemma, chineseMeaning: first.gloss)
                }
            } catch {
                // Keep local offline results silently when network fails or request cancels
            }
            if !Task.isCancelled {
                isSupplementing = false
            }
        }
    }
}

private struct HomeSearchDetailView: View {
    let entry: Lexeme
    let store: StudyRepository
    let ru: Bool
    @ObservedObject var speech: SpeechPlayer
    let isFavorited: Bool
    let onToggleFavorite: () -> Void
    @State private var localFav: Bool = false

    var body: some View {
        List {
            Section {
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.stress ?? entry.lemma)
                        .font(.title2.bold())
                    Spacer()
                    Button {
                        onToggleFavorite()
                        localFav.toggle()
                    } label: {
                        Image(systemName: localFav ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("study.favorite")
                    Button {
                        _ = speech.play(entry.lemma)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("speech.play")
                }
                Text(entry.gloss)
                    .font(.body)
                    .textSelection(.enabled)
            }
            if let forms = entry.forms, !forms.isEmpty {
                Section(ru ? "Формы слова" : "常见词形变化") {
                    ForEach(forms.indices, id: \.self) { idx in
                        Button {
                            _ = speech.play(forms[idx].surface)
                        } label: {
                            LabeledContent(forms[idx].label, value: forms[idx].surface)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            if let examples = entry.examples, !examples.isEmpty {
                Section(ru ? "Примеры" : "双语例句") {
                    ForEach(examples.indices, id: \.self) { idx in
                        HStack(alignment: .top, spacing: 8) {
                            Text(examples[idx]).textSelection(.enabled)
                            Spacer(minLength: 4)
                            Button {
                                _ = speech.play(examples[idx].components(separatedBy: "\n").first ?? examples[idx])
                            } label: {
                                Image(systemName: "speaker.wave.1")
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
        .navigationTitle(entry.lemma)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { localFav = isFavorited }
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
