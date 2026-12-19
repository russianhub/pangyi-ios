import SwiftUI
import AVFoundation
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

@MainActor
final class GrammarSession: ObservableObject {
    @Published var state: GrammarCourseProgressState {
        didSet {
            state.save()
        }
    }

    init() {
        self.state = GrammarCourseProgressState.load()
    }

    func progress(for lessonID: String) -> GrammarLessonProgress {
        state.progress(for: lessonID)
    }

    func attempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        state.attempt(for: lesson)
    }

    @discardableResult
    func ensureAttempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        state.ensureAttempt(for: lesson)
    }

    @discardableResult
    func submitAnswer(for lesson: GrammarLesson, optionIndex: Int) -> GrammarAnswerOutcome? {
        state.submitAnswer(for: lesson, optionIndex: optionIndex)
    }

    func advance(for lesson: GrammarLesson) {
        state.advance(for: lesson)
    }

    @discardableResult
    func startRetryWrong(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        state.startRetryWrong(for: lesson)
    }

    @discardableResult
    func startFreshAttempt(for lesson: GrammarLesson) -> GrammarLessonAttempt {
        state.startFreshAttempt(for: lesson)
    }

    func completedLessonCount(in course: GrammarCourse) -> Int {
        state.completedLessonCount(in: course)
    }

    func completionFraction(in course: GrammarCourse) -> Double {
        state.completionFraction(in: course)
    }

    func groupCompletedCount(for group: GrammarLessonGroup, in course: GrammarCourse) -> (completed: Int, total: Int) {
        state.groupCompletedCount(for: group, in: course)
    }

    func continueLearningLesson(in course: GrammarCourse) -> GrammarLesson? {
        state.continueLearningLesson(in: course)
    }
}

extension GrammarLessonGroup {
    var accentColor: Color {
        switch self {
        case .basics:
            return Color(red: 0.94, green: 0.50, blue: 0.24)
        case .cases:
            return Color(red: 0.15, green: 0.48, blue: 0.90)
        case .verbs:
            return Color("PangyiAccent")
        }
    }

    var iconName: String {
        switch self {
        case .basics:
            return "textformat.abc"
        case .cases:
            return "square.grid.3x2.fill"
        case .verbs:
            return "bolt.circle.fill"
        }
    }
}

struct GrammarHomeView: View {
    let ru: Bool
    let course: GrammarCourse
    @ObservedObject var session: GrammarSession
    let searchFirst: Bool
    let paradigms: [MorphologyParadigm]
    let examQuestions: [ExamQuestion]
    let initialLessonID: String?
    let openFeature: ((String) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @State private var searchQuery = ""
    @State private var isSearchExpanded: Bool
    @State private var selectedLesson: GrammarLesson?
    @State private var didAutoResume = false
    @State private var showingPrepQuiz = false
    @State private var showingAdjGenderQuiz = false
    @State private var showingCheatSheet = false
    @FocusState private var isSearchFocused: Bool

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    init(
        ru: Bool,
        course: GrammarCourse,
        session: GrammarSession,
        searchFirst: Bool = false,
        paradigms: [MorphologyParadigm] = [],
        examQuestions: [ExamQuestion] = [],
        initialLessonID: String? = nil,
        openFeature: ((String) -> Void)? = nil
    ) {
        self.ru = ru
        self.course = course
        self.session = session
        self.searchFirst = searchFirst
        self.paradigms = paradigms
        self.examQuestions = examQuestions
        self.initialLessonID = initialLessonID
        self.openFeature = openFeature
        self._isSearchExpanded = State(initialValue: searchFirst)
    }

    private var knowledgeHits: [KnowledgeSearchHit] {
        guard searchFirst else { return [] }
        return LocalKnowledgeIndexer.search(
            query: searchQuery,
            grammar: course.lessons,
            paradigms: paradigms,
            exams: examQuestions,
            ru: ru
        )
    }

    private var groupedSections: [GrammarGroupedSection] {
        course.groupedLessons(matching: searchQuery)
    }

    private var continueLesson: GrammarLesson? {
        session.continueLearningLesson(in: course)
    }

    private var completedCount: Int {
        session.completedLessonCount(in: course)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                if searchFirst || isSearchExpanded {
                    searchBar
                }

                if searchFirst && !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if knowledgeHits.isEmpty {
                        emptySearchCard
                    } else {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(ru ? "Локальный индекс знаний (\(knowledgeHits.count))" : "本地知识点检索结果（\(knowledgeHits.count) 条 · 仅查本机课程，不新开网络搜索）")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach(knowledgeHits) { hit in
                                Button {
                                    switch hit.kind {
                                    case .grammar:
                                        if let lesson = course.lessons.first(where: { $0.id == hit.targetID }) {
                                            selectedLesson = lesson
                                        }
                                    case .morphology:
                                        openFeature?("forms")
                                    case .exam:
                                        openFeature?("topics")
                                    }
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: hit.kind == .grammar ? "text.book.closed.fill" : (hit.kind == .morphology ? "tablecells" : "doc.text.magnifyingglass"))
                                            .foregroundStyle(Color("PangyiAccent"))
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(hit.title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                            Text(hit.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.secondary)
                                    }
                                    .padding(12)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    continueLearningBanner
                    if !searchFirst {
                        Button {
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            showingCheatSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                ZStack {
                                    Circle()
                                        .fill(Color.white.opacity(0.22))
                                        .frame(width: 42, height: 42)
                                    Image(systemName: "text.book.closed.fill")
                                        .font(.title3.weight(.bold))
                                        .foregroundStyle(.white)
                                }
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(ru ? "Экспресс-справочник грамматики" : "⚡ 离线语法速查宝典 · 一秒秒搜")
                                        .font(.subheadline.weight(.bold))
                                        .foregroundStyle(.white)
                                    Text(ru ? "6 падежей · предлоги · глаголы движения · причастия" : "名词六格 · 形容词代词 · 前置词 · 动词变位 · 运动动词 · 形动词")
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.88))
                                        .lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white.opacity(0.85))
                            }
                            .padding(14)
                            .background(
                                LinearGradient(
                                    colors: [Color.blue, Color.indigo],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .strokeBorder(Color.white.opacity(0.24), lineWidth: 0.8)
                            )
                            .shadow(color: Color.indigo.opacity(colorScheme == .dark ? 0.35 : 0.18), radius: 8, y: 4)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("grammar.cheatSheet")

                        Button {
                            showingPrepQuiz = true
                        } label: {
                            Label(ru ? "Мини-тест: предлоги и падежи (8)" : "前置词与格小测（8 题 · 错题可重练）", systemImage: "checklist")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("grammar.prepositionQuiz")

                        Button {
                            showingAdjGenderQuiz = true
                        } label: {
                            Label(ru ? "Мини-тест: род прилагательных (8)" : "形容词性小测（8 题 · 错题可重练）", systemImage: "textformat.abc")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("grammar.adjGenderQuiz")
                    }
                }

                if groupedSections.isEmpty && !searchFirst {
                    emptySearchCard
                } else if !groupedSections.isEmpty {
                    ForEach(groupedSections) { section in
                        chapterSection(section)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(pageBackground.ignoresSafeArea())
        .navigationTitle(searchFirst ? (ru ? "Поиск знаний" : "搜知识点") : (ru ? "Грамматика" : "俄语语法"))
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier(searchFirst ? "screen.knowledge" : "screen.grammar")
        .sheet(isPresented: $showingPrepQuiz) {
            PrepositionCaseQuizSheet(ru: ru, lessons: course.lessons)
        }
        .sheet(isPresented: $showingAdjGenderQuiz) {
            AdjectiveGenderQuizSheet(ru: ru, lessons: course.lessons)
        }
        .sheet(isPresented: $showingCheatSheet) {
            GrammarCheatSheetSheet(ru: ru)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        isSearchExpanded.toggle()
                        if isSearchExpanded {
                            isSearchFocused = true
                        } else {
                            searchQuery = ""
                            isSearchFocused = false
                        }
                    }
                } label: {
                    Image(systemName: isSearchExpanded ? "xmark.circle.fill" : "magnifyingglass")
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .accessibilityLabel(ru ? "Поиск по грамматике" : "搜索语法")
            }
        }
        .onAppear {
            if !didAutoResume {
                didAutoResume = true
                if let targetID = initialLessonID,
                   let target = course.lessons.first(where: { $0.id == targetID }) {
                    selectedLesson = target
                } else if !searchFirst,
                          ProcessInfo.processInfo.environment["PANGYI_UI_TEST_MODE"] != "1",
                          let last = session.state.lastVisitedLesson(in: course) {
                    selectedLesson = last
                }
            }
        }
        .navigationDestination(item: $selectedLesson) { lesson in
            GrammarLessonView(
                ru: ru,
                course: course,
                lesson: lesson,
                session: session
            ) { nextLesson in
                selectedLesson = nextLesson
            }
            .id(lesson.id)
        }
        .onAppear {
            if searchFirst {
                isSearchExpanded = true
                isSearchFocused = true
            }
        }
    }

    private var pageBackground: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)

            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.08, green: 0.24, blue: 0.42).opacity(0.60), Color.clear]
                    : [Color(red: 0.11, green: 0.47, blue: 0.90).opacity(0.24), Color("PangyiAccent").opacity(0.14), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 240)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)

            TextField(
                ru ? "Поиск темы, правила или примера..." : "搜索语法主题、规则或例句（支持无重音）…",
                text: $searchQuery
            )
            .focused($isSearchFocused)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ru ? "Очистить поиск" : "清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.05), radius: 8, y: 2)
    }

    private var continueLearningBanner: some View {
        let total = course.lessons.count
        let fraction = session.completionFraction(in: course)
        let percentage = Int((fraction * 100).rounded())

        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(ru ? "Курс для начинающих · \(total) уроков" : "入门语法短课 · 共 \(total) 节")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(warmButtonColor)

                    if let target = continueLesson {
                        Text(target.localizedTitle(ru: ru))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(ru ? "Грамматика русского языка" : "俄语核心语法")
                            .font(.title3.weight(.bold))
                    }

                    Text(
                        ru
                            ? "Завершено \(completedCount) из \(total) уроков (\(percentage)%)"
                            : "已完成 \(completedCount) / \(total) 课（\(percentage)%）"
                    )
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                Spacer(minLength: 6)

                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(warmButtonColor.opacity(colorScheme == .dark ? 0.28 : 0.14))
                        .frame(width: 52, height: 52)
                    Image(systemName: "book.pages.fill")
                        .font(.title2)
                        .foregroundStyle(warmButtonColor)
                }
                .accessibilityHidden(true)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10))
                    Capsule()
                        .fill(warmButtonColor)
                        .frame(width: max(proxy.size.width * fraction, completedCount > 0 ? 10 : 0))
                        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: completedCount)
                }
            }
            .frame(height: 8)

            HStack(spacing: 10) {
                Button {
                    if let target = continueLesson {
                        selectedLesson = target
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text(
                            completedCount == 0
                                ? (ru ? "Начать первый урок" : "开始学习")
                                : (ru ? "Продолжить обучение" : "继续学习")
                        )
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(warmButtonColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(continueLesson == nil)
                .accessibilityIdentifier("grammar.start")

                Spacer()

                if !isSearchExpanded {
                    Button {
                        withAnimation(.snappy(duration: 0.22)) {
                            isSearchExpanded = true
                            isSearchFocused = true
                        }
                    } label: {
                        Label(ru ? "Поиск" : "搜语法", systemImage: "magnifyingglass")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            Label(
                ru ? "Прогресс сохраняется в текущей сессии" : "学习进度仅在当前会话内保留",
                systemImage: "clock.arrow.circlepath"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.24, green: 0.18, blue: 0.13), Color(red: 0.18, green: 0.15, blue: 0.13)]
                    : [Color(red: 1.00, green: 0.96, blue: 0.86), Color(red: 1.00, green: 0.89, blue: 0.72)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(warmButtonColor.opacity(colorScheme == .dark ? 0.30 : 0.16), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06), radius: 12, y: 5)
    }

    private func chapterSection(_ section: GrammarGroupedSection) -> some View {
        let stats = session.groupCompletedCount(for: section.group, in: course)

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 8) {
                Image(systemName: section.group.iconName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(section.group.accentColor)
                    .frame(width: 28, height: 28)
                    .background(section.group.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(section.group.title(ru: ru))
                        .font(.headline)
                    Text(section.group.subtitle(ru: ru))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Text("\(stats.completed)/\(stats.total)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(section.group.accentColor)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(section.group.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12))
                    .clipShape(Capsule())
            }

            VStack(spacing: 10) {
                ForEach(section.lessons) { lesson in
                    lessonRowCard(lesson: lesson)
                }
            }
        }
    }

    private func lessonRowCard(lesson: GrammarLesson) -> some View {
        let lessonProgress = session.progress(for: lesson.id)
        let isCompleted = lessonProgress.isCompleted(in: lesson)
        let answered = lessonProgress.answeredCount(in: lesson)
        let total = lesson.questions.count
        let lessonNumber = (course.lessons.firstIndex(where: { $0.id == lesson.id }) ?? 0) + 1

        return Button {
            selectedLesson = lesson
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            isCompleted
                                ? Color.green.opacity(colorScheme == .dark ? 0.25 : 0.14)
                                : lesson.group.accentColor.opacity(colorScheme == .dark ? 0.22 : 0.12)
                        )
                        .frame(width: 44, height: 44)

                    if isCompleted {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.green)
                    } else {
                        Text("\(lessonNumber)")
                            .font(.headline.weight(.bold).monospacedDigit())
                            .foregroundStyle(lesson.group.accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(lesson.localizedTitle(ru: ru))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(ru ? lesson.titleZh : lesson.titleRu)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text(
                            isCompleted
                                ? (ru ? "Завершено · \(lessonProgress.accuracyPercentage(in: lesson))%" : "已完成 · 正确率 \(lessonProgress.accuracyPercentage(in: lesson))%")
                                : (ru ? "Вопросы: \(answered)/\(total)" : "练习 \(answered)/\(total) 题")
                        )
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(isCompleted ? .green : .secondary)

                        if !isCompleted && answered > 0 {
                            Text(ru ? "В процессе" : "学习中")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                    }
                }

                Spacer(minLength: 6)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("grammar.lesson.\(lesson.id)")
    }

    private var emptySearchCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(ru ? "Ничего не найдено" : "未找到匹配的语法内容")
                .font(.headline)
            Text(ru ? "Попробуйте другой запрос без ударений." : "可尝试搜索格名、词性或例句中的俄语原词。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if !searchQuery.isEmpty {
                Button(ru ? "Сбросить поиск" : "清空搜索") {
                    searchQuery = ""
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .padding(.horizontal, 20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}


private struct PrepositionCaseQuizSheet: View {
    let ru: Bool
    let lessons: [GrammarLesson]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [PrepositionCaseQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = PrepositionCaseWrongStore.load()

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
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "前置词与格小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? "Какой падеж требует предлог «\(q.preposition)»?" : "前置词「\(q.preposition)」要求搭配哪个格？")
                            .font(.headline)
                        Text(q.contextExampleRu).font(.subheadline).foregroundStyle(.secondary)
                        Text(q.contextExampleZh).font(.caption).foregroundStyle(.secondary)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            AdjectiveGenderOptionRow(
                                text: opt,
                                answered: picked != nil,
                                isRight: optIdx == q.correctIndex,
                                isPicked: picked == optIdx
                            ) {
                                guard picked == nil else { return }
                                picked = optIdx
                                if optIdx == q.correctIndex {
                                    score += 1
                                    savedWrongIDs = PrepositionCaseWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = PrepositionCaseWrongStore.recordWrong(questionID: q.id)
                                }
                            }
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
            .navigationTitle(ru ? "Предлоги и падежи" : "前置词与格小测")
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
        let all = PrepositionCaseQuizBuilder.buildQuestions(from: lessons, limit: 8)
        savedWrongIDs = PrepositionCaseWrongStore.load()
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


private struct AdjectiveGenderOptionRow: View {
    let text: String
    let answered: Bool
    let isRight: Bool
    let isPicked: Bool
    let onTap: () -> Void

    var body: some View {
        Button {
            onTap()
        } label: {
            HStack {
                Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                    .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                Text(text).foregroundStyle(.primary)
                Spacer()
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
    }
}

private struct AdjectiveGenderQuizSheet: View {
    let ru: Bool
    let lessons: [GrammarLesson]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [AdjectiveGenderQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = AdjectiveGenderWrongStore.load()

    var body: some View {
        NavigationStack {
            List {
                if !savedWrongIDs.isEmpty && !finished {
                    Section {
                        Toggle(ru ? "Только прошлые ошибки (\(savedWrongIDs.count))" : "只练错题（\(savedWrongIDs.count) 题）", isOn: $wrongOnly)
                            .onChange(of: wrongOnly) { _, _ in reloadQuestions() }
                    }
                } else if savedWrongIDs.isEmpty && !finished {
                    Section {
                        Text(ru ? "Ошибок пока нет: ответьте на 8 вопросов ниже, сложные формы сохранятся здесь." : "还没有错题：完成下方 8 道形容词性练习后，错题会自动留在这里供重练。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if finished {
                    Section {
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "形容词性小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? "Прилагательное «\(q.masculineForm)» — \(q.targetGenderRu):" : "阳性形容词「\(q.masculineForm)」（\(q.meaningZh)）的\(q.targetGenderZh)形式是？")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            AdjectiveGenderOptionRow(
                                text: opt,
                                answered: picked != nil,
                                isRight: optIdx == q.correctIndex,
                                isPicked: picked == optIdx
                            ) {
                                guard picked == nil else { return }
                                picked = optIdx
                                if optIdx == q.correctIndex {
                                    score += 1
                                    savedWrongIDs = AdjectiveGenderWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = AdjectiveGenderWrongStore.recordWrong(questionID: q.id)
                                }
                            }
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
            .navigationTitle(ru ? "Род прилагательных" : "形容词性小测")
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
        let all = AdjectiveGenderQuizBuilder.buildQuestions(from: lessons, limit: 8)
        savedWrongIDs = AdjectiveGenderWrongStore.load()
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


// MARK: - 离线俄语语法速查宝典 (Grammar Cheat Sheet)

struct GrammarCheatSheetSheet: View {
    let ru: Bool
    let initialCategory: GrammarCheatCategory?

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedCategory: GrammarCheatCategory?
    @State private var query = ""

    init(ru: Bool, initialCategory: GrammarCheatCategory? = nil) {
        self.ru = ru
        self.initialCategory = initialCategory
        self._selectedCategory = State(initialValue: initialCategory)
    }

    private var cards: [GrammarCheatCard] {
        RussianGrammarCheatSheet.filteredCards(category: selectedCategory, query: query)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                searchHeader
                categoryStrip
                ScrollView {
                    LazyVStack(spacing: 14) {
                        if cards.isEmpty {
                            ContentUnavailableView(
                                ru ? "Правила не найдены" : "未找到匹配的语法卡片",
                                systemImage: "magnifyingglass",
                                description: Text(ru ? "Попробуйте запрос: падеж, предлог, идти, вид" : "可尝试搜索：四格、前置词、в、运动动词、完成体、形动词")
                            )
                            .padding(.top, 36)
                        } else {
                            ForEach(cards) { card in
                                GrammarCheatCardView(
                                    card: card,
                                    ru: ru,
                                    isSpeaking: speech.activeLineID == card.id,
                                    onSpeak: {
                                        #if canImport(UIKit)
                                        if AppPreferencesStore.load().hapticsEnabled {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        }
                                        #endif
                                        _ = speech.speakRussian(card.exampleRuStressed, lineID: card.id, ru: ru)
                                    },
                                    onSpeakSlow: {
                                        #if canImport(UIKit)
                                        if AppPreferencesStore.load().hapticsEnabled {
                                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                        }
                                        #endif
                                        let slowRate = max(0.30, AVSpeechUtteranceDefaultSpeechRate * 0.70)
                                        _ = speech.speakRussian(card.exampleRuStressed, lineID: card.id, rate: slowRate, ru: ru)
                                    }
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
                .background(Color(.systemGroupedBackground))
            }
            .navigationTitle(ru ? "Справочник грамматики" : "语法速查宝典")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(ru ? "Готово" : "完成") {
                        speech.stop()
                        dismiss()
                    }
                }
            }
            .onDisappear { speech.stop() }
        }
    }

    private var searchHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                ru ? "Поиск: падеж, с, по, идти, вид..." : "秒搜：四格 / 前置词 / с / идти / 完成体...",
                text: $query
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }

    private var categoryStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryPill(title: ru ? "Все" : "全部", icon: "sparkles", isSelected: selectedCategory == nil) {
                    selectCategory(nil)
                }
                ForEach(GrammarCheatCategory.allCases) { cat in
                    categoryPill(
                        title: ru ? cat.titleRu : cat.titleZh,
                        icon: cat.iconName,
                        isSelected: selectedCategory == cat
                    ) {
                        selectCategory(cat)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
        }
    }

    private func selectCategory(_ cat: GrammarCheatCategory?) {
        #if canImport(UIKit)
        if AppPreferencesStore.load().hapticsEnabled {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        #endif
        withAnimation(.snappy(duration: 0.2)) {
            selectedCategory = cat
        }
    }

    private func categoryPill(title: String, icon: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(
                    isSelected ? Color("PangyiAccent") : Color(.secondarySystemGroupedBackground),
                    in: Capsule()
                )
        }
        .buttonStyle(.plain)
    }
}

private struct GrammarCheatCardView: View {
    let card: GrammarCheatCard
    let ru: Bool
    let isSpeaking: Bool
    let onSpeak: () -> Void
    let onSpeakSlow: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedCard = false

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .center, spacing: 8) {
                Text(card.badge)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(Color("PangyiAccent"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                Spacer()
                Text(ru ? card.category.titleRu : card.category.titleZh)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                Button {
                    #if canImport(UIKit)
                    let lines = card.rows.map { "\($0.label): \($0.value)" }.joined(separator: "\n")
                    let note = "【\(card.titleZh)】\n\(lines)\n例句：\(card.exampleRuStressed)（\(card.exampleZh)）\n考点：\(card.examTipZh)"
                    UIPasteboard.general.string = note
                    if AppPreferencesStore.load().hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    #endif
                    copiedCard = true
                } label: {
                    Image(systemName: copiedCard ? "checkmark" : "doc.on.doc")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(copiedCard ? .green : .secondary)
                        .padding(6)
                        .background((copiedCard ? Color.green : Color.secondary).opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(ru ? card.titleRu : card.titleZh)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text(ru ? card.summaryRu : card.summaryZh)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 6) {
                ForEach(card.rows) { row in
                    HStack(alignment: .top, spacing: 10) {
                        Text(row.label)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 112, alignment: .leading)
                        Text(row.value)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.primary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }

            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    StressedRussianText(card.exampleRuStressed)
                        .font(.subheadline.weight(.semibold))
                    Text(card.exampleZh)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                HStack(spacing: 6) {
                    Button(action: onSpeakSlow) {
                        Text("0.7×")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    Button(action: onSpeak) {
                        Image(systemName: isSpeaking ? "speaker.wave.3.fill" : "speaker.wave.2.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 34, height: 34)
                            .background(Color("PangyiAccent"), in: Circle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(10)
            .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.14 : 0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lightbulb.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.top, 1)
                Text(card.examTipZh)
                    .font(.caption)
                    .foregroundStyle(.primary.opacity(0.88))
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.06), lineWidth: 0.7)
        )
    }
}
