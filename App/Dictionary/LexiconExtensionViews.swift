import SwiftUI
import PangyiCore

@MainActor
final class LexiconExtensionsSession: ObservableObject {
    @Published var dataset: LexiconExtensionDataset?
    @Published var isLoading = false
    @Published var loadError: ServiceError?

    private var loadTask: Task<Void, Never>?

    func loadIfNeeded(using api: APIClient) {
        guard dataset == nil, !isLoading else { return }
        reload(using: api)
    }

    func reload(using api: APIClient) {
        loadTask?.cancel()
        isLoading = true
        loadError = nil
        loadTask = Task { [weak self] in
            defer { self?.isLoading = false }
            do {
                let loaded = try await api.lexiconExtensions()
                guard !Task.isCancelled else { return }
                self?.dataset = loaded
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.loadError = err
            } catch {
                self?.loadError = .unavailable
            }
        }
    }
}

// MARK: - 1. roots (同根词)

struct WordRootsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: LexiconExtensionsSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var favVersion = 0
    @State private var searchText = ""

    private var filteredFamilies: [WordRootFamily] {
        guard let families = session.dataset?.rootFamilies else { return [] }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return families }
        return families.filter { family in
            family.root.lowercased().contains(query)
                || family.meaningZh.lowercased().contains(query)
                || family.meaningRu.lowercased().contains(query)
                || family.members.contains {
                    $0.word.lowercased().contains(query)
                        || $0.zh.lowercased().contains(query)
                }
        }
    }

    var body: some View {
        let _ = favVersion
        List {
            if session.dataset != nil {
                if filteredFamilies.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    ForEach(filteredFamilies) { family in
                        Section("\(family.root) · \(ru ? family.meaningRu : family.meaningZh)") {
                            ForEach(family.members) { m in
                                let favID = "word:root:\(m.id)"
                                let isFav = store.contains(id: favID)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(m.stressed).font(.headline)
                                        Text("\(m.pos) · \(m.zh)").font(.subheadline).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        _ = speech.speakRussian(m.word, lineID: m.id, ru: ru)
                                    } label: {
                                        Image(systemName: "speaker.wave.2")
                                    }
                                    .buttonStyle(.borderless)
                                    Button {
                                        if isFav {
                                            store.removeItems(ids: [favID])
                                        } else {
                                            store.upsertFavorite(StudyItem(
                                                id: favID,
                                                kind: .word,
                                                russianText: m.word,
                                                stressedText: m.stressed,
                                                lemma: m.word,
                                                chineseMeaning: m.zh,
                                                contextSentence: family.root
                                            ))
                                        }
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: isFav ? "star.fill" : "star")
                                            .foregroundStyle(isFav ? .orange : .secondary)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else {
                Button(ru ? "Загрузить однокоренные слова" : "加载同根词家族") {
                    session.reload(using: api)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .searchable(text: $searchText, prompt: ru ? "Поиск корня или слова" : "搜词根、俄语词或释义")
        .navigationTitle(ru ? "Однокоренные слова" : "同根词")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.roots")
        .onAppear { session.loadIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 2. context (语境辨义：按义项独立收藏，不合并同形异音词)

struct ContextDisambiguationView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: LexiconExtensionsSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var favVersion = 0

    var body: some View {
        List {
            Section {
                Text(ru ? "Омографы вроде «замок» сохраняются в избранное раздельно по значениям (за́мок ≠ замо́к)." : "同形异音词（如 замок：за\u{0301}мок 城堡 vs замо\u{0301}к 锁）按独立义项收藏，绝不合并为同一词条。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if let groups = session.dataset?.homographs {
                ForEach(groups) { group in
                    Section(group.baseWord) {
                        ForEach(group.senses) { sense in
                            let item = sense.makeFavoriteStudyItem(baseWord: group.baseWord)
                            let isFav = store.contains(id: item.id)
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(sense.stressed).font(.title3.bold())
                                    Text(ru ? sense.meaningRu : sense.meaningZh)
                                        .font(.subheadline)
                                        .foregroundStyle(Color("PangyiAccent"))
                                    Spacer()
                                    Button {
                                        _ = speech.speakRussian(sense.exampleRu, lineID: sense.id, ru: ru)
                                    } label: {
                                        Image(systemName: "speaker.wave.2")
                                    }
                                    .buttonStyle(.borderless)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: isFav ? "star.fill" : "star")
                                            .foregroundStyle(isFav ? .orange : .secondary)
                                    }
                                    .buttonStyle(.borderless)
                                }
                                Text(sense.exampleRu).font(.body)
                                Text(sense.exampleZh).font(.footnote).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else {
                Button(ru ? "Загрузить примеры" : "加载语境辨义示例") {
                    session.reload(using: api)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Значение в контексте" : "语境辨义")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.context")
        .onAppear { session.loadIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 3. accentMark (重音标注：自动标注重音并检测 замок 等同形歧义)

struct AccentMarkView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: LexiconExtensionsSession

    @State private var inputText = "На столе стоит горячий чай. Старинный замок, а дверной замок сломан. Сколько стоит словарь?"
    @State private var selectedSenses: [String: String] = [:]

    var body: some View {
        let result = session.dataset.map { AccentAnnotator.annotate(text: inputText, dataset: $0, selectedSenses: selectedSenses) }

        List {
            Section(ru ? "Введите русский абзац" : "输入俄语段落") {
                TextField(ru ? "Текст без ударений…" : "输入待标注重音的俄语文本…", text: $inputText, axis: .vertical)
                    .lineLimit(3...6)
            }

            if let result {
                Section(ru ? "Текст с ударениями (U+0301)" : "重音标注结果（U+0301）") {
                    Text(result.annotatedText)
                        .font(.body)
                        .textSelection(.enabled)
                }

                if !result.ambiguousWords.isEmpty {
                    Section(ru ? "Обнаружены омографы — уточните значение" : "检测到重音歧义词，请结合语境选择") {
                        ForEach(result.ambiguousWords) { group in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(group.baseWord).font(.headline)
                                HStack(spacing: 8) {
                                    ForEach(group.senses) { sense in
                                        let active = selectedSenses[group.id] == sense.id
                                        Button("\(sense.stressed) (\(sense.meaningZh))") {
                                            selectedSenses[group.id] = sense.id
                                        }
                                        .font(.caption)
                                        .buttonStyle(.bordered)
                                        .tint(active ? Color("PangyiAccent") : .secondary)
                                    }
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else {
                Button(ru ? "Загрузить словарь ударений" : "加载重音标注词表") {
                    session.reload(using: api)
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .navigationTitle(ru ? "Расстановка ударений" : "重音标注")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.accentMark")
        .onAppear { session.loadIfNeeded(using: api) }
    }
}
