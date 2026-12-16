import SwiftUI
import PhotosUI
import Vision
import UIKit
import PangyiCore

@MainActor
final class ExamsSession: ObservableObject {
    @Published var course: ExamCourse?
    @Published var grammarLessons: [GrammarLesson] = []
    @Published var morphologyParadigms: [MorphologyParadigm] = []
    @Published var isLoading = false
    @Published var loadError: ServiceError?
    @Published var mistakes: [ExamMistakeRecord] = []

    private let mistakesKey = "pangyi.exam.mistakes.v1"
    private var loadTask: Task<Void, Never>?

    init() {
        loadLocalMistakes()
    }

    func loadIfNeeded(using api: APIClient) {
        guard course == nil, !isLoading else { return }
        reload(using: api)
    }

    func reload(using api: APIClient) {
        loadTask?.cancel()
        isLoading = true
        loadError = nil
        loadTask = Task { [weak self] in
            defer { self?.isLoading = false }
            do {
                let loaded = try await api.exams()
                guard !Task.isCancelled else { return }
                self?.course = loaded
                if let g = try? await api.grammar(), !Task.isCancelled {
                    self?.grammarLessons = g.lessons
                }
                if let m = try? await api.morphology(), !Task.isCancelled {
                    self?.morphologyParadigms = m.paradigms
                }
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.loadError = err
            } catch {
                self?.loadError = .unavailable
            }
        }
    }

    func cancelLoad() {
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
    }

    func recordAnswer(questionID: String, isCorrect: Bool) {
        if isCorrect {
            return
        }
        if let idx = mistakes.firstIndex(where: { $0.questionID == questionID }) {
            mistakes[idx].wrongCount += 1
            mistakes[idx].lastWrongAt = Date()
        } else {
            mistakes.insert(ExamMistakeRecord(questionID: questionID), at: 0)
        }
        persistLocalMistakes()
    }

    func markMistakeMastered(questionID: String) {
        mistakes.removeAll { $0.questionID == questionID }
        persistLocalMistakes()
    }

    func mistakeQuestions() -> [ExamQuestion] {
        guard let all = course?.questions else { return [] }
        let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
        return mistakes.compactMap { byID[$0.questionID] }
    }

    private func loadLocalMistakes() {
        guard let data = UserDefaults.standard.data(forKey: mistakesKey),
              let decoded = try? JSONDecoder().decode([ExamMistakeRecord].self, from: data) else { return }
        mistakes = decoded
    }

    private func persistLocalMistakes() {
        if let data = try? JSONEncoder().encode(mistakes) {
            UserDefaults.standard.set(data, forKey: mistakesKey)
        }
    }
}

// MARK: - Shared Question Runner

private struct ExamQuestionCard: View {
    let question: ExamQuestion
    let ru: Bool
    let selectedIndex: Int?
    let onSpeak: ((String) -> Void)?
    let onSelect: (Int) -> Void

    init(
        question: ExamQuestion,
        ru: Bool,
        selectedIndex: Int?,
        onSpeak: ((String) -> Void)? = nil,
        onSelect: @escaping (Int) -> Void
    ) {
        self.question = question
        self.ru = ru
        self.selectedIndex = selectedIndex
        self.onSpeak = onSpeak
        self.onSelect = onSelect
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(question.examType)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                    .foregroundStyle(Color("PangyiAccent"))
                Text(question.topicLabel(ru: ru))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(question.year))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top, spacing: 8) {
                Text(question.promptRu).font(.headline)
                Spacer(minLength: 4)
                if let onSpeak {
                    Button {
                        onSpeak(question.promptRu.replacingOccurrences(of: "___", with: " "))
                    } label: {
                        Image(systemName: "speaker.wave.2")
                            .font(.subheadline)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(ru ? "Озвучить задание" : "朗读题干")
                }
            }
            Text(question.promptZh).font(.subheadline).foregroundStyle(.secondary)

            ForEach(Array(question.options.enumerated()), id: \.offset) { idx, option in
                let answered = selectedIndex != nil
                let isPicked = selectedIndex == idx
                let isRight = idx == question.correctIndex
                Button {
                    onSelect(idx)
                } label: {
                    HStack {
                        Image(systemName: icon(answered: answered, isPicked: isPicked, isRight: isRight))
                            .foregroundStyle(color(answered: answered, isPicked: isPicked, isRight: isRight))
                        Text(option)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isPicked ? Color("PangyiAccent").opacity(0.12) : Color.secondary.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
            }

            if let selectedIndex {
                let right = selectedIndex == question.correctIndex
                Text((right ? (ru ? "Верно! " : "回答正确！") : (ru ? "Ошибка. " : "回答有误，已加入本机错题本：")) + question.explanation(ru: ru))
                    .font(.footnote)
                    .foregroundStyle(right ? .green : .orange)
            }
        }
        .padding(.vertical, 4)
    }

    private func icon(answered: Bool, isPicked: Bool, isRight: Bool) -> String {
        guard answered else { return "circle" }
        if isRight { return "checkmark.circle.fill" }
        if isPicked { return "xmark.circle.fill" }
        return "circle"
    }

    private func color(answered: Bool, isPicked: Bool, isRight: Bool) -> Color {
        guard answered else { return .secondary }
        if isRight { return .green }
        if isPicked { return .red }
        return .secondary
    }
}

// MARK: - 1. mock (模拟考试)

struct MockExamView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedExamType = "专四"
    @State private var answers: [String: Int] = [:]
    @State private var timedMode = false
    @State private var remainingSeconds: Int = MockExamTimerStore.load() ?? 1800
    @State private var sessionStart = Date()
    @State private var showingSubmitSheet = false
    @State private var submittedElapsed = "00:00"
    @State private var savedMistakesConfirmed = false

    private let examTypes = ["专四", "专八", "等级考试"]

    private var filteredQuestions: [ExamQuestion] {
        (session.course?.questions ?? []).filter { $0.examType == selectedExamType }
    }

    private var correctCount: Int {
        filteredQuestions.filter { answers[$0.id] == $0.correctIndex }.count
    }

    private var answeredCount: Int {
        filteredQuestions.filter { answers[$0.id] != nil }.count
    }

    private func formattedElapsed(now: Date) -> String {
        let total = max(0, Int(now.timeIntervalSince(sessionStart)))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    var body: some View {
        let totalCount = session.course?.questions.count ?? 36
        List {
            Section {
                Text(ru ? "Авторский пример Pangyi: \(totalCount) оригинальных заданий по форматам ТР-4, ТР-8 и ТРКИ." : "旁译原创示例：覆盖专四、专八、等级考试题型名称的 \(totalCount) 道原创模拟题，答错自动进入本机错题回练。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker(ru ? "Экзамен" : "考试类型", selection: $selectedExamType) {
                    ForEach(examTypes, id: \.self) { t in
                        Text(t).tag(t)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedExamType) { _, _ in
                    answers.removeAll()
                    sessionStart = Date()
                }

                Toggle(ru ? "Таймер экзамена" : "开启模拟计时", isOn: $timedMode)
                    .font(.subheadline)
                    .onChange(of: timedMode) { _, active in
                        if active { sessionStart = Date() }
                    }

                if timedMode {
                    TimelineView(.periodic(from: sessionStart, by: 1)) { context in
                        HStack {
                            Label(ru ? "Время: \(formattedElapsed(now: context.date))" : "已用时：\(formattedElapsed(now: context.date))", systemImage: "timer")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.orange)
                            Spacer()
                            Text(ru ? "Отвечено: \(answeredCount)/\(filteredQuestions.count)" : "已答 \(answeredCount)/\(filteredQuestions.count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                if !filteredQuestions.isEmpty {
                    let rate = answeredCount > 0 ? Int((Double(correctCount) / Double(answeredCount)) * 100) : 0
                    HStack {
                        Text(ru ? "Результат: \(correctCount)/\(filteredQuestions.count) (\(rate)%)" : "当前得分：\(correctCount) / \(filteredQuestions.count)（正确率 \(rate)%）")
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button(ru ? "Сбросить" : "重新作答") {
                            answers.removeAll()
                            sessionStart = Date()
                            savedMistakesConfirmed = false
                        }
                        .font(.caption)
                    }
                    Button {
                        submittedElapsed = formattedElapsed(now: Date())
                        savedMistakesConfirmed = false
                        MockExamDraftStore.clear()
                        MockExamTimerStore.clear()
                        remainingSeconds = 1800
                        showingSubmitSheet = true
                    } label: {
                        Label(ru ? "Сдать работу и посмотреть итоги" : "交卷并查看错题汇总", systemImage: "checkmark.seal.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(answeredCount == 0)
                    .accessibilityIdentifier("mock.submitExam")
                }
            }

            if session.isLoading && session.course == nil {
                Section {
                    HStack {
                        ProgressView()
                        Text(ru ? "Загружаем задания…" : "正在加载题库…")
                        Spacer()
                        Button(ru ? "Отмена" : "取消") { session.cancelLoad() }
                    }
                }
            } else if session.loadError != nil && session.course == nil {
                Section {
                    Button(ru ? "Повторить" : "重新加载") { session.reload(using: api) }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                ForEach(filteredQuestions) { q in
                    Section {
                        ExamQuestionCard(
                            question: q,
                            ru: ru,
                            selectedIndex: answers[q.id],
                            onSpeak: { _ = speech.speakRussian($0, lineID: q.id, ru: ru) }
                        ) { idx in
                            answers[q.id] = idx
                            session.recordAnswer(questionID: q.id, isCorrect: idx == q.correctIndex)
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Пробные экзамены" : "模拟考试")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.mock")
        .onChange(of: answers) { _, newAnswers in
            MockExamDraftStore.save(newAnswers)
        }
        .onChange(of: remainingSeconds) { _, secs in
            if secs <= 0 {
                answers.removeAll()
                MockExamDraftStore.clear()
                MockExamTimerStore.clear()
            } else {
                MockExamTimerStore.save(seconds: secs)
            }
        }
        .onDisappear {
            if timedMode && remainingSeconds > 0 {
                MockExamTimerStore.save(seconds: remainingSeconds)
            }
        }
        .sheet(isPresented: $showingSubmitSheet) {
            let wrongList = filteredQuestions.filter { q in
                guard let picked = answers[q.id] else { return false }
                return picked != q.correctIndex
            }
            NavigationStack {
                List {
                    Section(ru ? "Итоги экзамена" : "交卷成绩单") {
                        LabeledContent(ru ? "Верно" : "答对题数", value: "\(correctCount) / \(filteredQuestions.count)")
                        LabeledContent(ru ? "Время" : "本次用时", value: submittedElapsed)
                        LabeledContent(ru ? "Ошибок" : "错题数量", value: "\(wrongList.count)")
                    }
                    if !wrongList.isEmpty {
                        Section {
                            Button {
                                for q in wrongList {
                                    session.recordAnswer(questionID: q.id, isCorrect: false)
                                }
                                savedMistakesConfirmed = true
                            } label: {
                                Label(
                                    savedMistakesConfirmed
                                        ? (ru ? "Ошибки сохранены в тетрадь" : "已一键记入错题本")
                                        : (ru ? "Добавить ошибки в тетрадь (\(wrongList.count))" : "一键将 \(wrongList.count) 道错题记入错题本"),
                                    systemImage: savedMistakesConfirmed ? "checkmark.circle.fill" : "tray.and.arrow.down.fill"
                                )
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        Section(ru ? "Список ошибок" : "错题列表") {
                            ForEach(wrongList) { q in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(q.promptRu).font(.subheadline.weight(.semibold))
                                    Text((ru ? "Верный ответ: " : "正确答案：") + q.options[q.correctIndex])
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(.green)
                                    Text(ru ? q.explanationRu : q.explanationZh)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
                .navigationTitle(ru ? "Результаты" : "模拟考试交卷页")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(ru ? "Готово" : "关闭") { showingSubmitSheet = false }
                    }
                }
            }
        }
        .onAppear { session.loadIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 2. pastPapers (历年试题 - 原创模拟卷示例)

struct PastPapersView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession

    @State private var selectedYear: Int? = PastPapersFilterStore.loadYear()
    @State private var selectedExamType: String? = PastPapersFilterStore.loadExamType()
    @State private var answers: [String: Int] = [:]

    private let examTypes = ["专四", "专八", "等级考试"]

    private var years: [Int] {
        Array(Set((session.course?.questions ?? []).map(\.year))).sorted(by: >)
    }

    private var filtered: [ExamQuestion] {
        let all = session.course?.questions ?? []
        return all.filter { q in
            if let selectedYear, q.year != selectedYear { return false }
            if let selectedExamType, q.examType != selectedExamType { return false }
            return true
        }
    }

    var body: some View {
        List {
            Section {
                Text(ru ? "Авторские примерные варианты Pangyi по годам (без копирования защищённых материалов)." : "旁译原创示例模拟卷：按年份与题型浏览原创试题，不含受版权保护的真题原卷。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        yearChip(nil, title: ru ? "Все годы" : "全部年份")
                        ForEach(years, id: \.self) { yr in
                            yearChip(yr, title: "\(yr)")
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        examTypeChip(nil, title: ru ? "Все типы" : "全部题型")
                        ForEach(examTypes, id: \.self) { t in
                            examTypeChip(t, title: t)
                        }
                    }
                }
            }

            ForEach(filtered) { q in
                Section(q.paperLabel(ru: ru)) {
                    ExamQuestionCard(question: q, ru: ru, selectedIndex: answers[q.id]) { idx in
                        answers[q.id] = idx
                        session.recordAnswer(questionID: q.id, isCorrect: idx == q.correctIndex)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Задания по годам" : "历年试题")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.pastPapers")
        .onAppear { session.loadIfNeeded(using: api) }
    }

    private func yearChip(_ year: Int?, title: String) -> some View {
        let active = selectedYear == year
        return Button {
            selectedYear = year
            PastPapersFilterStore.saveYear(year)
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12)))
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func examTypeChip(_ examType: String?, title: String) -> some View {
        let active = selectedExamType == examType
        return Button {
            selectedExamType = examType
            PastPapersFilterStore.saveExamType(examType)
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12)))
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 3. topics (语法专项)

struct GrammarTopicsExamView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession

    @State private var selectedTopic: String? = GrammarTopicsFilterStore.load()
    @State private var answers: [String: Int] = [:]

    private var topicList: [(id: String, label: String)] {
        var seen = Set<String>()
        var res: [(String, String)] = []
        for q in session.course?.questions ?? [] where seen.insert(q.topic).inserted {
            res.append((q.topic, q.topicLabel(ru: ru)))
        }
        return res
    }

    private var filtered: [ExamQuestion] {
        let all = session.course?.questions ?? []
        guard let selectedTopic else { return all }
        return all.filter { $0.topic == selectedTopic }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        topicChip(nil, title: ru ? "Все темы" : "全部专项")
                        ForEach(topicList, id: \.id) { t in
                            topicChip(t.id, title: t.label)
                        }
                    }
                }
            }

            if filtered.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label(ru ? "Заданий по этой теме нет" : "当前专项暂无匹配试题", systemImage: "line.3.horizontal.decrease.circle")
                    } description: {
                        Text(ru ? "Выберите другую грамматическую тему выше или дождитесь загрузки локального банка заданий." : "当前筛选条件下暂无试题，请切换上方其他语法专项，或检查题库是否已加载。")
                    }
                }
            } else {
                ForEach(filtered) { q in
                    Section {
                        ExamQuestionCard(question: q, ru: ru, selectedIndex: answers[q.id]) { idx in
                            answers[q.id] = idx
                            session.recordAnswer(questionID: q.id, isCorrect: idx == q.correctIndex)
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Грамматика по темам" : "语法专项")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.topics")
        .onChange(of: selectedTopic) { _, newTopic in
            GrammarTopicsFilterStore.save(newTopic)
        }
        .onAppear { session.loadIfNeeded(using: api) }
    }

    private func topicChip(_ topic: String?, title: String) -> some View {
        let active = selectedTopic == topic
        return Button {
            selectedTopic = topic
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12)))
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 4. mistakes (错题回练：只收本机答错的题)

struct MistakesReviewView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession
    var grammarSession: GrammarSession? = nil
    var store: StudyRepository? = nil

    private func matchedGrammarLesson(for q: ExamQuestion) -> GrammarLesson? {
        let queries = [q.topicZh, q.topicRu] + q.keywords
        for query in queries {
            let hits = LocalKnowledgeIndexer.search(
                query: query,
                grammar: session.grammarLessons,
                paradigms: [],
                exams: [],
                ru: ru
            )
            if let hit = hits.first(where: { $0.kind == .grammar }),
               let lesson = session.grammarLessons.first(where: { $0.id == hit.targetID }) {
                return lesson
            }
        }
        return nil
    }

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var answers: [String: Int] = [:]
    @State private var selectedExamType = "ALL"
    @State private var todayOnly = false

    private let filterTypes = ["ALL", "专四", "专八", "等级考试"]

    private func wrongCount(for questionID: String) -> Int {
        session.mistakes.first(where: { $0.questionID == questionID })?.wrongCount ?? 1
    }

    var body: some View {
        let todayKey = StudyRecordsEngine.dayKey(for: Date())
        let todayIDs = Set(session.mistakes.filter { StudyRecordsEngine.dayKey(for: $0.lastWrongAt) == todayKey }.map(\.questionID))
        let allItems = session.mistakeQuestions()
        let byType = selectedExamType == "ALL" ? allItems : allItems.filter { $0.examType == selectedExamType }
        let items = todayOnly ? byType.filter { todayIDs.contains($0.id) } : byType
        List {
            Section {
                Text(ru ? "Сюда попадают только задания, в которых вы ошиблись на этом устройстве." : "本页仅收录您在本机模拟考试、历年试题或语法专项中答错的题目，答对后自动移出错题本。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                if !allItems.isEmpty {
                    Picker(ru ? "Фильтр" : "题型筛选", selection: $selectedExamType) {
                        ForEach(filterTypes, id: \.self) { t in
                            Text(t == "ALL" ? (ru ? "Все" : "全部") : t).tag(t)
                        }
                    }
                    .pickerStyle(.segmented)
                    Toggle(ru ? "Только ошибки за сегодня" : "只看今天答错（按本机日期）", isOn: $todayOnly)
                        .font(.subheadline)
                }
            }

            if items.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label(ru ? "Ошибок пока нет" : "暂无本机错题", systemImage: "checkmark.seal")
                    } description: {
                        Text(ru ? "Выполните задания в разделе «Пробные экзамены» — ошибки автоматически появятся здесь." : "完成模拟考试或专项练习后，答错的题目会自动收录于此。")
                    }
                }
            } else {
                ForEach(items) { q in
                    Section {
                        ExamQuestionCard(
                            question: q,
                            ru: ru,
                            selectedIndex: answers[q.id],
                            onSpeak: { _ = speech.speakRussian($0, lineID: q.id, ru: ru) }
                        ) { idx in
                            answers[q.id] = idx
                            if idx == q.correctIndex {
                                session.markMistakeMastered(questionID: q.id)
                            }
                        }
                        if let store, !q.promptRu.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            let favID = "exam:mistake:\(q.id)"
                            let saved = store.contains(id: favID)
                            Button {
                                store.upsertFavorite(StudyItem(
                                    id: favID,
                                    kind: .sentence,
                                    russianText: RussianTextProcessor.stripAcuteAccents(from: q.promptRu),
                                    stressedText: q.promptRu,
                                    chineseMeaning: q.promptZh.isEmpty ? q.explanationZh : q.promptZh
                                ))
                            } label: {
                                Label(saved ? (ru ? "Фраза сохранена" : "已收藏题干俄语") : (ru ? "В избранное (фраза)" : "收藏题干俄语"), systemImage: saved ? "star.fill" : "star")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                        if let grammarSession, let lesson = matchedGrammarLesson(for: q) {
                            NavigationLink {
                                GrammarCourseView(
                                    api: api,
                                    ru: ru,
                                    session: grammarSession,
                                    searchFirst: false,
                                    initialLessonID: lesson.id
                                )
                            } label: {
                                Label(
                                    ru ? "Открыть урок: \(lesson.titleRu)" : "查看对应语法课：\(lesson.titleZh)",
                                    systemImage: "book.pages"
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("PangyiAccent"))
                            }
                        }
                    } header: {
                        Text(ru ? "Ошибок: \(wrongCount(for: q.id))" : "累计答错 \(wrongCount(for: q.id)) 次")
                    }
                }
            }
        }
        .navigationTitle(ru ? "Работа над ошибками" : "错题回练")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.mistakes")
        .onAppear { session.loadIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 5. scanQuestion (拍照搜题：本机 Vision 识别 + 可手动改字 + 本地题库与语法课检索)

struct ScanQuestionView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession
    var store: StudyRepository? = nil

    @State private var selectedPhoto: PhotosPickerItem?
    @State private var recognizedText = ScanQuestionDraftStore.load()
    @State private var isRecognizing = false
    @State private var ocrError: String?
    @State private var savedIDs: Set<String> = []

    private var cleanedQuery: String {
        DocumentTextChunker.cleanupOCRText(recognizedText)
    }

    private var matchResult: ExamQuestionMatcher.MatchResult {
        ExamQuestionMatcher.search(
            query: cleanedQuery,
            questions: session.course?.questions ?? [],
            grammarLessons: session.grammarLessons
        )
    }

    private var knowledgeHits: [KnowledgeSearchHit] {
        LocalKnowledgeIndexer.search(
            query: cleanedQuery,
            grammar: session.grammarLessons,
            paradigms: session.morphologyParadigms,
            exams: session.course?.questions ?? [],
            ru: ru
        )
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Текст распознаётся только на устройстве (Apple Vision), фото не загружается. Если распознавание неточно, исправьте текст вручную." : "本机拍照搜题：仅在本机使用系统 Vision 识别所选图片文字（图片绝不上传），然后在本地题库与已有语法课中检索。识别有误可直接修改文字。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "viewfinder")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label(ru ? "Выбрать фото задания" : "从相册选取题目图片", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: selectedPhoto) { _, newItem in
                    guard let newItem else { return }
                    runOnDeviceOCR(item: newItem)
                }

                if isRecognizing {
                    HStack {
                        ProgressView()
                        Text(ru ? "Распознаём текст на устройстве…" : "正在本机识别图片文字…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if let ocrError {
                    Text(ocrError)
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section(ru ? "Текст задания (можно исправить)" : "识别出的题目文字（可手动修改）") {
                TextField(ru ? "Введите или исправьте фразу для поиска…" : "输入或修正俄语/中文关键词检索本题库与语法课…", text: $recognizedText, axis: .vertical)
                    .lineLimit(2...5)
                    .accessibilityIdentifier("scanQuestion.input")
            }

            if !matchResult.matchedQuestions.isEmpty {
                Section(ru ? "Похожие задания (\(matchResult.matchedQuestions.count))" : "匹配到的本地试题（\(matchResult.matchedQuestions.count)）") {
                    ForEach(matchResult.matchedQuestions.prefix(5)) { q in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top) {
                                Text(q.promptRu).font(.headline)
                                Spacer()
                                if let store {
                                    let itemID = "exam:\(q.id)"
                                    let isSaved = savedIDs.contains(q.id) || store.contains(id: itemID)
                                    Button {
                                        let item = StudyItem(
                                            id: itemID,
                                            kind: .sentence,
                                            russianText: RussianTextProcessor.stripAcuteAccents(from: q.promptRu),
                                            stressedText: q.promptRu,
                                            lemma: nil,
                                            chineseMeaning: q.promptZh,
                                            contextSentence: q.explanationZh
                                        )
                                        store.upsertFavorite(item)
                                        savedIDs.insert(q.id)
                                    } label: {
                                        Label(isSaved ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏"), systemImage: isSaved ? "bookmark.fill" : "bookmark")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            Text(q.explanation(ru: ru)).font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if !matchResult.matchedGrammarLessonIDs.isEmpty {
                let lessons = session.grammarLessons.filter { matchResult.matchedGrammarLessonIDs.contains($0.id) }
                Section(ru ? "Связанные уроки грамматики (\(lessons.count))" : "关联语法课知识点（\(lessons.count)）") {
                    ForEach(lessons.prefix(5)) { lesson in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ru ? lesson.titleRu : lesson.titleZh).font(.headline)
                            Text(ru ? lesson.ruleRu : lesson.ruleZh).font(.footnote).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if !knowledgeHits.isEmpty {
                Section(ru ? "Локальный индекс знаний (\(knowledgeHits.count))" : "本机知识库命中（\(knowledgeHits.count)）") {
                    ForEach(knowledgeHits.prefix(8)) { hit in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(hit.title).font(.subheadline.weight(.semibold))
                            Text(hit.subtitle).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } else if !cleanedQuery.isEmpty && matchResult.matchedQuestions.isEmpty && matchResult.matchedGrammarLessonIDs.isEmpty {
                Section {
                    Text(ru ? "В локальных материалах нет подходящих записей." : "本机资料里没有对应条目")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(ru ? "Поиск задания по фото" : "拍照搜题")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.scanQuestion")
        .onChange(of: recognizedText) { _, newVal in
            ScanQuestionDraftStore.save(newVal)
        }
        .onAppear { session.loadIfNeeded(using: api) }
    }

    private func runOnDeviceOCR(item: PhotosPickerItem) {
        isRecognizing = true
        ocrError = nil
        Task {
            defer { isRecognizing = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data),
                  let cgImage = image.cgImage else {
                ocrError = ru ? "Не удалось прочитать изображение. Введите текст вручную." : "未能读取图片，请直接手动输入或粘贴题目文字。"
                return
            }
            let text = await Task.detached(priority: .userInitiated) { () -> String? in
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.recognitionLanguages = ["ru-RU", "zh-Hans"]
                request.usesLanguageCorrection = true
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                do {
                    try handler.perform([request])
                    let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                    return lines.joined(separator: "\n")
                } catch {
                    return nil
                }
            }.value

            if let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                recognizedText = DocumentTextChunker.cleanupOCRText(text)
            } else {
                ocrError = ru ? "Текст на фото не распознан. Отредактируйте поле ниже вручную." : "未从图片中识别到清晰文字，请直接在下方输入框修改或输入题目。"
            }
        }
    }
}
