import SwiftUI
import PangyiCore

@MainActor
final class StudyLoopSession: ObservableObject {
    @Published var books: [WordBook] = []
    @Published var isLoading = false
    @Published var loadError: ServiceError?
    @Published var plan: DailyStudyPlanConfig

    private let planKey = "pangyi.studyloop.plan.v1"
    private var loadTask: Task<Void, Never>?

    init() {
        if let data = UserDefaults.standard.data(forKey: "pangyi.studyloop.plan.v1"),
           var decoded = try? JSONDecoder().decode(DailyStudyPlanConfig.self, from: data) {
            decoded.dailyNewTarget = StudyPlanGoalStore.loadGoal()
            self.plan = decoded
        } else {
            var cfg = DailyStudyPlanConfig()
            cfg.dailyNewTarget = StudyPlanGoalStore.loadGoal()
            self.plan = cfg
        }
        resetDailyCounterIfNeeded()
    }

    func loadWordBooksIfNeeded(using api: APIClient) {
        guard books.isEmpty, !isLoading else { return }
        reloadWordBooks(using: api)
    }

    func reloadWordBooks(using api: APIClient) {
        loadTask?.cancel()
        isLoading = true
        loadError = nil
        loadTask = Task { [weak self] in
            defer { self?.isLoading = false }
            do {
                let loaded = try await api.wordBooks()
                guard !Task.isCancelled else { return }
                self?.books = loaded
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.loadError = err
            } catch {
                self?.loadError = .unavailable
            }
        }
    }

    func pool(store: StudyRepository) -> [StudyPoolWord] {
        StudyLoopEngine.buildWordPool(books: books, favorites: store.allItems())
    }

    func recordDrill() {
        resetDailyCounterIfNeeded()
        plan.completedDrillsToday += 1
        StudyRecordsEngine.recordDailyStudyActivity(count: 1)
        savePlan()
        syncCheckInIfGoalMet()
    }

    func recordGame() {
        resetDailyCounterIfNeeded()
        plan.completedGamesToday += 1
        StudyRecordsEngine.recordDailyStudyActivity(count: 1)
        savePlan()
        syncCheckInIfGoalMet()
    }

    func recordSpelling() {
        resetDailyCounterIfNeeded()
        plan.completedSpellingToday += 1
        StudyRecordsEngine.recordDailyStudyActivity(count: 1)
        savePlan()
        syncCheckInIfGoalMet()
    }

    private func syncCheckInIfGoalMet() {
        if plan.totalDoneToday >= max(1, plan.dailyNewTarget) {
            _ = StudyRecordsEngine.recordCheckIn()
        }
    }

    func savePlan() {
        StudyPlanGoalStore.saveGoal(plan.dailyNewTarget)
        if let data = try? JSONEncoder().encode(plan) {
            UserDefaults.standard.set(data, forKey: planKey)
        }
    }

    private func resetDailyCounterIfNeeded() {
        let day = Self.todayKey()
        if plan.lastActiveDay != day {
            plan.completedDrillsToday = 0
            plan.completedGamesToday = 0
            plan.completedSpellingToday = 0
            plan.lastActiveDay = day
            savePlan()
        }
    }

    private static func todayKey() -> String {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df.string(from: Date())
    }
}

// MARK: - 1. plan (学习计划)

struct StudyPlanView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    var body: some View {
        let dueCount = store.dueItems().count
        let savedCount = store.allItems().count
        let poolCount = session.pool(store: store).count
        let wbState = WordBooksMemoryState.load()
        let newWordsCount: Int = {
            if session.books.isEmpty { return poolCount }
            return session.books.reduce(0) { acc, book in
                acc + wbState.progress(for: book.id).unlearnedCount(in: book)
            }
        }()
        let ratio = min(1.0, Double(session.plan.totalDoneToday) / Double(max(1, session.plan.dailyNewTarget)))

        List {
            Section(ru ? "Сегодня к повторению и новые слова" : "今日到期与今日新词") {
                HStack(spacing: 12) {
                    Button {
                        openReview()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ru ? "К повторению" : "今日到期")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Text("\(dueCount)")
                                .font(.title.bold().monospacedDigit())
                                .foregroundStyle(Color("PangyiAccent"))
                            Text(ru ? "Открыть повторение" : "点击进入复习页")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Color("PangyiAccent").opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(ru ? "Новые слова" : "今日新词")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Text("\(newWordsCount)")
                            .font(.title.bold().monospacedDigit())
                            .foregroundStyle(.teal)
                        Text(ru ? "Неизученные из словарей" : "词书中尚未学习的词")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color.teal.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Прогресс на сегодня (локально)" : "今日计划进度（仅本机保存）") {
                VStack(alignment: .leading, spacing: 8) {
                    ProgressView(value: ratio)
                        .tint(Color("PangyiAccent"))
                    HStack {
                        Text(ru ? "Выполнено: \(session.plan.totalDoneToday)/\(session.plan.dailyNewTarget)" : "今日完成：\(session.plan.totalDoneToday) / \(session.plan.dailyNewTarget)")
                            .font(.headline.monospacedDigit())
                        Spacer()
                        Text("\(Int((ratio * 100).rounded()))%")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Text(ru ? "Словарь пула: \(poolCount) · Избранное: \(savedCount) · К повторению: \(dueCount)" : "可用词池：\(poolCount) 词 · 收藏：\(savedCount) · 今日待复习：\(dueCount)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    let checkedToday = StudyRecordsEngine.loadCheckInDates().contains(StudyRecordsEngine.dayKey(for: Date()))
                    Label(
                        checkedToday
                            ? (ru ? "Отметка за сегодня выполнена" : "今日学习打卡已同步完成")
                            : (ru ? "Выполните цель дня для автоматической отметки" : "完成今日目标后将自动同步学习打卡"),
                        systemImage: checkedToday ? "checkmark.seal.fill" : "flame"
                    )
                    .font(.caption)
                    .foregroundStyle(checkedToday ? .green : .orange)
                }
                .padding(.vertical, 4)

                Button {
                    openReview()
                } label: {
                    Label(ru ? "Перейти к «Повторению на сегодня» (\(dueCount))" : "前往「今日复习」（\(dueCount) 词到期）", systemImage: "calendar.badge.clock")
                }
                .buttonStyle(.borderedProminent)
            }

            Section(ru ? "Настройка цели на день" : "每日目标设置") {
                Stepper(
                    ru ? "Новых упражнений в день: \(session.plan.dailyNewTarget)" : "每日新练目标：\(session.plan.dailyNewTarget) 词",
                    value: Binding(
                        get: { session.plan.dailyNewTarget },
                        set: { session.plan.dailyNewTarget = $0; session.savePlan() }
                    ),
                    in: 5...100,
                    step: 5
                )
                Stepper(
                    ru ? "Повторений в день: \(session.plan.dailyReviewTarget)" : "每日复习目标：\(session.plan.dailyReviewTarget) 词",
                    value: Binding(
                        get: { session.plan.dailyReviewTarget },
                        set: { session.plan.dailyReviewTarget = $0; session.savePlan() }
                    ),
                    in: 5...200,
                    step: 5
                )
            }
        }
        .navigationTitle(ru ? "План занятий" : "学习计划")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.plan")
        .onAppear { session.loadWordBooksIfNeeded(using: api) }
    }
}

// MARK: - 2. drills (词汇精练：词义选择 / 听辨 / 填空)

private enum DrillPracticeMode: String, CaseIterable, Identifiable {
    case meaning
    case pairing
    case listening
    case fillBlank

    var id: String { rawValue }
    func label(ru: Bool) -> String {
        switch self {
        case .meaning: return ru ? "Значение" : "词义选择"
        case .pairing: return ru ? "Пары" : "配对"
        case .listening: return ru ? "На слух" : "听辨选义"
        case .fillBlank: return ru ? "Пропуск" : "俄语填空"
        }
    }
}

struct VocabDrillsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var mode: DrillPracticeMode = {
        if let raw = VocabDrillsProgressStore.load().lastModeRaw,
           let saved = DrillPracticeMode(rawValue: raw) {
            return saved
        }
        return .meaning
    }()
    @State private var index = 0
    @State private var pickedIndex: Int?
    @State private var fillInput = ""
    @State private var fillChecked: Bool?
    @State private var wrongWordIDs: [String] = VocabDrillsProgressStore.load().wrongWordIDs
    @State private var wrongOnlyMode = false

    var body: some View {
        let fullPool = session.pool(store: store)
        let activePool: [StudyPoolWord] = {
            if wrongOnlyMode {
                let wrongSet = Set(wrongWordIDs)
                let subset = fullPool.filter { wrongSet.contains($0.id) }
                if !subset.isEmpty { return subset }
            }
            return fullPool
        }()
        let questions = StudyLoopEngine.buildDrillQuestions(from: activePool, limit: 12)
        List {
            Section {
                Picker(ru ? "Режим" : "精练模式", selection: $mode) {
                    ForEach(DrillPracticeMode.allCases) { m in
                        Text(m.label(ru: ru)).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, newMode in
                    VocabDrillsProgressStore.saveMode(newMode.rawValue)
                    pickedIndex = nil
                    fillInput = ""
                    fillChecked = nil
                }

                if !wrongWordIDs.isEmpty {
                    Toggle(
                        ru ? "Только ошибки (\(wrongWordIDs.count))" : "只练错词（当前 \(wrongWordIDs.count) 词）",
                        isOn: $wrongOnlyMode
                    )
                    .tint(.orange)
                    .onChange(of: wrongOnlyMode) { _, _ in
                        index = 0
                        pickedIndex = nil
                        fillInput = ""
                        fillChecked = nil
                    }
                } else {
                    Text(ru ? "Ошибок пока нет: начните тренировку ниже, и трудные слова появятся здесь для повторной практики." : "还没有精练错词：先做几道下方练习，答错的词会自动收进这里方便只练错词。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if mode == .pairing {
                DrillPairingSection(
                    ru: ru,
                    pool: activePool,
                    onCorrectMatch: { wid in
                        wrongWordIDs = VocabDrillsProgressStore.removeWrong(wordID: wid)
                        session.recordDrill()
                    },
                    onWrongMatch: { wid in
                        wrongWordIDs = VocabDrillsProgressStore.recordWrong(wordID: wid)
                    },
                    onReload: { session.reloadWordBooks(using: api) }
                )
            } else if questions.isEmpty {
                DrillEmptySection(ru: ru) {
                    session.reloadWordBooks(using: api)
                }
            } else {
                let q = questions[min(index, questions.count - 1)]
                if mode == .fillBlank {
                    Section(ru ? "Пропуск \(index + 1)/\(questions.count) · \(q.target.sourceTag)" : "填空第 \(index + 1)/\(questions.count) 题 · 来源：\(q.target.sourceTag)") {
                        HStack {
                            Text(q.target.meaningZh).font(.title3.bold())
                            Spacer()
                            Button {
                                _ = speech.speakRussian(q.target.russian, lineID: q.id, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.bordered)
                        }
                        let prefix = String(q.target.russian.prefix(1))
                        Text(ru ? "Подсказка: начинается на «\(prefix)», букв: \(q.target.russian.count)" : "首字母提示：\(prefix)___（共 \(q.target.russian.count) 个字母）")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextField(ru ? "Введите русское слово" : "输入完整俄语单词", text: $fillInput)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        HStack {
                            Button(ru ? "Проверить" : "提交填空") {
                                let ok = StudyLoopEngine.isSpellingMatch(input: fillInput, target: q.target.russian)
                                fillChecked = ok
                                if ok {
                                    wrongWordIDs = VocabDrillsProgressStore.removeWrong(wordID: q.target.id)
                                    session.recordDrill()
                                } else {
                                    wrongWordIDs = VocabDrillsProgressStore.recordWrong(wordID: q.target.id)
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(fillInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button(ru ? "Следующее" : "下一题") {
                                fillInput = ""
                                fillChecked = nil
                                index = (index + 1) % questions.count
                            }
                            .buttonStyle(.bordered)

                            Spacer()
                            Button(ru ? "К повторению" : "去今日复习", action: openReview)
                                .font(.caption)
                        }
                        if let ok = fillChecked {
                            Text(ok ? (ru ? "Верно: \(q.target.stressed)" : "填空正确：\(q.target.stressed)") : (ru ? "Ответ: \(q.target.stressed)" : "参考答案：\(q.target.stressed)"))
                                .font(.footnote)
                                .foregroundStyle(ok ? .green : .orange)
                        }
                    }
                } else {
                    DrillQuestionSection(
                        ru: ru,
                        question: q,
                        position: index + 1,
                        total: questions.count,
                        hideRussianUntilAnswered: mode == .listening,
                        pickedIndex: pickedIndex,
                        onPick: { idx, isRight in
                            pickedIndex = idx
                            if isRight {
                                wrongWordIDs = VocabDrillsProgressStore.removeWrong(wordID: q.target.id)
                                session.recordDrill()
                            } else {
                                wrongWordIDs = VocabDrillsProgressStore.recordWrong(wordID: q.target.id)
                            }
                        },
                        onSpeak: { speech.speakRussian($0, lineID: $1, ru: ru) },
                        onNext: {
                            pickedIndex = nil
                            index = (index + 1) % questions.count
                        },
                        openReview: openReview
                    )
                }
            }
        }
        .navigationTitle(ru ? "Тренировка слов" : "词汇精练")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.drills")
        .onAppear {
            wrongWordIDs = VocabDrillsProgressStore.load().wrongWordIDs
            session.loadWordBooksIfNeeded(using: api)
        }
        .onDisappear { speech.stop() }
    }
}

private struct DrillPairingSection: View {
    let ru: Bool
    let pool: [StudyPoolWord]
    let onCorrectMatch: (String) -> Void
    let onWrongMatch: (String) -> Void
    let onReload: () -> Void

    @State private var roundOffset = 0
    @State private var selectedLeftID: String?
    @State private var matchedIDs: Set<String> = []
    @State private var feedback: String?

    var body: some View {
        let round = StudyLoopEngine.buildPairingRound(from: pool, offset: roundOffset, count: 4)
        if round.leftItems.count < 2 {
            Section {
                Text(ru ? "Нужно минимум 2 слова для подбора пар. Загрузите словарь или добавьте слова в избранное." : "配对模式至少需要 2 个词：请先加载词书或收藏几个俄语单词。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Button(ru ? "Загрузить слова" : "加载词书", action: onReload)
                    .buttonStyle(.borderedProminent)
            }
        } else {
            Section(ru ? "Сопоставьте пары (\(matchedIDs.count)/\(round.leftItems.count))" : "俄中配对（已配对 \(matchedIDs.count)/\(round.leftItems.count)）") {
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 8) {
                        ForEach(round.leftItems) { item in
                            let done = matchedIDs.contains(item.id)
                            let active = selectedLeftID == item.id
                            Button {
                                guard !done else { return }
                                selectedLeftID = item.id
                                feedback = nil
                            } label: {
                                Text(item.stressed)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(done ? .secondary : .primary)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .padding(.horizontal, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(done ? Color.green.opacity(0.16) : (active ? Color("PangyiAccent").opacity(0.24) : Color.secondary.opacity(0.12)))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(done)
                        }
                    }

                    VStack(spacing: 8) {
                        ForEach(round.rightItems) { item in
                            let done = matchedIDs.contains(item.id)
                            Button {
                                guard !done, let leftID = selectedLeftID else { return }
                                if leftID == item.id {
                                    matchedIDs.insert(item.id)
                                    selectedLeftID = nil
                                    feedback = ru ? "Пара совпала!" : "配对正确！"
                                    onCorrectMatch(item.id)
                                } else {
                                    feedback = ru ? "Не совпало — попробуйте другую пару." : "配对有误，已记入精练错词，请再试一次。"
                                    onWrongMatch(leftID)
                                }
                            } label: {
                                Text(item.meaningZh)
                                    .font(.subheadline)
                                    .foregroundStyle(done ? .secondary : .primary)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, minHeight: 40)
                                    .padding(.horizontal, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(done ? Color.green.opacity(0.16) : Color.secondary.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                            .disabled(done || selectedLeftID == nil)
                        }
                    }
                }
                .padding(.vertical, 4)

                if let feedback {
                    Text(feedback).font(.caption).foregroundStyle(.secondary)
                }

                Button(ru ? "Следующие 4 слова" : "换下一组 4 词") {
                    roundOffset = (roundOffset + 4) % max(1, pool.count)
                    selectedLeftID = nil
                    matchedIDs.removeAll()
                    feedback = nil
                }
                .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct DrillEmptySection: View {
    let ru: Bool
    let reload: () -> Void

    var body: some View {
        Section {
            ContentUnavailableView {
                Label(ru ? "Недостаточно слов для тренировки" : "词池不足（需至少 4 词）", systemImage: "books.vertical")
            } description: {
                Text(ru ? "Загрузите наборы слов или сохраните слова в избранное." : "请先加载词书或在词典中收藏至少 4 个单词。")
            } actions: {
                Button(ru ? "Загрузить словари" : "加载词书", action: reload)
                    .buttonStyle(.borderedProminent)
            }
        }
    }
}

private struct DrillQuestionSection: View {
    let ru: Bool
    let question: VocabDrillQuestion
    let position: Int
    let total: Int
    let hideRussianUntilAnswered: Bool
    let pickedIndex: Int?
    let onPick: (Int, Bool) -> Void
    let onSpeak: (String, String) -> Bool
    let onNext: () -> Void
    let openReview: () -> Void

    var body: some View {
        Section(sectionTitle) {
            HStack {
                if hideRussianUntilAnswered && pickedIndex == nil {
                    Text(ru ? "Прослушайте и выберите значение" : "请先点击右侧听发音，再选出对应释义")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    Text(question.target.stressed).font(.title2.bold())
                }
                Spacer()
                Button {
                    _ = onSpeak(question.target.russian, question.id)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                }
                .buttonStyle(.borderedProminent)
            }

            ForEach(Array(question.choices.enumerated()), id: \.offset) { idx, opt in
                DrillChoiceButton(
                    meaning: opt.meaningZh,
                    isRight: idx == question.correctIndex,
                    isPicked: pickedIndex == idx,
                    revealed: pickedIndex != nil
                ) {
                    onPick(idx, idx == question.correctIndex)
                }
            }

            HStack {
                Button(ru ? "Следующее" : "下一题", action: onNext)
                    .buttonStyle(.borderedProminent)
                Spacer()
                Button(ru ? "К повторению" : "去今日复习", action: openReview)
                    .font(.caption)
            }
        }
    }

    private var sectionTitle: String {
        if ru {
            return "Задание \(position)/\(total) · \(question.target.sourceTag)"
        }
        return "第 \(position)/\(total) 题 · 来源：\(question.target.sourceTag)"
    }
}

private struct DrillChoiceButton: View {
    let meaning: String
    let isRight: Bool
    let isPicked: Bool
    let revealed: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Image(systemName: iconName)
                    .foregroundStyle(iconColor)
                Text(meaning).foregroundStyle(.primary)
                Spacer()
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var iconName: String {
        guard revealed else { return "circle" }
        if isRight { return "checkmark.circle.fill" }
        if isPicked { return "xmark.circle.fill" }
        return "circle"
    }

    private var iconColor: Color {
        guard revealed else { return .secondary }
        if isRight { return .green }
        if isPicked { return .red }
        return .secondary
    }
}

// MARK: - 3. games (单词闯关：拼词 / 限时挑战 / 找错辨析)

private enum WordGameMode: String, CaseIterable, Identifiable {
    case scramble
    case timed
    case spotError

    var id: String { rawValue }
    func label(ru: Bool) -> String {
        switch self {
        case .scramble: return ru ? "Сборка" : "拼词"
        case .timed: return ru ? "На время" : "限时挑战"
        case .spotError: return ru ? "Найди ошибку" : "找错辨析"
        }
    }
}

struct WordGamesView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    @State private var mode: WordGameMode = .scramble
    @State private var index = 0
    @State private var assembled = ""
    @State private var score = 0
    @State private var feedback: String?
    @State private var timedActive = false
    @State private var timedSecondsLeft = 30
    @State private var timerTask: Task<Void, Never>?
    @State private var scrambleStartedAt = Date()
    @State private var bestScores: WordGamesBestScores = WordGamesBestStore.load()

    var body: some View {
        let pool = session.pool(store: store)
        List {
            Section {
                Picker(ru ? "Режим игры" : "闯关模式", selection: $mode) {
                    ForEach(WordGameMode.allCases) { m in
                        Text(m.label(ru: ru)).tag(m)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: mode) { _, _ in
                    stopTimer()
                    feedback = nil
                    assembled = ""
                    score = 0
                    scrambleStartedAt = Date()
                }

                if bestScores.bestScrambleSeconds == nil && bestScores.bestTimedScore == nil && bestScores.bestSpotErrorScore == nil {
                    Text(ru ? "Рекордов пока нет: выберите любой режим ниже и завершите первую попытку, чтобы зафиксировать лучший результат." : "还没有最佳成绩：在下方任选一种玩法完成一题或一局，系统会自动记录本机最佳。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    HStack(spacing: 12) {
                        Label(
                            ru ? "Сборка: \(bestScores.bestScrambleSeconds.map { "\($0)с" } ?? "—")" : "最佳拼词 \(bestScores.bestScrambleSeconds.map { "\($0)秒" } ?? "—")",
                            systemImage: "timer"
                        )
                        Spacer()
                        Label(
                            ru ? "На время: \(bestScores.bestTimedScore.map(String.init) ?? "—")" : "限时最佳 \(bestScores.bestTimedScore.map(String.init) ?? "—")",
                            systemImage: "bolt.fill"
                        )
                        Spacer()
                        Label(
                            ru ? "Ошибки: \(bestScores.bestSpotErrorScore.map(String.init) ?? "—")" : "找错最佳 \(bestScores.bestSpotErrorScore.map(String.init) ?? "—")",
                            systemImage: "magnifyingglass"
                        )
                    }
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.primary)
                }
            }

            if pool.count < 4 {
                Section {
                    Button(ru ? "Загрузить слова из наборов" : "加载词书与收藏开始闯关") {
                        session.reloadWordBooks(using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if mode == .scramble {
                ScrambleGameSection(
                    ru: ru,
                    target: pool[min(index, pool.count - 1)],
                    round: index + 1,
                    assembled: assembled,
                    score: score,
                    feedback: feedback,
                    onAppend: { assembled.append($0) },
                    onClear: { assembled = "" },
                    onSubmit: {
                        let target = pool[min(index, pool.count - 1)]
                        if StudyLoopEngine.isSpellingMatch(input: assembled, target: target.russian) {
                            let elapsed = max(1, Int(Date().timeIntervalSince(scrambleStartedAt).rounded()))
                            bestScores = WordGamesBestStore.recordScramble(seconds: elapsed)
                            score += 10
                            session.recordGame()
                            feedback = ru ? "Отлично! \(target.stressed) (\(elapsed)с)" : "闯关成功！\(target.stressed)（用时 \(elapsed) 秒）"
                            assembled = ""
                            scrambleStartedAt = Date()
                            index = (index + 1) % pool.count
                        } else {
                            feedback = ru ? "Попробуйте ещё раз. Подсказка: \(target.stressed)" : "再试一次，提示：\(target.stressed)"
                        }
                    },
                    openReview: openReview
                )
            } else if mode == .timed {
                TimedGameSection(
                    ru: ru,
                    target: pool[index % pool.count],
                    options: timedOptions(from: pool),
                    secondsLeft: timedSecondsLeft,
                    score: score,
                    active: timedActive,
                    feedback: feedback,
                    onStart: startTimedChallenge,
                    onPick: { opt in
                        let target = pool[index % pool.count]
                        if opt.id == target.id {
                            score += 10
                            bestScores = WordGamesBestStore.recordTimed(score: score)
                            session.recordGame()
                            feedback = ru ? "+10 верно!" : "答对 +10 分！"
                        } else {
                            feedback = ru ? "Правильно: \(target.meaningZh)" : "正确答案：\(target.meaningZh)"
                        }
                        index = (index + 1) % pool.count
                    }
                )
            } else {
                SpotErrorGameSection(
                    ru: ru,
                    pairs: spotErrorPairs(from: pool),
                    score: score,
                    feedback: feedback,
                    onPick: { pair in
                        if pair.isWrong {
                            score += 10
                            bestScores = WordGamesBestStore.recordSpotError(score: score)
                            session.recordGame()
                            feedback = ru ? "Верно! «\(pair.ruWord)» = \(pair.actualZh)" : "找对了！\(pair.ruWord) 的正确释义是「\(pair.actualZh)」"
                            index = (index + 1) % pool.count
                        } else {
                            feedback = ru ? "Эта пара верна. Ищите ошибку в другой строке." : "这一组释义是正确的，请找出配错的那一项。"
                        }
                    }
                )
            }
        }
        .navigationTitle(ru ? "Игры со словами" : "单词闯关")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.games")
        .onAppear {
            bestScores = WordGamesBestStore.load()
            scrambleStartedAt = Date()
            session.loadWordBooksIfNeeded(using: api)
        }
        .onDisappear { stopTimer() }
    }

    private func timedOptions(from pool: [StudyPoolWord]) -> [StudyPoolWord] {
        let target = pool[index % pool.count]
        let distractors = [
            pool[(index + 1) % pool.count],
            pool[(index + 2) % pool.count],
            pool[(index + 3) % pool.count]
        ]
        return ([target] + distractors).sorted { $0.id < $1.id }
    }

    private func spotErrorPairs(from pool: [StudyPoolWord]) -> [GameSpotPair] {
        let a = pool[index % pool.count]
        let b = pool[(index + 1) % pool.count]
        let c = pool[(index + 2) % pool.count]
        let decoy = pool[(index + 3) % pool.count]
        let wrongSlot = index % 3
        return [
            GameSpotPair(id: a.id, ruWord: a.stressed, shownZh: wrongSlot == 0 ? decoy.meaningZh : a.meaningZh, isWrong: wrongSlot == 0, actualZh: a.meaningZh),
            GameSpotPair(id: b.id, ruWord: b.stressed, shownZh: wrongSlot == 1 ? decoy.meaningZh : b.meaningZh, isWrong: wrongSlot == 1, actualZh: b.meaningZh),
            GameSpotPair(id: c.id, ruWord: c.stressed, shownZh: wrongSlot == 2 ? decoy.meaningZh : c.meaningZh, isWrong: wrongSlot == 2, actualZh: c.meaningZh)
        ]
    }

    private func startTimedChallenge() {
        stopTimer()
        timedSecondsLeft = 30
        timedActive = true
        feedback = nil
        timerTask = Task {
            while !Task.isCancelled && timedSecondsLeft > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard !Task.isCancelled else { break }
                timedSecondsLeft -= 1
            }
            if !Task.isCancelled {
                timedActive = false
                feedback = ru ? "Время вышло! Итоговые очки: \(score)" : "时间到！本轮限时总分：\(score)"
            }
        }
    }

    private func stopTimer() {
        timedActive = false
        timerTask?.cancel()
        timerTask = nil
    }
}

private struct ScrambleGameSection: View {
    let ru: Bool
    let target: StudyPoolWord
    let round: Int
    let assembled: String
    let score: Int
    let feedback: String?
    let onAppend: (String) -> Void
    let onClear: () -> Void
    let onSubmit: () -> Void
    let openReview: () -> Void

    var body: some View {
        let tiles = StudyLoopEngine.scrambledLetters(for: target.russian)
        Section(ru ? "Раунд \(round) · Очки: \(score)" : "拼词第 \(round) 关 · 当前得分：\(score)") {
            Text(target.meaningZh).font(.title3.bold())
            Text(assembled.isEmpty ? (ru ? "Нажимайте буквы ниже" : "点击下方乱序字母拼出俄语词") : assembled)
                .font(.title2.monospaced())
                .foregroundStyle(Color("PangyiAccent"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { _, ch in
                    Button(ch) { onAppend(ch) }
                        .buttonStyle(.bordered)
                }
            }
            HStack {
                Button(ru ? "Проверить" : "提交拼词", action: onSubmit)
                    .buttonStyle(.borderedProminent)
                Button(ru ? "Стереть" : "清空", action: onClear)
                    .buttonStyle(.bordered)
                Spacer()
                Button(ru ? "К повторению" : "去今日复习", action: openReview)
                    .font(.caption)
            }
            if let feedback {
                Text(feedback).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct TimedGameSection: View {
    let ru: Bool
    let target: StudyPoolWord
    let options: [StudyPoolWord]
    let secondsLeft: Int
    let score: Int
    let active: Bool
    let feedback: String?
    let onStart: () -> Void
    let onPick: (StudyPoolWord) -> Void

    var body: some View {
        Section(ru ? "Таймер: \(secondsLeft) с · Очки: \(score)" : "限时 30 秒 · 剩余 \(secondsLeft) 秒 · 得分：\(score)") {
            if !active {
                Button(ru ? "Старт (30 сек)" : "开始 30 秒限时挑战", action: onStart)
                    .buttonStyle(.borderedProminent)
            } else {
                Text(target.stressed).font(.title2.bold())
                ForEach(options) { opt in
                    Button(opt.meaningZh) { onPick(opt) }
                        .buttonStyle(.bordered)
                }
            }
            if let feedback {
                Text(feedback).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

private struct GameSpotPair: Identifiable {
    let id: String
    let ruWord: String
    let shownZh: String
    let isWrong: Bool
    let actualZh: String
}

private struct SpotErrorGameSection: View {
    let ru: Bool
    let pairs: [GameSpotPair]
    let score: Int
    let feedback: String?
    let onPick: (GameSpotPair) -> Void

    var body: some View {
        Section(ru ? "Найдите неверную пару · Очки: \(score)" : "找出配对错误的一项 · 得分：\(score)") {
            ForEach(pairs) { pair in
                Button {
                    onPick(pair)
                } label: {
                    HStack {
                        Text(pair.ruWord).font(.headline).foregroundStyle(.primary)
                        Spacer()
                        Text(pair.shownZh).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            if let feedback {
                Text(feedback).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - 4. spelling (拼写练习：读词书与收藏 + 听音拼写)

struct SpellingTrainerView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedBookID: String = SpellingProgressStore.load().lastBookID ?? ""
    @State private var index = 0
    @State private var input = ""
    @State private var checkedResult: Bool?
    @State private var didSyncBook = false

    private var activeBookID: String {
        if session.books.contains(where: { $0.id == selectedBookID }) {
            return selectedBookID
        }
        return session.books.first?.id ?? "default-pool"
    }

    private var activeWords: [StudyPoolWord] {
        if let book = session.books.first(where: { $0.id == activeBookID }) {
            return book.words.map { w in
                StudyPoolWord(
                    id: w.id,
                    russian: w.lemma,
                    stressed: w.stressed,
                    meaningZh: w.meaningZh,
                    sourceTag: ru ? book.titleRu : book.titleZh
                )
            }
        }
        return session.pool(store: store)
    }

    private func syncResumePosition(for bookID: String) {
        let words: [StudyPoolWord]
        if let book = session.books.first(where: { $0.id == bookID }) {
            words = book.words.map {
                StudyPoolWord(id: $0.id, russian: $0.lemma, stressed: $0.stressed, meaningZh: $0.meaningZh, sourceTag: book.titleZh)
            }
        } else {
            words = session.pool(store: store)
        }
        index = SpellingProgressStore.nextUnansweredIndex(in: words.map(\.id), bookID: bookID)
        input = ""
        checkedResult = nil
    }

    var body: some View {
        let pool = activeWords
        List {
            if !session.books.isEmpty {
                Section {
                    Picker(ru ? "Набор слов" : "选择词书", selection: $selectedBookID) {
                        ForEach(session.books) { book in
                            Text(ru ? book.titleRu : book.titleZh).tag(book.id)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: selectedBookID) { _, newID in
                        guard !newID.isEmpty else { return }
                        SpellingProgressStore.saveLastBookID(newID)
                        syncResumePosition(for: newID)
                    }
                }
            }

            if pool.isEmpty {
                Section {
                    Button(ru ? "Загрузить слова для правописания" : "加载词书与收藏词表") {
                        session.reloadWordBooks(using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                let safeIdx = min(index, pool.count - 1)
                let word = pool[safeIdx]
                let answeredCount = SpellingProgressStore.answeredIDs(for: activeBookID).count
                Section(ru ? "Слово \(safeIdx + 1)/\(pool.count) · Отвечено \(answeredCount)" : "第 \(safeIdx + 1)/\(pool.count) 词 · 已答 \(answeredCount) · \(word.sourceTag)") {
                    HStack {
                        Text(word.meaningZh).font(.title3.bold())
                        Spacer()
                        Button {
                            _ = speech.speakRussian(word.russian, lineID: word.id, ru: ru)
                        } label: {
                            Label(ru ? "Слушать" : "听读音", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }

                    TextField(ru ? "Введите слово по-русски" : "请输入对应的俄语拼写", text: $input)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    HStack {
                        Button(ru ? "Проверить" : "核对拼写") {
                            let ok = StudyLoopEngine.isSpellingMatch(input: input, target: word.russian)
                            checkedResult = ok
                            _ = SpellingProgressStore.recordAnswered(bookID: activeBookID, wordID: word.id)
                            StudyRecordsEngine.markSpellingAnsweredToday()
                            if ok { session.recordSpelling() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button(ru ? "Далее" : "下一词") {
                            input = ""
                            checkedResult = nil
                            index = (safeIdx + 1) % pool.count
                        }
                        .buttonStyle(.bordered)

                        Spacer()
                        Button(ru ? "К повторению" : "去今日复习") { openReview() }
                            .font(.caption)
                    }

                    if let ok = checkedResult {
                        Text(ok ? (ru ? "Правильно: \(word.stressed)" : "拼写正确：\(word.stressed)") : (ru ? "Правильный вариант: \(word.stressed)" : "正确拼写：\(word.stressed)"))
                            .font(.footnote)
                            .foregroundStyle(ok ? .green : .orange)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Правописание" : "拼写练习")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.spelling")
        .onAppear {
            session.loadWordBooksIfNeeded(using: api)
            if !session.books.isEmpty && !didSyncBook {
                didSyncBook = true
                if !session.books.contains(where: { $0.id == selectedBookID }), let first = session.books.first {
                    selectedBookID = first.id
                }
                syncResumePosition(for: activeBookID)
            }
        }
        .onChange(of: session.books.count) { _, newCount in
            if newCount > 0 && !didSyncBook {
                didSyncBook = true
                if !session.books.contains(where: { $0.id == selectedBookID }), let first = session.books.first {
                    selectedBookID = first.id
                }
                syncResumePosition(for: activeBookID)
            }
        }
        .onDisappear { speech.stop() }
    }
}
