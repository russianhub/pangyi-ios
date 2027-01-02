import SwiftUI
import UIKit
import SafariServices
import PangyiCore

// MARK: - Signature Russian Stress Highlighting & POS Parsing

/// Renders Russian text with the stressed vowel (vowel + combining acute `\u{0301}`)
/// highlighted in warm crimson-coral for instant visual legibility.
struct StressedRussianText: View {
    let text: String
    let accentColor: Color

    init(_ text: String, accentColor: Color = Color(red: 0.86, green: 0.22, blue: 0.24)) {
        self.text = text
        self.accentColor = accentColor
    }

    var body: some View {
        if AppPreferencesStore.load().showStressHighlights {
            Text(Self.attributed(text, accentColor: accentColor))
        } else {
            Text(RussianTextProcessor.stripAcuteAccents(from: text))
        }
    }

    static func attributed(_ raw: String, accentColor: Color) -> AttributedString {
        let acuteScalar: Unicode.Scalar = "\u{0301}"
        guard raw.unicodeScalars.contains(acuteScalar) else {
            return AttributedString(raw)
        }
        var result = AttributedString()
        for ch in raw {
            var segment = AttributedString(String(ch))
            if ch.unicodeScalars.contains(acuteScalar) {
                segment.foregroundColor = accentColor
            }
            result.append(segment)
        }
        return result
    }
}

private struct ParsedLexemeGloss {
    let pos: String?
    let body: String

    static func parse(_ raw: String) -> ParsedLexemeGloss {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = trimmed.range(of: " · ") {
            let left = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let right = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !left.isEmpty, left.count <= 8, !right.isEmpty {
                return ParsedLexemeGloss(pos: left, body: right)
            }
        }
        return ParsedLexemeGloss(pos: nil, body: trimmed)
    }

    static func posTint(for pos: String) -> Color {
        switch pos {
        case let s where s.contains("名"): return Color(red: 0.15, green: 0.44, blue: 0.88)
        case let s where s.contains("动"): return Color(red: 0.49, green: 0.28, blue: 0.86)
        case let s where s.contains("形"): return Color(red: 0.04, green: 0.58, blue: 0.56)
        case let s where s.contains("副"): return Color(red: 0.88, green: 0.46, blue: 0.10)
        case let s where s.contains("感"): return Color(red: 0.86, green: 0.24, blue: 0.44)
        case let s where s.contains("介"), let s where s.contains("连"), let s where s.contains("代"):
            return Color(red: 0.30, green: 0.36, blue: 0.82)
        default:
            return Color("PangyiAccent")
        }
    }
}

// MARK: - StudyHome (with Zero-Jump Inline Search)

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

    // Inline Zero-Jump Search State
    @State private var isSearchActive = false
    @FocusState private var searchFocused: Bool
    @State private var query = ""
    @State private var results: [Lexeme] = []
    @State private var selectedEntry: Lexeme?
    @State private var isEditingQuery = true
    @State private var offlineIndex: OfflineLexiconIndex?
    @State private var lookupSession: DictionaryLookupSession?
    @State private var onlineTask: Task<Void, Never>?
    @State private var isSupplementing = false
    @State private var history: [LookupHistoryEntry] = []
    @State private var favoritedIDs: Set<String> = []
    @StateObject private var speech = SpeechPlayer()
    @EnvironmentObject private var account: AccountSessionObservable
    @State private var dailyWordOffset = 0
    @State private var quickTools: [QuickLookupTool] = QuickLookupEngineStore.load()
    @State private var activeSafariDestination: QuickLookupSafariDestination?
    @State private var showMnemonicSheet = false
    @State private var showMorphologySheet = false
    @State private var showEngineSettingsSheet = false

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }
    private var large: Bool { size.isAccessibilitySize }
    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 8), count: large ? 1 : (ru || size > .xLarge ? 2 : 4))
    }

    private static let starterQueries = ["привет", "замок", "идти", "столица", "你好", "大学", "朋友", "谢谢"]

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
            colors: colorScheme == .dark
                ? [Color(red: 0.11, green: 0.24, blue: 0.62), Color(red: 0.03, green: 0.36, blue: 0.44)]
                : [Color(red: 0.14, green: 0.35, blue: 0.88), Color(red: 0.02, green: 0.58, blue: 0.64)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            // Pinned Zero-Jump Search Bar (lives directly in StudyHome — never opens a modal!)
            inlineSearchBar
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 10)
                .background {
                    if isSearchActive {
                        Color(uiColor: .systemGroupedBackground)
                            .ignoresSafeArea(edges: .top)
                    } else {
                        heroGradient
                            .ignoresSafeArea(edges: .top)
                    }
                }

            if isSearchActive {
                QuickLookupDockBar(
                    tools: QuickLookupEngineStore.dockTools(from: quickTools),
                    ru: ru,
                    hasActiveWord: !activeLookupWord.isEmpty,
                    onTap: handleQuickToolTap,
                    onLongPressSettings: { showEngineSettingsSheet = true }
                )
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                .background(Color(uiColor: .systemGroupedBackground))
                .transition(.move(edge: .top).combined(with: .opacity))

                inlineSearchWorkspace
                    .transition(.opacity)
            } else {
                homeFeed
                    .transition(.opacity)
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(ru ? "Главная" : "旁译")
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: searchFocused) { _, focused in
            if focused {
                activateSearch()
                isEditingQuery = true
            }
        }
        .onChange(of: query) { _, newValue in
            account.recordActivity(.lookup)
            performSearch(newValue)
            if selectedEntry != nil && searchFocused {
                isEditingQuery = true
            }
        }
        .onAppear {
            refresh()
            ensureIndexLoaded()
        }
        .onChange(of: phase) {
            if phase == .active { refresh() }
        }
        .onDisappear {
            onlineTask?.cancel()
            speech.stop()
        }
        .sheet(item: $activeSafariDestination) { dest in
            QuickLookupSafariView(url: dest.url)
                .ignoresSafeArea()
        }
        .sheet(isPresented: $showMnemonicSheet) {
            QuickLookupMnemonicSheet(
                word: activeLookupWord,
                entry: activeLookupEntry,
                ru: ru,
                speech: speech
            )
        }
        .sheet(isPresented: $showMorphologySheet) {
            QuickLookupMorphologySheet(
                word: activeLookupWord,
                entry: activeLookupEntry,
                ru: ru,
                speech: speech
            )
        }
        .sheet(isPresented: $showEngineSettingsSheet) {
            QuickLookupEngineSettingsSheet(
                tools: $quickTools,
                ru: ru
            )
        }
    }

    private var activeLookupWord: String {
        if let entry = selectedEntry, !isEditingQuery {
            return entry.lemma
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return trimmed
        }
        return history.first?.lemma ?? ""
    }

    private var activeLookupEntry: Lexeme? {
        if let entry = selectedEntry, !isEditingQuery {
            return entry
        }
        if let first = results.first {
            return first
        }
        let word = activeLookupWord
        guard !word.isEmpty else { return nil }
        return (offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()).search(word).first
    }

    private func handleQuickToolTap(_ tool: QuickLookupTool) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        switch tool.kind {
        case .mnemonic:
            searchFocused = false
            showMnemonicSheet = true
        case .morphology:
            searchFocused = false
            showMorphologySheet = true
        case .web:
            searchFocused = false
            if let url = QuickLookupEngineStore.resolvedURL(for: tool, query: activeLookupWord) {
                activeSafariDestination = QuickLookupSafariDestination(title: tool.titleZh, url: url)
            }
        case .settings:
            searchFocused = false
            showEngineSettingsSheet = true
        }
    }

    // MARK: - Inline Search Bar

    private var inlineSearchBar: some View {
        HStack(spacing: 10) {
            if isSearchActive && selectedEntry != nil && !isEditingQuery {
                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                        selectedEntry = nil
                        isEditingQuery = true
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(width: 34, height: 34)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                }
                .accessibilityIdentifier("homeSearch.backToList")
            }

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isSearchActive ? Color("PangyiAccent") : (colorScheme == .dark ? .secondary : Color(red: 0.24, green: 0.36, blue: 0.56)))

                TextField(
                    ru ? "Поиск по словарю (RU / ZH)" : "查单词，输入俄语、变格或中文",
                    text: $query
                )
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .font(.body)
                .foregroundStyle(.primary)
                .accessibilityIdentifier("home.lookup")
                .onTapGesture {
                    activateSearch()
                    searchFocused = true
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
                            .font(.system(size: 17))
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityIdentifier("homeSearch.clear")
                } else if !isSearchActive {
                    Text("RU ⇄ ZH")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                colorScheme == .dark
                    ? Color(uiColor: .secondarySystemGroupedBackground)
                    : Color.white.opacity(isSearchActive ? 1.0 : 0.96),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(
                        isSearchActive
                            ? Color("PangyiAccent").opacity(0.45)
                            : Color.white.opacity(colorScheme == .dark ? 0.14 : 0.6),
                        lineWidth: isSearchActive ? 1.5 : 1
                    )
            )
            .shadow(color: .black.opacity(isSearchActive ? 0.05 : 0.10), radius: isSearchActive ? 6 : 12, y: 4)

            if isSearchActive {
                Button(ru ? "Отмена" : "取消") {
                    deactivateSearch()
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color("PangyiAccent"))
                .accessibilityIdentifier("homeSearch.dismiss")
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.88), value: isSearchActive)
    }

    // MARK: - Inline Search Workspace

    @ViewBuilder
    private var inlineSearchWorkspace: some View {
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
                    if let hit = (offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()).search(word).first {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedEntry = hit
                            isEditingQuery = false
                            searchFocused = false
                        }
                        history = LookupHistoryStore.record(lemma: hit.lemma, chineseMeaning: hit.gloss)
                    } else {
                        selectedEntry = nil
                        isEditingQuery = true
                    }
                }
            )
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        searchEmptyState
                    } else if results.isEmpty && !isSupplementing {
                        searchNoMatchesCard
                    } else {
                        searchResultsHeader
                        ForEach(results) { entry in
                            searchResultCard(entry)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 32)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
        }
    }

    private var searchEmptyState: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Offline engine status badge
            HStack(spacing: 8) {
                Image(systemName: "bolt.shield.fill")
                    .foregroundStyle(.teal)
                let count = offlineIndex?.count ?? 0
                Text(ru
                     ? "Оффлайн-словарь готов · \(count) слов"
                     : "本地离线引擎就绪 · 已索引 \(count) 词")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(ru ? "Мгновенный поиск" : "毫秒级响应")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.teal.opacity(0.14), in: Capsule())
                    .foregroundStyle(.teal)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            // Quick starter chips
            VStack(alignment: .leading, spacing: 10) {
                Text(ru ? "Попробуйте поискать" : "高频试查")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Self.starterQueries, id: \.self) { chip in
                            Button {
                                query = chip
                                performSearch(chip)
                                searchFocused = false
                            } label: {
                                Text(chip)
                                    .font(.subheadline.weight(.medium))
                                    .padding(.horizontal, 13)
                                    .padding(.vertical, 8)
                                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
                                    .overlay(
                                        Capsule().stroke(Color.primary.opacity(0.06), lineWidth: 1)
                                    )
                                    .foregroundStyle(.primary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            // Recent history
            if !history.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label(ru ? "Недавние запросы" : "最近查询", systemImage: "clock.arrow.circlepath")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(ru ? "Очистить" : "清空") {
                            LookupHistoryStore.clear()
                            history = []
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(history.prefix(12).enumerated()), id: \.element.id) { idx, item in
                            Button {
                                query = item.lemma
                                performSearch(item.lemma)
                                searchFocused = false
                            } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "magnifyingglass")
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                    Text(item.lemma)
                                        .font(.body.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    Text(ParsedLexemeGloss.parse(item.chineseMeaning).body)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            if idx < min(history.count, 12) - 1 {
                                Divider().padding(.leading, 38)
                            }
                        }
                    }
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .padding(.top, 4)
    }

    private var searchNoMatchesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "text.magnifyingglass")
                    .font(.title3)
                    .foregroundStyle(Color("PangyiAccent"))
                Text(ru ? "Совпадений не найдено" : "未在本地词库找到完全匹配")
                    .font(.headline)
            }
            Text(ru
                 ? "Проверьте написание, попробуйте начальную форму или скачайте полный оффлайн-словарь (210K) в Настройках."
                 : "可检查拼写、尝试输入俄语原形，或前往「我的 → 离线词库包管理」下载 21 万词全量 SQLite 词库。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var searchResultsHeader: some View {
        HStack(spacing: 8) {
            Text(ru ? "Найдено: \(results.count)" : "匹配词条 · \(results.count) 条")
                .font(.caption.weight(.bold))
                .foregroundStyle(.secondary)
            if isSupplementing {
                ProgressView().controlSize(.mini)
            }
            Spacer()
            Text(ru ? "Нажмите для подробного разбора" : "点击查看详释与变格")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 4)
    }

    private func searchResultCard(_ entry: Lexeme) -> some View {
        let parsed = ParsedLexemeGloss.parse(entry.gloss)
        let hasProProfile = ProDictionaryCatalog.profile(for: entry) != nil

        return HStack(alignment: .center, spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.88)) {
                    selectedEntry = entry
                    isEditingQuery = false
                    searchFocused = false
                }
                history = LookupHistoryStore.record(lemma: entry.lemma, chineseMeaning: entry.gloss)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        StressedRussianText(entry.stress ?? entry.lemma)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)

                        if let pos = parsed.pos {
                            let tint = ParsedLexemeGloss.posTint(for: pos)
                            Text(pos)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(tint.opacity(colorScheme == .dark ? 0.24 : 0.12), in: Capsule())
                                .foregroundStyle(tint)
                        }

                        if hasProProfile {
                            Text(ru ? "PRO" : "精编")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 0.16, green: 0.38, blue: 0.89), Color(red: 0, green: 0.60, blue: 0.64)],
                                        startPoint: .leading, endPoint: .trailing
                                    ),
                                    in: Capsule()
                                )
                                .foregroundStyle(.white)
                        }
                    }

                    Text(parsed.body)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeSearch.result.\(entry.lemma)")

            Button {
                _ = speech.play(entry.lemma)
            } label: {
                Image(systemName: "speaker.wave.2.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color("PangyiAccent"))
                    .frame(width: 36, height: 36)
                    .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.20 : 0.10), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("speech.play")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.045), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.03), radius: 6, y: 2)
    }

    // MARK: - Home Feed

    private var homeFeed: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                quickHeroShortcuts
                flagshipSpotlightCarousel
                dailyWordCard
                studyArenaBannerCard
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
            .padding(.top, 8)
            .padding(.bottom, 36)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .clipped()
        .background {
            let base = Color(uiColor: .systemGroupedBackground)
            ZStack(alignment: .top) {
                base
                heroGradient
                    .overlay(LinearGradient(stops: [.init(color: .clear, location: 0.55),
                                                    .init(color: base, location: 1)],
                                            startPoint: .top, endPoint: .bottom))
                    .frame(height: large ? 760 : (ru || size > .xLarge ? 480 : 350))
            }.ignoresSafeArea()
        }
    }

    private var quickHeroShortcuts: some View {
        LazyVGrid(columns: columns, spacing: 14) {
            shortcut(.feature("translate"), "character.bubble.fill", ru ? "Перевод" : "翻译", "home.translate")
            shortcut(.feature("listenSample"), "headphones", ru ? "Аудио" : "听读", "home.listen")
            shortcut(.feature("readingSample"), "book.fill", ru ? "Чтение" : "阅读", "home.read")
            shortcut(.hub, "square.grid.2x2.fill", ru ? "Все разделы" : "全部功能", "learning.open")
        }
        .foregroundStyle(.white)
        .padding(.bottom, 4)
    }



    private var studyArenaBannerCard: some View {
        let station = account.currentStation
        return NavigationLink(value: LearningRoute.feature("ranking")) {
            HStack(spacing: 12) {
                Text(account.session?.user.avatar.emoji ?? station.emoji)
                    .font(.system(size: 30))
                    .frame(width: 48, height: 48)
                    .background(.white.opacity(0.16), in: Circle())

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(ru ? "Транссиб · Рейтинг учёбы" : "西伯利亚自习风云榜")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Circle()
                            .fill(account.isActivelyFocusing ? Color.green : Color.orange)
                            .frame(width: 7, height: 7)
                    }
                    Text("\(station.emoji) \(station.name(ru: ru))")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.yellow)
                    Text(ru
                         ? "Сегодня: \(StudyArenaFallbackBuilder.formatDuration(account.effectiveTodaySeconds, ru: true)) · Нажмите, чтобы обогнать!"
                         : "今日有效学时 \(StudyArenaFallbackBuilder.formatDuration(account.effectiveTodaySeconds, ru: false)) · 点此查看排名与递红茶")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.84))
                        .lineLimit(1)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(14)
            .background(
                LinearGradient(
                    colors: [Color(red: 0.12, green: 0.18, blue: 0.33), Color(red: 0.22, green: 0.28, blue: 0.48)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private var dailyWordCard: some View {
        let item = DailyStudySpotlight.wordOfDay(offset: dailyWordOffset)
        let favID = "daily:\(item.id)"
        let isSaved = favoritedIDs.contains(favID) || store.contains(id: favID)

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(ru ? "Слово дня" : "今日一词 · 离线精讲", systemImage: "sun.max.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("PangyiAccent"))
                Text(item.level)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color("PangyiAccent"), in: Capsule())
                Text(item.posTag)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color(.tertiarySystemGroupedBackground), in: Capsule())
                Spacer()
                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                    #endif
                    withAnimation(.snappy(duration: 0.22)) {
                        dailyWordOffset += 1
                    }
                } label: {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color(.tertiarySystemGroupedBackground), in: Circle())
                }
                .accessibilityLabel(ru ? "Другое слово" : "换一词")
            }

            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    StressedRussianText(item.russianStressed)
                        .font(.title3.weight(.bold))
                    Text(ru ? "\(item.meaningZh) · \(item.meaningRu)" : item.meaningZh)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.9))
                }
                Spacer(minLength: 8)
                HStack(spacing: 7) {
                    Button {
                        #if canImport(UIKit)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        #endif
                        _ = speech.play(item.plainRussian, rateMultiplier: 0.7)
                    } label: {
                        Text("0.7×")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ru ? "Медленно озвучить слово" : "0.7倍慢读今日一词")

                    Button {
                        #if canImport(UIKit)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        #endif
                        _ = speech.play(item.plainRussian)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color("PangyiAccent"), in: Circle())
                    }
                    .accessibilityLabel(ru ? "Озвучить слово" : "朗读今日一词")

                    Button {
                        let candidate = StudyItem(
                            id: favID,
                            kind: .word,
                            russianText: item.plainRussian,
                            stressedText: item.russianStressed,
                            chineseMeaning: item.meaningZh
                        )
                        if store.toggleFavorite(candidate) {
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            }
                            #endif
                            favoritedIDs.insert(favID)
                        } else {
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            favoritedIDs.remove(favID)
                        }
                        refresh()
                    } label: {
                        Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(isSaved ? .white : Color("PangyiAccent"))
                            .frame(width: 34, height: 34)
                            .background(
                                isSaved ? Color("PangyiAccent") : Color("PangyiAccent").opacity(0.14),
                                in: Circle()
                            )
                    }
                    .accessibilityLabel(ru ? "Сохранить слово" : "收藏到生词本")
                }
            }

            Button {
                #if canImport(UIKit)
                if AppPreferencesStore.load().hapticsEnabled {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
                #endif
                _ = speech.play(RussianTextProcessor.stripAcuteAccents(from: item.exampleRuStressed))
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        StressedRussianText(item.exampleRuStressed)
                            .font(.caption.weight(.semibold))
                        Text(item.exampleZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "play.circle.fill")
                        .font(.body)
                        .foregroundStyle(Color("PangyiAccent").opacity(0.85))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .padding(.top, 2)
                Text(item.memoryTipZh)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), lineWidth: 0.8)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.04), radius: 8, y: 3)
    }

    private var flagshipSpotlightCarousel: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(ru ? "Флагманские тренажёры" : "✨ 旁译旗舰训练营 · 一键直达", systemImage: "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    flagshipCard(
                        route: .feature("articles"),
                        icon: "waveform.and.magnifyingglass",
                        title: ru ? "Билингва-ридер" : "双语精读点读机",
                        subtitle: ru ? "A1–B2 · ударения офлайн" : "A1–B2 离线重音点读",
                        colors: [.blue, .indigo]
                    )
                    flagshipCard(
                        route: .feature("typing"),
                        icon: "keyboard.fill",
                        title: ru ? "Спринт ЙЦУКЕН" : "俄语打字闯关",
                        subtitle: ru ? "5 этапов · 60с рекорд" : "33 键指法 · 60秒冲刺",
                        colors: [.orange, .pink]
                    )
                    flagshipCard(
                        route: .feature("morphology"),
                        icon: "bolt.circle.fill",
                        title: ru ? "Падежи и глаголы" : "变格变位刷题",
                        subtitle: ru ? "32 задания · правила" : "32 题六格/变位/动词体",
                        colors: [.purple, .blue]
                    )
                    flagshipCard(
                        route: .feature("scenario"),
                        icon: "mic.badge.plus",
                        title: ru ? "Ролевые диалоги" : "情景口语角色扮演",
                        subtitle: ru ? "6 сцен · теневой повтор" : "6 大场景离线盲说跟读",
                        colors: [.teal, .mint]
                    )
                    flagshipCard(
                        route: .feature("mock"),
                        icon: "doc.richtext.fill",
                        title: ru ? "Экзамены и PDF" : "高考俄语 2010–2026",
                        subtitle: ru ? "62 теста · A4 PDF" : "62 套卷 · 旁译水印 PDF",
                        colors: [.red, .orange]
                    )
                    flagshipCard(
                        route: .feature("alphabet"),
                        icon: "pencil.tip.crop.circle",
                        title: ru ? "33 буквы · прописи" : "33 字母手写临摹",
                        subtitle: ru ? "5 этапов · холст" : "5 关地图 · 描红画板",
                        colors: [.indigo, .purple]
                    )
                    flagshipCard(
                        route: .feature("grammar"),
                        icon: "text.book.closed.fill",
                        title: ru ? "Справочник 6 падежей" : "语法速查宝典",
                        subtitle: ru ? "Падежи · предлоги · вид" : "6 格/前置词/动词秒搜",
                        colors: [.cyan, .blue]
                    )
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func flagshipCard(
        route: LearningRoute,
        icon: String,
        title: String,
        subtitle: String,
        colors: [Color]
    ) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 10) {
                Image(systemName: icon)
                    .font(.title3.bold())
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(
                        LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 10, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption.bold())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 15, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.055), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }

    private func activateSearch() {
        ensureIndexLoaded()
        history = LookupHistoryStore.load()
        favoritedIDs = Set(store.allItems().map(\.id))
        if !isSearchActive {
            withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                isSearchActive = true
            }
        }
    }

    private func deactivateSearch() {
        onlineTask?.cancel()
        speech.stop()
        searchFocused = false
        withAnimation(.spring(response: 0.26, dampingFraction: 0.90)) {
            isSearchActive = false
            selectedEntry = nil
            isEditingQuery = true
            query = ""
            results = []
        }
    }

    private func ensureIndexLoaded() {
        if offlineIndex == nil {
            offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
        }
        if lookupSession == nil {
            lookupSession = DictionaryLookupSession(api: api)
        }
    }

    private func toggleFavorite(_ entry: Lexeme) {
        let candidate = StudyItem.fromLexeme(entry)
        if store.toggleFavorite(candidate) {
            favoritedIDs.insert(candidate.id)
        } else {
            favoritedIDs.remove(candidate.id)
        }
        refresh()
    }

    private func performSearch(_ raw: String) {
        onlineTask?.cancel()
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            results = []
            isSupplementing = false
            return
        }
        ensureIndexLoaded()
        let localHits = (offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()).search(trimmed)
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

    private func refresh() {
        saved = store.allItems().count
        due = store.dueItems().count
        lastFeatureID = StudyRecordsEngine.loadLastOpenedFeature()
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
                .font(.system(size: color == nil ? 26 : 21, weight: .semibold))
                .foregroundStyle(color ?? .white)
                .frame(width: 48, height: color == nil ? 38 : 48)
                .background(
                    (color.map { $0.opacity(colorScheme == .dark ? 0.22 : 0.12) } ?? Color.white.opacity(0.16)),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
                Text(title)
                    .font(color == nil ? .caption.weight(.semibold) : .caption.weight(.semibold))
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
                            activateSearch()
                            searchFocused = true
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
                .frame(width: 48, height: 48)
                .background(color.opacity(colorScheme == .dark ? 0.22 : 0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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
                    Text("за́мок / замо́к").font(.system(.subheadline, design: .rounded, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Label(ru ? "Начать" : "开始挑战", systemImage: "play.fill")
                        .font(.subheadline.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 17).frame(minHeight: 40)
                        .background(Color(red: 0.83, green: 0.23, blue: 0.09), in: Capsule())
                }.padding(.leading, 18).padding(.vertical, 17).layoutPriority(1)
                Spacer(minLength: 0)
                if !large {
                    Image("StudyFox").resizable().scaledToFit()
                        .frame(maxWidth: 170).accessibilityHidden(true)
                }
            }
            .foregroundStyle(colorScheme == .dark ? Color.white : Color(red: 0.28, green: 0.15, blue: 0.12))
            .background(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [Color(red: 0.34, green: 0.20, blue: 0.13), Color(red: 0.24, green: 0.15, blue: 0.11)]
                        : [Color(red: 1, green: 0.96, blue: 0.87), Color(red: 1, green: 0.84, blue: 0.62)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ),
                in: RoundedRectangle(cornerRadius: 23, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 23, style: .continuous)
                    .stroke(Color.orange.opacity(colorScheme == .dark ? 0.28 : 0.18), lineWidth: 1)
            )
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.20 : 0.05), radius: 10, y: 4)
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
                        .frame(width: 42, height: 42)
                        .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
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
                        .frame(width: 42, height: 42)
                        .background(Color.blue.opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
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
                }.padding(12).background(Color.indigo.opacity(colorScheme == .dark ? 0.20 : 0.09), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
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
        .background(tint.opacity(colorScheme == .dark ? 0.18 : 0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Learning Dashboard View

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

    private func quickTrackPill(route: LearningRoute, title: String, icon: String, tint: Color) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(.secondarySystemGroupedBackground), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(tint.opacity(colorScheme == .dark ? 0.35 : 0.22), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                NavigationLink(value: LearningRoute.feature("wordbooks")) {
                    HStack(spacing: 14) {
                        Image(systemName: "books.vertical.fill")
                            .font(.title2)
                            .foregroundStyle(.white)
                            .frame(width: 48, height: 48)
                            .background(Color.indigo, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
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

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        quickTrackPill(route: .feature("grammar"), title: ru ? "Справочник" : "语法速查宝典", icon: "text.book.closed.fill", tint: .blue)
                        quickTrackPill(route: .feature("articles"), title: ru ? "Билингва" : "双语精读点读", icon: "waveform.and.magnifyingglass", tint: .indigo)
                        quickTrackPill(route: .feature("mock"), title: ru ? "Экзамены" : "高考真题 62套", icon: "doc.richtext.fill", tint: .red)
                        quickTrackPill(route: .feature("scenario"), title: ru ? "Диалоги" : "口语实时打分", icon: "mic.badge.plus", tint: .teal)
                    }
                }
                .accessibilityIdentifier("learn.quickTracks")

                if let id = lastFeatureID,
                   let feature = LearningFeature.all.first(where: { $0.id == id }) {
                    NavigationLink(value: LearningRoute.feature(feature.id)) {
                        HStack(spacing: 12) {
                            Image(systemName: feature.icon)
                                .foregroundStyle(Color("PangyiAccent"))
                                .frame(width: 38, height: 38)
                                .background(Color("PangyiAccent").opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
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
                                                .frame(width: 48, height: 48)
                                                .background(group.homeTint.opacity(colorScheme == .dark ? 0.22 : 0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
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

// MARK: - Flagship Dictionary Detail View V3.0

/// Flagship Dictionary Detail View with highlighted Cyrillic stress, color-coded POS pills,
/// tap-to-lookup examples, zebra-striped inflection tables, and zero empty modules.
struct ProDictionaryDetailView: View {
    let entry: Lexeme
    let profile: ProLexemeProfile?
    let store: StudyRepository
    let ru: Bool
    @ObservedObject var speech: SpeechPlayer
    let isFavorited: Bool
    let onToggleFavorite: () -> Void
    let onLookupWord: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var localFav = false
    @State private var copiedTip = false
    @State private var activeAnchor = "senses"

    private var parsedGloss: ParsedLexemeGloss {
        ParsedLexemeGloss.parse(profile?.shortGlossZh ?? entry.gloss)
    }

    private var synthesizedGuide: SynthesizedLexemeGuide? {
        profile == nil ? RussianMorphologySynthesizer.synthesize(for: entry) : nil
    }

    private var effectiveGrammar: LexemeGrammar? {
        profile?.grammar ?? synthesizedGuide?.grammar
    }

    private var effectiveExplanationLines: [String] {
        profile?.structuredExplanationLines ?? synthesizedGuide?.usagePoints ?? []
    }

    private var anchors: [(id: String, title: String)] {
        var items: [(String, String)] = []
        items.append(("senses", ru ? "Значения" : "释义"))
        if let p = profile, !p.allExamples.isEmpty { items.append(("examples", ru ? "Примеры" : "例句")) }
        else if let exs = entry.examples, !exs.isEmpty { items.append(("examples", ru ? "Примеры" : "例句")) }
        if effectiveGrammar != nil || (entry.forms?.isEmpty == false) {
            items.append(("grammar", ru ? "Формы" : "变格变位"))
        }
        if let p = profile, !p.collocations.isEmpty { items.append(("collocations", ru ? "Сочетания" : "搭配")) }
        if let p = profile, !p.comparisons.isEmpty { items.append(("comparisons", ru ? "Сравнение" : "辨析")) }
        if let p = profile, !p.relations.isEmpty { items.append(("relations", ru ? "Связи" : "关联")) }
        if !effectiveExplanationLines.isEmpty { items.append(("explain", ru ? "Разбор" : "用法讲解")) }
        return items
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    heroHeaderCard
                    anchorStrip(proxy: proxy)
                    sensesCard
                    examplesCard
                    grammarCard
                    collocationsCard
                    comparisonsCard
                    relationsCard
                    explanationCard
                    externalLinksCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .padding(.bottom, 32)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear { localFav = isFavorited }
        .onChange(of: entry.id) { _, _ in
            localFav = isFavorited
            activeAnchor = "senses"
        }
    }

    private var heroHeaderCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                StressedRussianText(profile?.stressed ?? entry.stress ?? entry.lemma)
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .textSelection(.enabled)

                Text(parsedGloss.body)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary.opacity(0.92))
                    .lineSpacing(3)

                HStack(spacing: 8) {
                    if let pos = profile?.posZh ?? parsedGloss.pos, !pos.isEmpty {
                        let tint = ParsedLexemeGloss.posTint(for: pos)
                        Text(pos)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(tint.opacity(colorScheme == .dark ? 0.24 : 0.13), in: Capsule())
                            .foregroundStyle(tint)
                    }
                    if let tag = effectiveGrammar?.summaryTag {
                        Text(tag)
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Color.purple.opacity(colorScheme == .dark ? 0.24 : 0.12), in: Capsule())
                            .foregroundStyle(.purple)
                    }
                }
                if let baseLemma = synthesizedGuide?.suggestedBaseLemma, baseLemma != entry.lemma.lowercased() {
                    Button {
                        onLookupWord(baseLemma)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.uturn.left.circle.fill")
                                .font(.caption.weight(.bold))
                            Text(ru ? "Основная форма: \(baseLemma)" : "查看原形主词条：\(baseLemma)")
                                .font(.caption.weight(.bold))
                            Image(systemName: "chevron.right")
                                .font(.caption2.bold())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.24 : 0.12), in: Capsule())
                        .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Frosted 4-action pill bar (Speak + 0.7x Slow + Favorite + Copy Stressed)
            HStack(spacing: 8) {
                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    #endif
                    _ = speech.play(entry.lemma)
                } label: {
                    Label(ru ? "Озвучить" : "朗读", systemImage: "speaker.wave.2.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.16, green: 0.38, blue: 0.89), Color(red: 0, green: 0.60, blue: 0.64)],
                                startPoint: .leading, endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("speech.play")

                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    #endif
                    _ = speech.play(entry.lemma, rateMultiplier: 0.70)
                } label: {
                    Text("0.7×")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            Color("PangyiAccent").opacity(colorScheme == .dark ? 0.22 : 0.12),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ru ? "Медленно" : "慢速精听")

                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    #endif
                    onToggleFavorite()
                    localFav.toggle()
                } label: {
                    Label(
                        localFav ? (ru ? "В избранном" : "已收藏") : (ru ? "Сохранить" : "收藏"),
                        systemImage: localFav ? "bookmark.fill" : "bookmark"
                    )
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        (localFav ? Color.orange : Color.primary).opacity(colorScheme == .dark ? 0.18 : 0.08),
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .foregroundStyle(localFav ? .orange : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("study.favorite")

                Button {
                    let copyText = AppPreferencesStore.load().showStressHighlights
                        ? (profile?.stressed ?? entry.stress ?? entry.lemma)
                        : entry.lemma
                    #if canImport(UIKit)
                    UIPasteboard.general.string = copyText
                    if AppPreferencesStore.load().hapticsEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    #endif
                    copiedTip = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copiedTip = false }
                } label: {
                    Image(systemName: copiedTip ? "checkmark" : "doc.on.doc")
                        .font(.subheadline.weight(.semibold))
                        .frame(width: 42, height: 40)
                        .background(
                            (copiedTip ? Color.green : Color.primary).opacity(colorScheme == .dark ? 0.18 : 0.08),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .foregroundStyle(copiedTip ? .green : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ru ? "Копировать" : "复制单词")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.13, green: 0.18, blue: 0.28), Color(uiColor: .secondarySystemGroupedBackground)]
                    : [Color(red: 0.94, green: 0.97, blue: 1.0), Color.white],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.28 : 0.14), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 10, y: 4)
    }

    private func anchorStrip(proxy: ScrollViewProxy) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(anchors, id: \.id) { anchor in
                    let isSelected = activeAnchor == anchor.id
                    Button {
                        activeAnchor = anchor.id
                        withAnimation(.easeInOut(duration: 0.22)) {
                            proxy.scrollTo(anchor.id, anchor: .top)
                        }
                    } label: {
                        Text(anchor.title)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(
                                isSelected
                                    ? Color("PangyiAccent")
                                    : Color(uiColor: .secondarySystemGroupedBackground),
                                in: Capsule()
                            )
                            .foregroundStyle(isSelected ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sensesCard: some View {
        sectionCard(id: "senses", icon: "text.book.closed.fill", tint: .blue, title: ru ? "Значения" : "完整释义") {
            if let p = profile {
                ForEach(Array(p.senses.enumerated()), id: \.element.id) { idx, sense in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            Text("\(idx + 1)")
                                .font(.caption2.bold())
                                .frame(width: 20, height: 20)
                                .background(Color("PangyiAccent"), in: Circle())
                                .foregroundStyle(.white)
                            Text(sense.partOfSpeechZh)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(ParsedLexemeGloss.posTint(for: sense.partOfSpeechZh))
                            if let reg = sense.register {
                                Text(reg)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.orange)
                            }
                        }
                        Text(sense.glossZh)
                            .font(.body.weight(.semibold))
                            .lineSpacing(3)
                        if let scene = sense.scene {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.caption2)
                                    .foregroundStyle(.teal)
                                    .padding(.top, 2)
                                Text("\(ru ? "Контекст" : "使用场景")：\(scene)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.teal.opacity(colorScheme == .dark ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        if let gn = sense.grammarNote {
                            HStack(alignment: .top, spacing: 6) {
                                Image(systemName: "info.circle.fill")
                                    .font(.caption2)
                                    .foregroundStyle(.indigo)
                                    .padding(.top, 2)
                                Text("\(ru ? "Примечание" : "语法说明")：\(gn)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.indigo.opacity(colorScheme == .dark ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                    if idx < p.senses.count - 1 { Divider().padding(.vertical, 2) }
                }
            } else {
                Text(parsedGloss.body)
                    .font(.body)
                    .lineSpacing(4)
            }
        }
    }

    @ViewBuilder
    private var examplesCard: some View {
        if let p = profile, !p.allExamples.isEmpty {
            sectionCard(id: "examples", icon: "quote.bubble.fill", tint: .teal, title: ru ? "Примеры (нажмите на слово)" : "实用双语例句 · 点词即查") {
                ForEach(Array(p.allExamples.enumerated()), id: \.element.id) { idx, ex in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 5) {
                            RussianInteractiveText(text: ex.russian, selectedToken: nil) { token in
                                onLookupWord(token.surface)
                            }
                            Text(ex.chinese)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineSpacing(2)
                        }
                        Spacer(minLength: 4)
                        Button {
                            _ = speech.play(ex.russian)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.teal)
                                .frame(width: 32, height: 32)
                                .background(Color.teal.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    if idx < p.allExamples.count - 1 { Divider() }
                }
            }
        } else if let exs = entry.examples, !exs.isEmpty {
            sectionCard(id: "examples", icon: "quote.bubble.fill", tint: .teal, title: ru ? "Примеры" : "双语例句 · 点词即查") {
                ForEach(exs.indices, id: \.self) { idx in
                    let parts = exs[idx].components(separatedBy: "\n")
                    let ruLine = parts.first ?? exs[idx]
                    let zhLine = parts.count > 1 ? parts.dropFirst().joined(separator: " ") : nil
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            RussianInteractiveText(text: ruLine, selectedToken: nil) { token in
                                onLookupWord(token.surface)
                            }
                            if let zhLine, !zhLine.isEmpty {
                                Text(zhLine).font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 4)
                        Button {
                            _ = speech.play(ruLine)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.teal)
                                .frame(width: 32, height: 32)
                                .background(Color.teal.opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    if idx < exs.count - 1 { Divider() }
                }
            }
        }
    }

    @ViewBuilder
    private var grammarCard: some View {
        if let g = effectiveGrammar {
            sectionCard(id: "grammar", icon: "tablecells.fill", tint: .purple, title: ru ? "Грамматика и формы" : "变格与变位") {
                if let rows = g.nounCases, !rows.isEmpty {
                    VStack(spacing: 0) {
                        HStack {
                            Text(ru ? "Падеж" : "格").font(.caption.bold()).frame(width: 88, alignment: .leading)
                            Text(ru ? "Ед. ч." : "单数").font(.caption.bold()).frame(maxWidth: .infinity, alignment: .leading)
                            Text(ru ? "Мн. ч." : "复数").font(.caption.bold()).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.purple.opacity(colorScheme == .dark ? 0.18 : 0.08))

                        ForEach(Array(rows.enumerated()), id: \.element.id) { idx, row in
                            HStack {
                                Text(row.caseName).font(.caption.weight(.medium)).foregroundStyle(.secondary).frame(width: 88, alignment: .leading)
                                StressedRussianText(row.singular).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                                StressedRussianText(row.plural).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(idx % 2 == 1 ? Color.primary.opacity(0.03) : Color.clear)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.primary.opacity(0.06), lineWidth: 1))

                    if let irr = g.irregularNote {
                        Text(irr).font(.caption.weight(.medium)).foregroundStyle(.orange).padding(.top, 2)
                    }
                }
                if let aspect = g.aspect {
                    LabeledContent(ru ? "Вид" : "动词体", value: aspect + (g.aspectPair.map { " / 对应：\($0)" } ?? ""))
                }
                if let gov = g.governance {
                    LabeledContent(ru ? "Управление" : "支配关系", value: gov)
                }
                if let conj = g.verbConjugation, !conj.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(conj.indices, id: \.self) { i in
                            HStack {
                                Text(conj[i].label).font(.caption.weight(.medium)).foregroundStyle(.secondary)
                                Spacer()
                                StressedRussianText(conj[i].surface).font(.subheadline.weight(.semibold))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(i % 2 == 1 ? Color.primary.opacity(0.03) : Color.clear)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                if let past = g.pastForms {
                    LabeledContent(ru ? "Прошедшее время" : "过去时", value: past)
                }
                if let imp = g.imperative {
                    LabeledContent(ru ? "Повелительное" : "命令式", value: imp)
                }
                if let adj = g.adjectiveForms, !adj.isEmpty {
                    ForEach(adj.indices, id: \.self) { i in
                        HStack {
                            Text(adj[i].label).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            StressedRussianText(adj[i].surface).font(.subheadline.weight(.semibold))
                        }
                    }
                }
                if let rule = g.usageRule {
                    Text(rule).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        } else if let forms = entry.forms, !forms.isEmpty {
            sectionCard(id: "grammar", icon: "tablecells.fill", tint: .purple, title: ru ? "Формы слова" : "常见词形变化") {
                VStack(spacing: 0) {
                    ForEach(forms.indices, id: \.self) { i in
                        HStack {
                            Text(RussianMorphologySynthesizer.localizeFormLabel(forms[i].label)).font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            StressedRussianText(forms[i].surface).font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(i % 2 == 1 ? Color.primary.opacity(0.03) : Color.clear)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var collocationsCard: some View {
        if let cols = profile?.collocations, !cols.isEmpty {
            sectionCard(id: "collocations", icon: "link", tint: .indigo, title: ru ? "Сочетания" : "高频搭配") {
                ForEach(Array(cols.enumerated()), id: \.element.id) { idx, col in
                    VStack(alignment: .leading, spacing: 3) {
                        StressedRussianText(col.phrase).font(.subheadline.weight(.semibold))
                        Text(col.meaningZh + (col.note.map { "（\($0)）" } ?? ""))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    if idx < cols.count - 1 { Divider() }
                }
            }
        }
    }

    @ViewBuilder
    private var comparisonsCard: some View {
        if let cmps = profile?.comparisons, !cmps.isEmpty {
            sectionCard(id: "comparisons", icon: "arrow.left.arrow.right.circle.fill", tint: .orange, title: ru ? "Различия" : "近义与易混词辨析") {
                ForEach(Array(cmps.enumerated()), id: \.element.id) { idx, cmp in
                    VStack(alignment: .leading, spacing: 6) {
                        Button {
                            onLookupWord(cmp.targetWord)
                        } label: {
                            HStack(spacing: 4) {
                                Text(ru ? "Сравнить с" : "对比")
                                    .font(.caption.weight(.bold))
                                StressedRussianText(cmp.stressed)
                                    .font(.subheadline.weight(.bold))
                                Image(systemName: "arrow.right")
                                    .font(.caption2.bold())
                            }
                            .foregroundStyle(Color("PangyiAccent"))
                        }
                        .buttonStyle(.plain)
                        Text(cmp.difference).font(.subheadline)
                        Text("\(cmp.exampleRu)\n\(cmp.exampleZh)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    if idx < cmps.count - 1 { Divider() }
                }
            }
        }
    }

    @ViewBuilder
    private var relationsCard: some View {
        if let rels = profile?.relations, !rels.isEmpty {
            sectionCard(id: "relations", icon: "point.3.connected.trianglepath.dotted", tint: .mint, title: ru ? "Связанные слова" : "关联词汇") {
                ForEach(Array(rels.enumerated()), id: \.element.id) { idx, rel in
                    Button {
                        onLookupWord(rel.word)
                    } label: {
                        HStack(spacing: 8) {
                            Text(rel.type.label(ru: ru))
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Color.teal.opacity(0.14), in: Capsule())
                                .foregroundStyle(.teal)
                            StressedRussianText(rel.stressed)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text(rel.meaningZh).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption2.bold()).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                    if idx < rels.count - 1 { Divider() }
                }
            }
        }
    }

    @ViewBuilder
    private var explanationCard: some View {
        if !effectiveExplanationLines.isEmpty {
            sectionCard(id: "explain", icon: "lightbulb.fill", tint: .yellow, title: ru ? "Структурный разбор" : "用法与记忆要点") {
                ForEach(effectiveExplanationLines, id: \.self) { line in
                    HStack(alignment: .top, spacing: 8) {
                        Circle()
                            .fill(Color("PangyiAccent"))
                            .frame(width: 5, height: 5)
                            .padding(.top, 7)
                        Text(line).font(.subheadline).lineSpacing(2)
                    }
                }
                Text(ru ? "На основе проверенных локальных данных словаря." : "基于本地核验结构化词典生成，零网络延迟。")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 2)
            }
        }
    }

    private var externalLinksCard: some View {
        sectionCard(id: "external", icon: "safari.fill", tint: .secondary, title: ru ? "Внешние словари" : "外部权威词典") {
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
                        .padding(.vertical, 2)
                    }
                }
            }
        }
    }

    private func sectionCard<Content: View>(
        id: String,
        icon: String,
        tint: Color,
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
            }
            content()
        }
        .id(id)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.045), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.025), radius: 6, y: 2)
    }
}

private extension View {
    func homePanel(dark: Bool) -> some View {
        padding(16)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(Color.primary.opacity(dark ? 0.12 : 0.045), lineWidth: 1)
            )
            .shadow(color: .black.opacity(dark ? 0.18 : 0.035), radius: 8, y: 3)
    }
}

// MARK: - 6-Card Quick Lookup Dock & Native Sheets

private struct QuickLookupSafariDestination: Identifiable {
    let id = UUID()
    let title: String
    let url: URL
}

private struct QuickLookupSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let vc = SFSafariViewController(url: url)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

private extension QuickLookupPalette {
    var gradientColors: [Color] {
        switch self {
        case .amber:   return [Color(red: 0.99, green: 0.72, blue: 0.16), Color(red: 0.93, green: 0.45, blue: 0.10)]
        case .purple:  return [Color(red: 0.56, green: 0.32, blue: 0.96), Color(red: 0.37, green: 0.19, blue: 0.82)]
        case .crimson: return [Color(red: 0.88, green: 0.22, blue: 0.28), Color(red: 0.65, green: 0.11, blue: 0.18)]
        case .ocean:   return [Color(red: 0.10, green: 0.58, blue: 0.96), Color(red: 0.04, green: 0.42, blue: 0.78)]
        case .indigo:  return [Color(red: 0.16, green: 0.25, blue: 0.52), Color(red: 0.07, green: 0.14, blue: 0.34)]
        case .teal:    return [Color(red: 0.06, green: 0.70, blue: 0.68), Color(red: 0.03, green: 0.50, blue: 0.54)]
        case .emerald: return [Color(red: 0.12, green: 0.74, blue: 0.48), Color(red: 0.05, green: 0.54, blue: 0.34)]
        case .rose:    return [Color(red: 0.95, green: 0.30, blue: 0.48), Color(red: 0.76, green: 0.16, blue: 0.34)]
        }
    }

    var primaryTint: Color {
        gradientColors.first ?? .blue
    }
}

private struct QuickLookupDockBar: View {
    let tools: [QuickLookupTool]
    let ru: Bool
    let hasActiveWord: Bool
    let onTap: (QuickLookupTool) -> Void
    let onLongPressSettings: () -> Void
    @Environment(\.colorScheme) private var colorScheme

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 6)

    var body: some View {
        LazyVGrid(columns: columns, spacing: 7) {
            ForEach(tools) { tool in
                Button {
                    onTap(tool)
                } label: {
                    VStack(spacing: 5) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: tool.palette.gradientColors,
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 32, height: 32)
                                .shadow(color: tool.palette.primaryTint.opacity(colorScheme == .dark ? 0.30 : 0.22), radius: 4, y: 2)

                            if let mono = tool.monogram, !mono.isEmpty {
                                Text(mono)
                                    .font(.system(size: 16, weight: .heavy, design: .serif))
                                    .foregroundStyle(.white)
                            } else {
                                Image(systemName: tool.iconName)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }

                        Text(ru ? tool.titleRu : tool.titleZh)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.72)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .padding(.horizontal, 2)
                    .background(
                        colorScheme == .dark
                            ? Color(uiColor: .secondarySystemGroupedBackground)
                            : Color.white,
                        in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(
                                colorScheme == .dark
                                    ? Color.white.opacity(0.08)
                                    : Color.black.opacity(0.06),
                                lineWidth: 0.8
                            )
                    )
                    .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.04), radius: 3, y: 1.5)
                }
                .buttonStyle(.plain)
                .contextMenu {
                    Button {
                        onTap(tool)
                    } label: {
                        Label(
                            hasActiveWord ? (ru ? "Открыть для текущего слова" : "立即查询当前词") : (ru ? "Открыть" : "打开"),
                            systemImage: tool.iconName
                        )
                    }
                    Button {
                        onLongPressSettings()
                    } label: {
                        Label(ru ? "Настроить панель" : "自定义 6 格工具坞", systemImage: "slider.horizontal.3")
                    }
                }
                .accessibilityIdentifier("quickDock.\(tool.id)")
            }
        }
    }
}

private struct QuickLookupMnemonicSheet: View {
    let word: String
    let entry: Lexeme?
    let ru: Bool
    @ObservedObject var speech: SpeechPlayer
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var copied = false

    private var targetWord: String {
        if let e = entry {
            return (e.stress.flatMap { $0.isEmpty ? nil : $0 }) ?? e.lemma
        }
        return word
    }

    private var card: RussianMnemonicCard? {
        let clean = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        return RussianMnemonicEngine.analyze(word: clean, gloss: entry?.gloss)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let card {
                        // Hero word header
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                StressedRussianText(targetWord)
                                    .font(.system(size: 30, weight: .bold, design: .rounded))
                                Spacer()
                                Button {
                                    _ = speech.play(RussianTextProcessor.stripAcuteAccents(from: targetWord))
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.subheadline.weight(.bold))
                                        .padding(10)
                                        .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.plain)
                            }
                            if !card.gloss.isEmpty {
                                Text(card.gloss)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                            if !card.formulaSummary.isEmpty {
                                HStack(spacing: 6) {
                                    Image(systemName: "wand.and.stars")
                                        .font(.caption.weight(.bold))
                                    Text(card.formulaSummary)
                                        .font(.subheadline.weight(.bold))
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12), in: Capsule())
                                .foregroundStyle(.orange)
                            }
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        // Morpheme blocks
                        if !card.pieces.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Label(ru ? "Разбор по составу" : "构词拆解", systemImage: "puzzlepiece.extension.fill")
                                    .font(.headline)
                                    .foregroundStyle(.orange)

                                ForEach(card.pieces) { piece in
                                    HStack(spacing: 10) {
                                        Text(piece.text)
                                            .font(.subheadline.weight(.bold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 5)
                                            .background(pieceColor(piece.kind).opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            .foregroundStyle(pieceColor(piece.kind))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(piece.kind.label(ru: ru))
                                                .font(.caption2.weight(.bold))
                                                .foregroundStyle(.secondary)
                                            Text(piece.meaningZh)
                                                .font(.subheadline)
                                        }
                                        Spacer()
                                    }
                                    .padding(.vertical, 2)
                                }
                            }
                            .padding(16)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        }

                        // Memory hook
                        VStack(alignment: .leading, spacing: 8) {
                            Label(ru ? "Приём запоминания" : "核心记忆法", systemImage: "lightbulb.max.fill")
                                .font(.headline)
                                .foregroundStyle(.yellow)
                            Text(card.memoryHook)
                                .font(.subheadline)
                                .lineSpacing(4)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        // Grammar cue & practice
                        VStack(alignment: .leading, spacing: 10) {
                            Label(ru ? "Подсказка и практика" : "搭配与 30 秒速记", systemImage: "bolt.fill")
                                .font(.headline)
                                .foregroundStyle(.purple)
                            Text(card.grammarCue)
                                .font(.subheadline)
                                .lineSpacing(4)
                            Divider()
                            Text(card.practiceTip)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineSpacing(3)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        Button {
                            UIPasteboard.general.string = card.copyableSummary
                            withAnimation { copied = true }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                withAnimation { copied = false }
                            }
                        } label: {
                            Label(
                                copied ? (ru ? "Скопировано!" : "已复制记忆卡片") : (ru ? "Копировать заметку" : "一键复制记忆卡片"),
                                systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc"
                            )
                            .font(.subheadline.weight(.bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(copied ? Color.green : Color("PangyiAccent"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    } else {
                        ContentUnavailableView(
                            ru ? "Введите слово" : "先输入或点选一个俄语词",
                            systemImage: "lightbulb.max",
                            description: Text(ru ? "Мы разберём приставку, корень, суффикс и дадим совет для запоминания." : "输入任意俄语单词（如 прабабка、политический），立即离线生成词根拆解与助记口诀。")
                        )
                        .padding(.top, 40)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(ru ? "Мнемоника" : "AI 记忆法")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ru ? "Готово" : "完成") { dismiss() }
                }
            }
        }
    }

    private func pieceColor(_ kind: MorphemePiece.Kind) -> Color {
        switch kind {
        case .prefix: return .orange
        case .root:   return .blue
        case .suffix: return .purple
        case .ending: return .teal
        }
    }
}

private struct QuickLookupMorphologySheet: View {
    let word: String
    let entry: Lexeme?
    let ru: Bool
    @ObservedObject var speech: SpeechPlayer
    @Environment(\.dismiss) private var dismiss
    @State private var useCursiveStyle = false
    @State private var copiedTable = false

    private var effectiveEntry: Lexeme? {
        if let entry { return entry }
        let clean = word.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        return Lexeme(id: "adhoc-\(clean)", lemma: clean, stress: clean, gloss: "")
    }

    private var grammar: LexemeGrammar? {
        guard let e = effectiveEntry else { return nil }
        if let profile = ProDictionaryCatalog.profile(for: e), let g = profile.grammar {
            return g
        }
        return RussianMorphologySynthesizer.synthesize(for: e)?.grammar
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let e = effectiveEntry, let g = grammar {
                        headerCard(entry: e, grammar: g)
                        if let rows = g.nounCases, !rows.isEmpty {
                            nounTableCard(rows: rows)
                        }
                        if let forms = g.verbConjugation, !forms.isEmpty {
                            verbTableCard(forms: forms)
                        }
                        if let adjForms = g.adjectiveForms, !adjForms.isEmpty {
                            verbTableCard(forms: adjForms)
                        }
                        copyButton(entry: e, grammar: g)
                    } else {
                        ContentUnavailableView(
                            ru ? "Введите русское слово" : "先输入或点选一个俄语词",
                            systemImage: "tablecells",
                            description: Text(ru ? "Поддерживаются существительные, прилагательные и глаголы офлайн." : "输入任意俄语名词、形容词或动词，离线秒出完整六格/六人称表，点击即可朗读。")
                        )
                        .padding(.top, 40)
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(ru ? "Склонение и спряжение" : "变格与变位全表")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ru ? "Готово" : "完成") { dismiss() }
                }
            }
        }
    }

    private func headerCard(entry e: Lexeme, grammar g: LexemeGrammar) -> some View {
        let displayWord = (e.stress.flatMap { $0.isEmpty ? nil : $0 }) ?? e.lemma
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    StressedRussianText(displayWord)
                        .font(useCursiveStyle ? .system(size: 30, weight: .medium, design: .serif).italic() : .system(size: 28, weight: .bold, design: .rounded))
                    if !g.summaryTag.isEmpty {
                        Text(g.summaryTag)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.purple)
                    }
                }
                Spacer()
                Picker("", selection: $useCursiveStyle) {
                    Text(ru ? "Печат." : "印刷体").tag(false)
                    Text(ru ? "Курсив" : "手写体").tag(true)
                }
                .pickerStyle(.segmented)
                .frame(width: 136)
            }
            Text(ru ? "Нажмите на любую форму, чтобы прослушать произношение" : "点击下方任意变格/变位即可直接朗读发音")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func nounTableCard(rows: [LexemeCaseRow]) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(ru ? "Падеж" : "格").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(width: 96, alignment: .leading)
                Text(ru ? "Ед. ч." : "单数").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                Text(ru ? "Мн. ч." : "复数").font(.caption.weight(.bold)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.bottom, 8)
            Divider()
            ForEach(rows) { row in
                HStack(spacing: 6) {
                    Text(row.caseName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 96, alignment: .leading)
                    Button {
                        _ = speech.play(RussianTextProcessor.stripAcuteAccents(from: row.singular))
                    } label: {
                        StressedRussianText(row.singular)
                            .font(useCursiveStyle ? .subheadline.italic() : .subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    Button {
                        _ = speech.play(RussianTextProcessor.stripAcuteAccents(from: row.plural))
                    } label: {
                        StressedRussianText(row.plural)
                            .font(useCursiveStyle ? .subheadline.italic() : .subheadline)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 9)
                Divider()
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func verbTableCard(forms: [WordForm]) -> some View {
        VStack(spacing: 0) {
            ForEach(forms.indices, id: \.self) { i in
                Button {
                    _ = speech.play(RussianTextProcessor.stripAcuteAccents(from: forms[i].surface))
                } label: {
                    HStack {
                        Text(RussianMorphologySynthesizer.localizeFormLabel(forms[i].label))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        StressedRussianText(forms[i].surface)
                            .font(useCursiveStyle ? .body.italic() : .body.weight(.semibold))
                        Image(systemName: "speaker.wave.2")
                            .font(.caption2)
                            .foregroundStyle(Color("PangyiAccent").opacity(0.75))
                    }
                    .padding(.vertical, 9)
                }
                .buttonStyle(.plain)
                if i < forms.count - 1 { Divider() }
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func copyButton(entry e: Lexeme, grammar g: LexemeGrammar) -> some View {
        Button {
            var lines = ["【\(e.lemma)】\((g.summaryTag.isEmpty ? "变格变位" : g.summaryTag))"]
            if let rows = g.nounCases {
                lines += rows.map { "\($0.caseName)：单 \($0.singular) / 复 \($0.plural)" }
            }
            if let forms = g.verbConjugation {
                lines += forms.map { "\(RussianMorphologySynthesizer.localizeFormLabel($0.label))：\($0.surface)" }
            }
            if let adjForms = g.adjectiveForms {
                lines += adjForms.map { "\(RussianMorphologySynthesizer.localizeFormLabel($0.label))：\($0.surface)" }
            }
            UIPasteboard.general.string = lines.joined(separator: "\n")
            withAnimation { copiedTable = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                withAnimation { copiedTable = false }
            }
        } label: {
            Label(
                copiedTable ? (ru ? "Таблица скопирована" : "已复制完整变格/变位表") : (ru ? "Копировать таблицу" : "一键复制完整变格/变位表"),
                systemImage: copiedTable ? "checkmark.circle.fill" : "doc.on.doc"
            )
            .font(.subheadline.weight(.bold))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(copiedTable ? Color.green : Color.purple, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}

private struct QuickLookupEngineSettingsSheet: View {
    @Binding var tools: [QuickLookupTool]
    let ru: Bool
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var proManager: ProMembershipManager
    @EnvironmentObject private var accountSession: AccountSessionObservable

    @State private var customTitle = ""
    @State private var customTemplate = ""
    @State private var customPalette: QuickLookupPalette = .ocean
    @State private var customURLError: String?
    @State private var showingProPaywall = false
    @State private var confirmingReset = false

    private var activeCount: Int {
        tools.filter { $0.kind != .settings && $0.isEnabled }.count
    }

    private var customCount: Int {
        tools.filter { !$0.isBuiltIn && $0.kind != .settings }.count
    }

    private var canAddCustomEngine: Bool {
        proManager.entitlement.canAddCustomEngine(currentCustomCount: customCount)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    QuickLookupDockBar(
                        tools: QuickLookupEngineStore.dockTools(from: tools),
                        ru: ru,
                        hasActiveWord: true,
                        onTap: { _ in },
                        onLongPressSettings: {}
                    )
                    .padding(.vertical, 4)
                    .listRowInsets(EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10))
                } header: {
                    Text(ru ? "Предпросмотр 6 кнопок" : "实时预览（搜索框下方 6 格工具坞）")
                } footer: {
                    Text(ru ? "Отображаются первые 5 включённых инструментов + кнопка настроек (активно: \(activeCount))." : "按顺序展示前 5 个已启用引擎 + 固定「引擎设置」入口，共 6 格；当前已启用 \(activeCount) 个。")
                }

                Section(ru ? "Встроенные и сохранённые движки" : "查词引擎与排序（支持一键开关）") {
                    ForEach(tools.indices, id: \.self) { idx in
                        if tools[idx].kind != .settings {
                            let rowSubtitle = tools[idx].subtitle(ru: ru)
                            HStack(spacing: 12) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(LinearGradient(colors: tools[idx].palette.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .frame(width: 30, height: 30)
                                    if let mono = tools[idx].monogram, !mono.isEmpty {
                                        Text(mono).font(.system(size: 14, weight: .heavy, design: .serif)).foregroundStyle(.white)
                                    } else {
                                        Image(systemName: tools[idx].iconName).font(.caption.weight(.bold)).foregroundStyle(.white)
                                    }
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(ru ? tools[idx].titleRu : tools[idx].titleZh)
                                        .font(.subheadline.weight(.semibold))
                                    if !rowSubtitle.isEmpty {
                                        Text(rowSubtitle)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                                Toggle("", isOn: Binding(
                                    get: { tools[idx].isEnabled },
                                    set: { newVal in
                                        tools[idx].isEnabled = newVal
                                        QuickLookupEngineStore.save(tools)
                                    }
                                ))
                                .labelsHidden()
                            }
                        }
                    }
                    .onMove { from, to in
                        tools.move(fromOffsets: from, toOffset: to)
                        QuickLookupEngineStore.save(tools)
                    }
                    .onDelete { offsets in
                        let removable = offsets.filter { !tools[$0].isBuiltIn }
                        guard !removable.isEmpty else { return }
                        tools.remove(atOffsets: IndexSet(removable))
                        QuickLookupEngineStore.save(tools)
                    }
                }

                Section {
                    if canAddCustomEngine {
                        TextField(ru ? "Название (напр. OpenCorpora)" : "名称（如：OpenCorpora、百度翻译）", text: $customTitle)
                        TextField(ru ? "URL с {word}" : "网址模板（用 {word} 代表所查单词）", text: $customTemplate)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .keyboardType(.URL)
                            .onChange(of: customTemplate) { _, _ in
                                customURLError = nil
                            }
                        if let customURLError {
                            Text(customURLError)
                                .font(.caption)
                                .foregroundStyle(.red)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                ForEach(QuickLookupPalette.allCases, id: \.self) { pal in
                                    Button {
                                        customPalette = pal
                                    } label: {
                                        Circle()
                                            .fill(LinearGradient(colors: pal.gradientColors, startPoint: .topLeading, endPoint: .bottomTrailing))
                                            .frame(width: 26, height: 26)
                                            .overlay(
                                                Circle()
                                                    .stroke(Color.primary, lineWidth: customPalette == pal ? 2.5 : 0)
                                                    .padding(-2)
                                            )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        Button {
                            guard QuickLookupEngineStore.isValidCustomURLTemplate(customTemplate) else {
                                customURLError = ru
                                    ? "Введите корректный http/https URL (напр. opencorpora.org/dict.php?word={word})"
                                    : "请输入有效的 http/https 网址模板（如 opencorpora.org/dict.php?word={word}）"
                                return
                            }
                            customURLError = nil
                            let newTool = QuickLookupEngineStore.makeCustomWebTool(
                                title: customTitle,
                                urlTemplate: customTemplate,
                                palette: customPalette
                            )
                            tools.insert(newTool, at: 0)
                            QuickLookupEngineStore.save(tools)
                            customTitle = ""
                            customTemplate = ""
                        } label: {
                            Label(ru ? "Добавить и закрепить вверху" : "添加并置顶到 6 格工具坞", systemImage: "plus.circle.fill")
                                .font(.subheadline.weight(.semibold))
                        }
                        .disabled(customTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || customTemplate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(
                                ru ? "Лимит бесплатных движков (2/2)" : "免费版自定义引擎已达上限（2/2）",
                                systemImage: "crown.fill"
                            )
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.orange)
                            Text(
                                ru
                                    ? "Откройте Pangyi Pro для безлимитного добавления словарей и AI-сайтов."
                                    : "升级旁译 Pro 即可无上限添加自定义词典、语料库与 AI 助记网站。"
                            )
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            Button {
                                showingProPaywall = true
                            } label: {
                                Label(ru ? "Открыть Pangyi Pro" : "升级旁译 Pro 解锁无限引擎", systemImage: "sparkles")
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    HStack {
                        Text(ru ? "Добавить свой сайт" : "添加自定义查词网址")
                        Spacer()
                        Text(proManager.isPro ? (ru ? "Pro ∞" : "Pro 无限") : (ru ? "Бесплатно \(customCount)/2" : "免费 \(customCount)/2"))
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(proManager.isPro ? .orange : .secondary)
                    }
                } footer: {
                    Text(ru ? "Пример: https://ru.wiktionary.org/wiki/{word}" : "示例：https://ru.wiktionary.org/wiki/{word}（留空 {word} 时自动拼接在末尾）")
                }

                Section {
                    Button(role: .destructive) {
                        confirmingReset = true
                    } label: {
                        Label(ru ? "Сбросить по умолчанию" : "恢复默认 6 格配置", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle(ru ? "Настройка сайтов" : "查词引擎与网址设置")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(
                ru ? "Сбросить настройки панели поиска?" : "确认恢复默认 6 格配置？",
                isPresented: $confirmingReset,
                titleVisibility: .visible
            ) {
                Button(ru ? "Сбросить" : "确认恢复默认", role: .destructive) {
                    tools = QuickLookupEngineStore.reset()
                }
                Button(ru ? "Отмена" : "取消", role: .cancel) {}
            } message: {
                Text(
                    ru
                        ? "Все пользовательские сайты и порядок кнопок будут сброшены к стандартным."
                        : "将清空已添加的自定义查词网址，并恢复默认的 6 格工具坞排序。"
                )
            }
            .sheet(isPresented: $showingProPaywall) {
                PangyiProPaywallView(ru: ru)
                    .environmentObject(proManager)
                    .environmentObject(accountSession)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ru ? "Готово" : "完成") { dismiss() }
                }
            }
        }
    }
}
