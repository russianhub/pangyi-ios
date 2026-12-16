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
    @State private var isShowingQuiz = false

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
            if let dataset = session.dataset {
                Section {
                    Button {
                        isShowingQuiz = true
                    } label: {
                        Label(ru ? "Мини-тест по корням (6 вопросов)" : "同根词小测（6 题 · 错题可重练）", systemImage: "checkmark.circle.badge.questionmark")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(dataset.rootFamilies.count < 2)
                    .accessibilityIdentifier("roots.startQuiz")
                }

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
        .sheet(isPresented: $isShowingQuiz) {
            WordRootsQuizSheet(
                ru: ru,
                families: session.dataset?.rootFamilies ?? []
            )
        }
        .onAppear { session.loadIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}

private struct WordRootsQuizSheet: View {
    let ru: Bool
    let families: [WordRootFamily]

    @Environment(\.dismiss) private var dismiss
    @State private var questions: [WordRootQuizQuestion] = []
    @State private var index = 0
    @State private var pickedIndex: Int? = nil
    @State private var wrongQuestions: [WordRootQuizQuestion] = []
    @State private var score = 0
    @State private var finished = false

    var body: some View {
        NavigationStack {
            List {
                if finished {
                    Section {
                        Text(ru ? "Итог: \(score) / \(questions.count)" : "本轮小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        if !wrongQuestions.isEmpty {
                            Button(ru ? "Повторить ошибки (\(wrongQuestions.count))" : "重练答错的题（\(wrongQuestions.count) 题）") {
                                questions = wrongQuestions
                                wrongQuestions = []
                                index = 0
                                pickedIndex = nil
                                score = 0
                                finished = false
                            }
                            .buttonStyle(.borderedProminent)
                        } else {
                            Label(ru ? "Отлично! Все ответы верны." : "全部答对！", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        }
                        Button(ru ? "Начать заново" : "重新开始 6 题") {
                            resetAll()
                        }
                        .buttonStyle(.bordered)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1) / \(questions.count) 题") {
                        Text(ru ? "Выберите однокоренное слово к корню «\(q.root)» (\(q.rootMeaningRu)):" : "请选择与词根「\(q.root)」（\(q.rootMeaningZh)）对应的同根词：")
                            .font(.headline)

                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            let answered = pickedIndex != nil
                            let isPicked = pickedIndex == optIdx
                            let isRight = optIdx == q.correctIndex
                            Button {
                                guard pickedIndex == nil else { return }
                                pickedIndex = optIdx
                                if isRight {
                                    score += 1
                                } else if !wrongQuestions.contains(where: { $0.id == q.id }) {
                                    wrongQuestions.append(q)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                                        .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                                    Text(opt).foregroundStyle(.primary)
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }

                        if let picked = pickedIndex {
                            Text(q.explanationZh)
                                .font(.footnote)
                                .foregroundStyle(picked == q.correctIndex ? .green : .orange)
                            Button(index + 1 < questions.count ? (ru ? "Дальше" : "下一题") : (ru ? "Завершить" : "查看结果")) {
                                if index + 1 < questions.count {
                                    index += 1
                                    pickedIndex = nil
                                } else {
                                    finished = true
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle(ru ? "Тест по однокоренным" : "同根词小测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .onAppear {
                if questions.isEmpty { resetAll() }
            }
        }
    }

    private func resetAll() {
        questions = WordRootQuizBuilder.buildQuestions(from: families, limit: 6)
        wrongQuestions = []
        index = 0
        pickedIndex = nil
        score = 0
        finished = false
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
    @State private var selectedSenses: [String: String] = ContextDisambiguationStore.loadAll()
    @State private var showingStressPairQuiz = false

    var body: some View {
        List {
            Section {
                Text(ru ? "Омографы вроде «замок» сохраняются в избранное раздельно по значениям (за́мок ≠ замо́к)." : "同形异音词（如 замок：за\u{0301}мок 城堡 vs замо\u{0301}к 锁）按独立义项收藏，绝不合并为同一词条。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if let groups = session.dataset?.homographs, !groups.isEmpty {
                    Button {
                        showingStressPairQuiz = true
                    } label: {
                        Label(ru ? "Тест: минимальные пары ударения (6)" : "重音最小对立小测（6 题 · 含 замок 两义项）", systemImage: "waveform.path.ecg")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("context.stressPairQuiz")
                }
            }

            if let groups = session.dataset?.homographs {
                ForEach(groups) { group in
                    Section(group.baseWord) {
                        ForEach(group.senses) { sense in
                            let item = sense.makeFavoriteStudyItem(baseWord: group.baseWord)
                            let isFav = store.contains(id: item.id)
                            let isPicked = selectedSenses[group.id] == sense.id
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Button {
                                        selectedSenses[group.id] = sense.id
                                            ContextDisambiguationStore.save(groupID: group.id, senseID: sense.id)
                                        ContextDisambiguationStore.save(groupID: group.id, senseID: sense.id)
                                    } label: {
                                        Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(isPicked ? Color("PangyiAccent") : .secondary)
                                    }
                                    .buttonStyle(.borderless)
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
        .sheet(isPresented: $showingStressPairQuiz) {
            StressMinimalPairQuizSheet(ru: ru, homographs: session.dataset?.homographs ?? [])
        }
        .onAppear {
            selectedSenses = ContextDisambiguationStore.loadAll()
            session.loadIfNeeded(using: api)
        }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 3. accentMark (重音标注：自动标注重音并检测 замок 等同形歧义)

struct AccentMarkView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: LexiconExtensionsSession

    @State private var inputText = AccentAnnotatorDraftStore.load() ?? "На столе стоит горячий чай. Старинный замок, а дверной замок сломан. Сколько стоит словарь?"
    @State private var selectedSenses: [String: String] = ContextDisambiguationStore.loadAll()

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
        .onAppear {
            selectedSenses = ContextDisambiguationStore.loadAll()
            session.loadIfNeeded(using: api)
        }
        .onChange(of: inputText) { _, newValue in
            if newValue.count > AccentAnnotatorDraftStore.maxLength {
                inputText = String(newValue.prefix(AccentAnnotatorDraftStore.maxLength))
            }
            AccentAnnotatorDraftStore.save(inputText)
        }
    }
}


private struct StressMinimalPairQuizSheet: View {
    let ru: Bool
    let homographs: [HomographGroup]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [StressMinimalPairQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = StressMinimalPairWrongStore.load()

    var body: some View {
        NavigationStack {
            List {
                if !savedWrongIDs.isEmpty && !finished {
                    Section {
                        Toggle(ru ? "Только прошлые ошибки (\(savedWrongIDs.count))" : "只练错题（\(savedWrongIDs.count) 题）", isOn: $wrongOnly)
                            .onChange(of: wrongOnly) { _, _ in reloadQuestions() }
                    }
                }
                if finished {
                    Section {
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "重音最小对立完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? "Выберите правильное ударение для «\(q.meaningZh)»:" : "表示中文意思「\(q.meaningZh)」时，请选出正确的重音词形：")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            let answered = picked != nil
                            let isRight = optIdx == q.correctIndex
                            let isPicked = picked == optIdx
                            Button {
                                guard picked == nil else { return }
                                picked = optIdx
                                if isRight {
                                    score += 1
                                    savedWrongIDs = StressMinimalPairWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = StressMinimalPairWrongStore.recordWrong(questionID: q.id)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                                        .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                                    Text(opt).font(.title3.weight(.semibold)).foregroundStyle(.primary)
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                        if picked != nil {
                            Text(q.explanationZh).font(.footnote).foregroundStyle(.secondary)
                            Button(index + 1 < questions.count ? (ru ? "Дальше" : "下一题") : (ru ? "Завершить" : "查看结果")) {
                                if index + 1 < questions.count {
                                    index += 1
                                    picked = nil
                                } else {
                                    finished = true
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle(ru ? "Пары ударений" : "重音最小对立")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .onAppear { reloadQuestions() }
        }
    }

    private func reloadQuestions() {
        let all = StressMinimalPairQuizBuilder.buildQuestions(from: homographs, limit: 6)
        savedWrongIDs = StressMinimalPairWrongStore.load()
        if wrongOnly && !savedWrongIDs.isEmpty {
            let set = Set(savedWrongIDs)
            let sub = all.filter { set.contains($0.id) }
            questions = sub.isEmpty ? all : sub
        } else {
            questions = all
        }
        index = 0
        picked = nil
        score = 0
        finished = false
    }
}
