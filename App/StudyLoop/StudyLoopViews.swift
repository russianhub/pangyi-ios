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
           let decoded = try? JSONDecoder().decode(DailyStudyPlanConfig.self, from: data) {
            self.plan = decoded
        } else {
            self.plan = DailyStudyPlanConfig()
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
        savePlan()
        syncCheckInIfGoalMet()
    }

    func recordGame() {
        resetDailyCounterIfNeeded()
        plan.completedGamesToday += 1
        savePlan()
        syncCheckInIfGoalMet()
    }

    func recordSpelling() {
        resetDailyCounterIfNeeded()
        plan.completedSpellingToday += 1
        savePlan()
        syncCheckInIfGoalMet()
    }

    private func syncCheckInIfGoalMet() {
        if plan.totalDoneToday >= max(1, plan.dailyNewTarget) {
            _ = StudyRecordsEngine.recordCheckIn()
        }
    }

    func savePlan() {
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
        let ratio = min(1.0, Double(session.plan.totalDoneToday) / Double(max(1, session.plan.dailyNewTarget)))

        List {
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

// MARK: - 2. drills (词汇精练)

struct VocabDrillsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var index = 0
    @State private var pickedIndex: Int?

    var body: some View {
        let questions = StudyLoopEngine.buildDrillQuestions(from: session.pool(store: store), limit: 12)
        List {
            if questions.isEmpty {
                DrillEmptySection(ru: ru) {
                    session.reloadWordBooks(using: api)
                }
            } else {
                DrillQuestionSection(
                    ru: ru,
                    question: questions[min(index, questions.count - 1)],
                    position: index + 1,
                    total: questions.count,
                    pickedIndex: pickedIndex,
                    onPick: { idx, isRight in
                        pickedIndex = idx
                        if isRight { session.recordDrill() }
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
        .navigationTitle(ru ? "Тренировка слов" : "词汇精练")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.drills")
        .onAppear { session.loadWordBooksIfNeeded(using: api) }
        .onDisappear { speech.stop() }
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
    let pickedIndex: Int?
    let onPick: (Int, Bool) -> Void
    let onSpeak: (String, String) -> Bool
    let onNext: () -> Void
    let openReview: () -> Void

    var body: some View {
        Section(sectionTitle) {
            HStack {
                Text(question.target.stressed).font(.title2.bold())
                Spacer()
                Button {
                    _ = onSpeak(question.target.russian, question.id)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                }
                .buttonStyle(.bordered)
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

// MARK: - 3. games (单词闯关：词书与收藏拼词闯关)

struct WordGamesView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    let openReview: () -> Void
    @ObservedObject var session: StudyLoopSession

    @State private var index = 0
    @State private var assembled = ""
    @State private var score = 0
    @State private var feedback: String?

    var body: some View {
        let pool = session.pool(store: store)
        List {
            if pool.isEmpty {
                Section {
                    Button(ru ? "Загрузить слова из наборов" : "加载词书与收藏开始闯关") {
                        session.reloadWordBooks(using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                let target = pool[min(index, pool.count - 1)]
                let tiles = StudyLoopEngine.scrambledLetters(for: target.russian)
                Section(ru ? "Раунд \(index + 1) · Очки: \(score)" : "第 \(index + 1) 关 · 当前得分：\(score)") {
                    Text(target.meaningZh).font(.title3.bold())
                    Text(assembled.isEmpty ? (ru ? "Нажимайте буквы ниже" : "点击下方乱序字母拼出俄语词") : assembled)
                        .font(.title2.monospaced())
                        .foregroundStyle(Color("PangyiAccent"))

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 42))], spacing: 8) {
                        ForEach(Array(tiles.enumerated()), id: \.offset) { _, ch in
                            Button(ch) {
                                assembled.append(ch)
                            }
                            .buttonStyle(.bordered)
                        }
                    }

                    HStack {
                        Button(ru ? "Проверить" : "提交拼词") {
                            if StudyLoopEngine.isSpellingMatch(input: assembled, target: target.russian) {
                                score += 10
                                session.recordGame()
                                feedback = ru ? "Отлично! \(target.stressed)" : "闯关成功！\(target.stressed)"
                                assembled = ""
                                index = (index + 1) % pool.count
                            } else {
                                feedback = ru ? "Попробуйте ещё раз. Подсказка: \(target.stressed)" : "再试一次，提示：\(target.stressed)"
                            }
                        }
                        .buttonStyle(.borderedProminent)

                        Button(ru ? "Стереть" : "清空") { assembled = "" }
                            .buttonStyle(.bordered)

                        Spacer()
                        Button(ru ? "К повторению" : "去今日复习") { openReview() }
                            .font(.caption)
                    }

                    if let feedback {
                        Text(feedback).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Игры со словами" : "单词闯关")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.games")
        .onAppear { session.loadWordBooksIfNeeded(using: api) }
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
    @State private var index = 0
    @State private var input = ""
    @State private var checkedResult: Bool?

    var body: some View {
        let pool = session.pool(store: store)
        List {
            if pool.isEmpty {
                Section {
                    Button(ru ? "Загрузить слова для правописания" : "加载词书与收藏词表") {
                        session.reloadWordBooks(using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                let word = pool[min(index, pool.count - 1)]
                Section(ru ? "Слово \(index + 1)/\(pool.count)" : "第 \(index + 1)/\(pool.count) 词 · \(word.sourceTag)") {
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
                            if ok { session.recordSpelling() }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button(ru ? "Далее" : "下一词") {
                            input = ""
                            checkedResult = nil
                            index = (index + 1) % pool.count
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
        .onAppear { session.loadWordBooksIfNeeded(using: api) }
        .onDisappear { speech.stop() }
    }
}
