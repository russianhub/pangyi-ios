import SwiftUI
import PhotosUI
import Vision
import UIKit
import PDFKit
import UniformTypeIdentifiers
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

// MARK: - 1. mock (旗舰模拟考试中心 · 含高考俄语 2010–2026 & 原卷直览)

struct MockExamView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession

    let initialCategory: ExamPaperCategory?
    let screenIdentifier: String
    let customTitle: String?

    @State private var selectedCategory: ExamPaperCategory?
    @State private var selectedYear: Int? = nil
    @State private var selectedProvince: String? = nil
    @State private var searchText: String = ""
    @State private var activeExamPaper: ExamPaper?
    @State private var activeReaderPaper: ExamPaper?
    @State private var importedIDs: Set<String> = ExamLocalPDFStore.importedPaperIDs()
    @Environment(\.colorScheme) private var colorScheme

    init(
        ru: Bool,
        api: APIClient,
        session: ExamsSession,
        initialCategory: ExamPaperCategory? = nil,
        screenIdentifier: String = "screen.mock",
        customTitle: String? = nil
    ) {
        self.ru = ru
        self.api = api
        self.session = session
        self.initialCategory = initialCategory
        self.screenIdentifier = screenIdentifier
        self.customTitle = customTitle
        _selectedCategory = State(initialValue: initialCategory)
    }

    private var filteredPapers: [ExamPaper] {
        ExamPaperCatalog.filter(
            category: selectedCategory,
            year: selectedYear,
            province: selectedProvince,
            searchText: searchText
        )
    }

    private var gaokaoPaperCount: Int {
        ExamPaperCatalog.allPapers.filter { $0.category == .gaokao }.count
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 14) {
                flagshipHeroBanner
                categoryBar
                filterStripCard
                searchBoxRow

                HStack {
                    Text(
                        ru
                            ? "Найдено вариантов: \(filteredPapers.count)"
                            : "共筛选出 \(filteredPapers.count) 套试卷"
                    )
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    Spacer()
                    if selectedCategory != nil || selectedYear != nil || selectedProvince != nil || !searchText.isEmpty {
                        Button(ru ? "Сбросить фильтры" : "重置筛选") {
                            withAnimation(.snappy) {
                                selectedCategory = nil
                                selectedYear = nil
                                selectedProvince = nil
                                searchText = ""
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                    }
                }
                .padding(.horizontal, 4)

                if filteredPapers.isEmpty {
                    emptyFilterState
                } else {
                    ForEach(filteredPapers) { paper in
                        ExamPaperCardView(
                            paper: paper,
                            ru: ru,
                            questionCount: ExamPaperCatalog.resolvedQuestions(for: paper, in: session.course).count,
                            hasLocalPDF: importedIDs.contains(paper.id),
                            onStartExam: { activeExamPaper = paper },
                            onViewOriginal: { activeReaderPaper = paper }
                        )
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(customTitle ?? (ru ? "Экзамены и Гаокао" : "模拟考试 · 高考专区"))
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier(screenIdentifier)
        .fullScreenCover(item: $activeExamPaper) { paper in
            InteractivePaperExamView(
                paper: paper,
                questions: ExamPaperCatalog.resolvedQuestions(for: paper, in: session.course),
                ru: ru,
                session: session
            )
        }
        .sheet(item: $activeReaderPaper, onDismiss: {
            importedIDs = ExamLocalPDFStore.importedPaperIDs()
        }) { paper in
            OriginalPaperReaderView(
                paper: paper,
                questions: ExamPaperCatalog.resolvedQuestions(for: paper, in: session.course),
                ru: ru,
                onStartExam: {
                    activeReaderPaper = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                        activeExamPaper = paper
                    }
                }
            )
        }
        .onAppear {
            session.loadIfNeeded(using: api)
            importedIDs = ExamLocalPDFStore.importedPaperIDs()
        }
    }

    private var flagshipHeroBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "graduationcap.fill")
                            .font(.caption.weight(.bold))
                        Text(ru ? "Флагманский экзаменационный центр" : "高考俄语 2010–2026 · 全省市模考大厅")
                            .font(.caption.weight(.bold))
                    }
                    .foregroundStyle(.white.opacity(0.92))

                    Text(ru ? "Гаокао, провинции, ТРКИ и авторские тесты" : "在线计时机考 · 原卷高清直览")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Button {
                    withAnimation(.snappy) {
                        selectedCategory = (selectedCategory == .gaokao) ? nil : .gaokao
                    }
                } label: {
                    Text(selectedCategory == .gaokao ? (ru ? "Все" : "全部试卷") : (ru ? "Гаокао" : "直达高考"))
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Color.white.opacity(0.22), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 10) {
                heroStatPill(value: "\(ExamPaperCatalog.allPapers.count)", label: ru ? "Вариантов" : "套完整试卷")
                heroStatPill(value: "2010–26", label: ru ? "Гаокао (\(gaokaoPaperCount))" : "高考17年全覆盖")
                heroStatPill(value: "\(session.course?.questions.count ?? 144)", label: ru ? "Офлайн-заданий" : "离线精选真考点")
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.11, green: 0.34, blue: 0.78),
                    Color(red: 0.06, green: 0.56, blue: 0.62)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .shadow(color: Color("PangyiAccent").opacity(colorScheme == .dark ? 0.25 : 0.18), radius: 14, y: 6)
    }

    private func heroStatPill(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.white)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.84))
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var categoryBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(nil, title: ru ? "Все" : "全部", icon: "square.grid.2x2.fill")
                ForEach(ExamPaperCategory.allCases) { cat in
                    categoryChip(cat, title: cat.title(ru: ru), icon: cat.systemImage)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func categoryChip(_ cat: ExamPaperCategory?, title: String, icon: String) -> some View {
        let active = selectedCategory == cat
        return Button {
            withAnimation(.snappy) { selectedCategory = cat }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
                Text(title)
                    .font(.caption.weight(.semibold))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                Capsule().fill(active ? Color("PangyiAccent") : Color(.secondarySystemGroupedBackground))
            )
            .foregroundStyle(active ? .white : .primary)
            .overlay(
                Capsule().stroke(active ? Color.clear : Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var filterStripCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 年份时间轴（2026 -> 2010）
            HStack(spacing: 6) {
                Image(systemName: "calendar")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color("PangyiAccent"))
                Text(ru ? "Год" : "年份")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterMiniPill(title: ru ? "Все" : "全部", active: selectedYear == nil) {
                            selectedYear = nil
                        }
                        ForEach(ExamPaperCatalog.availableYears, id: \.self) { yr in
                            filterMiniPill(title: "\(yr)", active: selectedYear == yr) {
                                selectedYear = (selectedYear == yr) ? nil : yr
                            }
                        }
                    }
                }
            }

            Divider()

            // 省份/城市筛选
            HStack(spacing: 6) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color("PangyiAccent"))
                Text(ru ? "Регион" : "省市")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        filterMiniPill(title: ru ? "Все" : "全部", active: selectedProvince == nil) {
                            selectedProvince = nil
                        }
                        ForEach(ExamPaperCatalog.availableProvinces, id: \.self) { prov in
                            filterMiniPill(title: prov, active: selectedProvince == prov) {
                                selectedProvince = (selectedProvince == prov) ? nil : prov
                            }
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func filterMiniPill(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { action() }
        } label: {
            Text(title)
                .font(.caption2.weight(active ? .bold : .medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(active ? Color("PangyiAccent").opacity(0.18) : Color(.tertiarySystemGroupedBackground))
                )
                .foregroundStyle(active ? Color("PangyiAccent") : .primary)
        }
        .buttonStyle(.plain)
    }

    private var searchBoxRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                ru ? "Поиск по году, провинции или экзамену…" : "搜索年份、省份、城市（如 2024 / 黑龙江 / 上海 / 考研）",
                text: $searchText
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var emptyFilterState: some View {
        VStack(spacing: 10) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(ru ? "Нет подходящих вариантов" : "当前筛选条件下暂无匹配试卷")
                .font(.subheadline.weight(.semibold))
            Button(ru ? "Показать все" : "显示全部试卷") {
                selectedCategory = nil
                selectedYear = nil
                selectedProvince = nil
                searchText = ""
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - 试卷卡片组件

private struct ExamPaperCardView: View {
    let paper: ExamPaper
    let ru: Bool
    let questionCount: Int
    let hasLocalPDF: Bool
    let onStartExam: () -> Void
    let onViewOriginal: () -> Void

    private var sourceColor: Color {
        switch paper.sourceKind {
        case .pangyiOriginal: return Color(red: 0.49, green: 0.28, blue: 0.86)
        case .officialPublicDemo: return Color(red: 0.04, green: 0.58, blue: 0.56)
        case .officialArchive: return Color(red: 0.15, green: 0.44, blue: 0.88)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            // 顶部元数据标签行
            HStack(spacing: 6) {
                Text("\(paper.year)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                    .foregroundStyle(Color("PangyiAccent"))

                Text(paper.regionDisplay)
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.orange.opacity(0.14), in: Capsule())
                    .foregroundStyle(.orange)

                Spacer()

                Text(hasLocalPDF ? (ru ? "PDF привязан" : "已绑原卷PDF") : paper.sourceKind.badge(ru: ru))
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((hasLocalPDF ? Color.green : sourceColor).opacity(0.14), in: Capsule())
                    .foregroundStyle(hasLocalPDF ? .green : sourceColor)
            }

            // 标题与考试时间
            VStack(alignment: .leading, spacing: 4) {
                Text(paper.title(ru: ru))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Label(paper.examDateText, systemImage: "clock.badge.checkmark")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // 考试规格与计分提示
            HStack(spacing: 12) {
                Label("\(paper.durationMinutes) \(ru ? "мин" : "分钟")", systemImage: "timer")
                Label("\(ru ? "Макс." : "满分") \(paper.totalScore)", systemImage: "star.circle")
                Label("\(questionCount) \(ru ? "вопр." : "道机考题")", systemImage: "list.bullet.clipboard")
            }
            .font(.caption2.weight(.medium))
            .foregroundStyle(.secondary)

            Text(paper.scoringRuleNote)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(.tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

            // 双模式按钮：软件内答题 vs 直接观看原卷
            HStack(spacing: 10) {
                Button(action: onStartExam) {
                    Label(ru ? "Решать в приложении" : "进入机考答题", systemImage: "pencil.and.list.clipboard")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            LinearGradient(
                                colors: [Color(red: 0.13, green: 0.42, blue: 0.88), Color(red: 0.05, green: 0.60, blue: 0.62)],
                                startPoint: .leading,
                                endPoint: .trailing
                            ),
                            in: RoundedRectangle(cornerRadius: 13, style: .continuous)
                        )
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button(action: onViewOriginal) {
                    Label(ru ? "Смотреть бланк" : "直接观看原卷", systemImage: "doc.text.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .fill(Color("PangyiAccent").opacity(0.11))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(Color("PangyiAccent").opacity(0.28), lineWidth: 1)
                        )
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.04), radius: 8, y: 3)
    }
}

// MARK: - 沉浸式在线机考视图（倒计时 + 答题卡抽屉 + 即时判分诊断）

struct InteractivePaperExamView: View {
    let paper: ExamPaper
    let questions: [ExamQuestion]
    let ru: Bool
    @ObservedObject var session: ExamsSession

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var currentIndex: Int = 0
    @State private var answers: [String: Int] = [:]
    @State private var flaggedIDs: Set<String> = []
    @State private var startDate = Date()
    @State private var showingAnswerSheet = false
    @State private var isSubmitted = false
    @State private var submittedElapsed = "00:00"
    @State private var showWrongOnly = false
    @State private var savedMistakesConfirmed = false

    private var answeredCount: Int {
        questions.filter { answers[$0.id] != nil }.count
    }

    private var correctCount: Int {
        questions.filter { answers[$0.id] == $0.correctIndex }.count
    }

    private func remainingText(now: Date) -> String {
        let total = paper.durationMinutes * 60
        let elapsed = max(0, Int(now.timeIntervalSince(startDate)))
        let rem = max(0, total - elapsed)
        return String(format: "%02d:%02d", rem / 60, rem % 60)
    }

    private func elapsedText(now: Date) -> String {
        let elapsed = max(0, Int(now.timeIntervalSince(startDate)))
        return String(format: "%02d:%02d", elapsed / 60, elapsed % 60)
    }

    var body: some View {
        NavigationStack {
            Group {
                if isSubmitted {
                    resultReportView
                } else if questions.isEmpty {
                    ContentUnavailableView(
                        ru ? "Задания загружаются" : "题库加载中",
                        systemImage: "doc.text",
                        description: Text(ru ? "Попробуйте ещё раз через секунду." : "请返回重试。")
                    )
                } else {
                    activeExamBody
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(paper.regionDisplay + " · \(paper.year)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Выйти" : "退出") {
                        speech.stop()
                        dismiss()
                    }
                }
                if !isSubmitted {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            showingAnswerSheet = true
                        } label: {
                            Label(ru ? "Бланк" : "答题卡", systemImage: "square.grid.3x3.fill")
                        }
                    }
                }
            }
            .sheet(isPresented: $showingAnswerSheet) {
                answerSheetDrawer
            }
            .onDisappear { speech.stop() }
        }
    }

    private var activeExamBody: some View {
        let q = questions[min(currentIndex, questions.count - 1)]
        let progress = questions.isEmpty ? 0 : Double(answeredCount) / Double(questions.count)

        return VStack(spacing: 0) {
            // 顶部实时倒计时与进度条
            VStack(spacing: 8) {
                HStack {
                    TimelineView(.periodic(from: startDate, by: 1)) { ctx in
                        Label(remainingText(now: ctx.date), systemImage: "timer")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(.orange)
                    }
                    Spacer()
                    Text("\(currentIndex + 1) / \(questions.count)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                    Spacer()
                    Text(ru ? "Отвечено: \(answeredCount)" : "已答 \(answeredCount)/\(questions.count)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: progress)
                    .tint(Color("PangyiAccent"))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 题号 + 考点 + 标记按钮
                    HStack {
                        Text(ru ? "Вопрос №\(currentIndex + 1) · \(q.topicLabel(ru: ru))" : "第 \(currentIndex + 1) 题 · \(q.topicLabel(ru: ru))")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))

                        Spacer()

                        Button {
                            _ = speech.speakRussian(q.promptRu, lineID: q.id, ru: ru)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.subheadline)
                                .foregroundStyle(Color("PangyiAccent"))
                                .padding(8)
                                .background(Color("PangyiAccent").opacity(0.12), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if flaggedIDs.contains(q.id) {
                                flaggedIDs.remove(q.id)
                            } else {
                                flaggedIDs.insert(q.id)
                            }
                        } label: {
                            Label(
                                flaggedIDs.contains(q.id) ? (ru ? "Отмечено" : "已标存疑") : (ru ? "Отметить" : "标记存疑"),
                                systemImage: flaggedIDs.contains(q.id) ? "flag.fill" : "flag"
                            )
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(flaggedIDs.contains(q.id) ? Color.orange.opacity(0.18) : Color(.tertiarySystemGroupedBackground))
                            )
                            .foregroundStyle(flaggedIDs.contains(q.id) ? .orange : .secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    // 听力模拟播放条（当题目属于听力情景时展示）
                    if q.topic == "listening" {
                        HStack(spacing: 12) {
                            Button {
                                _ = speech.speakRussian(q.promptRu, lineID: q.id, ru: ru)
                            } label: {
                                Image(systemName: "play.circle.fill")
                                    .font(.system(size: 36))
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(ru ? "Аудирование · Прослушать диалог" : "听力原音模拟 · 点击播报俄语对话")
                                    .font(.subheadline.weight(.bold))
                                Text(ru ? "Офлайн-синтез русской речи с ударениями" : "离线俄语朗读引擎 · 听完直接选出正确答案")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                speech.stop()
                            } label: {
                                Image(systemName: "stop.circle")
                                    .font(.title3)
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .background(Color("PangyiAccent").opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    // 题干卡片（重音高亮）
                    VStack(alignment: .leading, spacing: 8) {
                        StressedRussianText(q.promptRu)
                            .font(q.topic == "reading" ? .body.weight(.medium) : .title3.weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                        Text(q.promptZh)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 四个选项卡片
                    VStack(spacing: 10) {
                        ForEach(Array(q.options.enumerated()), id: \.offset) { idx, opt in
                            let selected = answers[q.id] == idx
                            let letter = ["A", "B", "C", "D"][min(idx, 3)]
                            Button {
                                answers[q.id] = idx
                                session.recordAnswer(questionID: q.id, isCorrect: idx == q.correctIndex)
                                MockExamDraftStore.save(answers)
                            } label: {
                                HStack(spacing: 12) {
                                    Text(letter)
                                        .font(.subheadline.weight(.bold))
                                        .frame(width: 30, height: 30)
                                        .background(
                                            Circle().fill(selected ? Color("PangyiAccent") : Color(.tertiarySystemGroupedBackground))
                                        )
                                        .foregroundStyle(selected ? .white : .primary)

                                    StressedRussianText(opt)
                                        .font(.body.weight(selected ? .semibold : .regular))
                                        .foregroundStyle(.primary)
                                        .frame(maxWidth: .infinity, alignment: .leading)

                                    if selected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(Color("PangyiAccent"))
                                    }
                                }
                                .padding(14)
                                .background(
                                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                                        .fill(selected ? Color("PangyiAccent").opacity(0.11) : Color(.secondarySystemGroupedBackground))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 15, style: .continuous)
                                        .stroke(selected ? Color("PangyiAccent") : Color.primary.opacity(0.06), lineWidth: selected ? 1.5 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }

            // 底部翻题与交卷栏
            HStack(spacing: 12) {
                Button {
                    withAnimation(.snappy) { currentIndex = max(0, currentIndex - 1) }
                } label: {
                    Label(ru ? "Назад" : "上一题", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(currentIndex == 0)
                .buttonStyle(.plain)

                if currentIndex < questions.count - 1 {
                    Button {
                        withAnimation(.snappy) { currentIndex = min(questions.count - 1, currentIndex + 1) }
                    } label: {
                        HStack {
                            Text(ru ? "Далее" : "下一题")
                            Image(systemName: "chevron.right")
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(Color("PangyiAccent"), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    submittedElapsed = elapsedText(now: Date())
                    MockExamDraftStore.clear()
                    MockExamTimerStore.clear()
                    withAnimation(.snappy) { isSubmitted = true }
                } label: {
                    Label(ru ? "Сдать" : "交卷", systemImage: "checkmark.seal.fill")
                        .font(.subheadline.weight(.bold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(Color.green, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("mock.submitExam")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemGroupedBackground))
        }
    }

    private var answerSheetDrawer: some View {
        NavigationStack {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 12) {
                    ForEach(Array(questions.enumerated()), id: \.element.id) { idx, q in
                        let isAnswered = answers[q.id] != nil
                        let isFlagged = flaggedIDs.contains(q.id)
                        let isCurrent = idx == currentIndex
                        Button {
                            currentIndex = idx
                            showingAnswerSheet = false
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Text("\(idx + 1)")
                                    .font(.headline.monospacedDigit())
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 48)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(isAnswered ? Color("PangyiAccent") : Color(.secondarySystemGroupedBackground))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(isCurrent ? Color.orange : Color.clear, lineWidth: 2)
                                    )
                                    .foregroundStyle(isAnswered ? .white : .primary)

                                if isFlagged {
                                    Image(systemName: "flag.fill")
                                        .font(.system(size: 10))
                                        .foregroundStyle(.orange)
                                        .padding(4)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Бланк ответов" : "答题卡（点击跳题）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Закрыть" : "关闭") { showingAnswerSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var resultReportView: some View {
        let rate = questions.isEmpty ? 0 : Int((Double(correctCount) / Double(questions.count)) * 100)
        let wrongList = questions.filter { answers[$0.id] != $0.correctIndex }
        let displayed = showWrongOnly ? wrongList : questions

        return ScrollView {
            VStack(spacing: 16) {
                // 成绩诊断头卡
                VStack(spacing: 12) {
                    Text(paper.title(ru: ru))
                        .font(.headline.weight(.bold))
                        .multilineTextAlignment(.center)
                    HStack(spacing: 24) {
                        VStack(spacing: 4) {
                            Text("\(rate)%")
                                .font(.system(size: 36, weight: .heavy, design: .rounded))
                                .foregroundStyle(rate >= 80 ? .green : (rate >= 60 ? .orange : .red))
                            Text(ru ? "Точность" : "正确率")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        VStack(spacing: 4) {
                            Text("\(correctCount)/\(questions.count)")
                                .font(.title2.weight(.bold).monospacedDigit())
                            Text(ru ? "Верных" : "答对题数")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        VStack(spacing: 4) {
                            Text(submittedElapsed)
                                .font(.title2.weight(.bold).monospacedDigit())
                            Text(ru ? "Время" : "用时")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    if !wrongList.isEmpty {
                        Button {
                            for q in wrongList {
                                session.recordAnswer(questionID: q.id, isCorrect: false)
                            }
                            savedMistakesConfirmed = true
                        } label: {
                            Label(
                                savedMistakesConfirmed
                                    ? (ru ? "Ошибки сохранены" : "已将 \(wrongList.count) 道错题存入错题本")
                                    : (ru ? "Сохранить ошибки (\(wrongList.count))" : "一键将 \(wrongList.count) 道错题记入错题本"),
                                systemImage: savedMistakesConfirmed ? "checkmark.circle.fill" : "tray.and.arrow.down.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                Picker("", selection: $showWrongOnly) {
                    Text(ru ? "Все (\(questions.count))" : "全部解析 (\(questions.count))").tag(false)
                    Text(ru ? "Только ошибки (\(wrongList.count))" : "仅看错题 (\(wrongList.count))").tag(true)
                }
                .pickerStyle(.segmented)

                ForEach(Array(displayed.enumerated()), id: \.element.id) { idx, q in
                    let picked = answers[q.id]
                    let isRight = picked == q.correctIndex
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("\(idx + 1). \(q.topicLabel(ru: ru))")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color("PangyiAccent"))
                            Spacer()
                            Label(
                                isRight ? (ru ? "Верно" : "答对") : (ru ? "Ошибка" : "答错"),
                                systemImage: isRight ? "checkmark.circle.fill" : "xmark.circle.fill"
                            )
                            .font(.caption.weight(.bold))
                            .foregroundStyle(isRight ? .green : .red)
                        }
                        StressedRussianText(q.promptRu)
                            .font(.body.weight(.semibold))
                        if let picked, picked != q.correctIndex, q.options.indices.contains(picked) {
                            Text((ru ? "Ваш ответ: " : "你的选择：") + q.options[picked])
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.red)
                        }
                        if q.options.indices.contains(q.correctIndex) {
                            Text((ru ? "Правильный ответ: " : "正确答案：") + q.options[q.correctIndex])
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.green)
                        }
                        Text(q.explanation(ru: ru))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(16)
        }
    }
}

// MARK: - 原卷直览模式（纸质排版原卷 + 一键显隐答案 + 本地 PDF 导入与 PDFKit 高清阅读）

struct OriginalPaperReaderView: View {
    let paper: ExamPaper
    let questions: [ExamQuestion]
    let ru: Bool
    let onStartExam: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showAnswers = false
    @State private var viewMode: Int = 0 // 0 = 排版原卷, 1 = 本地导入PDF
    @State private var localPDFURL: URL?
    @State private var showingPDFImporter = false
    @State private var importErrorMessage: String?
    @State private var exportedPDFURL: URL?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if localPDFURL != nil {
                    Picker("", selection: $viewMode) {
                        Text(ru ? "Бланк (вёрстка)" : "高清排版原卷").tag(0)
                        Text(ru ? "Импортированный PDF" : "本地导入原卷 PDF").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemGroupedBackground))
                }

                if viewMode == 1, let pdfURL = localPDFURL {
                    PDFKitPaperView(url: pdfURL)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    formattedPaperScrollView
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Оригинал экзамена" : "原卷直览")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    if viewMode == 0 {
                        Button {
                            withAnimation(.snappy) { showAnswers.toggle() }
                        } label: {
                            Label(
                                showAnswers ? (ru ? "Скрыть ответы" : "隐藏答案") : (ru ? "Показать ответы" : "显示答案"),
                                systemImage: showAnswers ? "eye.slash.fill" : "eye.fill"
                            )
                            .font(.caption.weight(.semibold))
                        }
                    }
                    Button {
                        showingPDFImporter = true
                    } label: {
                        Image(systemName: "doc.badge.plus")
                    }
                }
            }
            .fileImporter(
                isPresented: $showingPDFImporter,
                allowedContentTypes: [.pdf],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let picked = urls.first else { return }
                    do {
                        let saved = try ExamLocalPDFStore.savePDF(from: picked, for: paper.id)
                        localPDFURL = saved
                        viewMode = 1
                        importErrorMessage = nil
                    } catch {
                        importErrorMessage = error.localizedDescription
                    }
                case .failure(let err):
                    importErrorMessage = err.localizedDescription
                }
            }
            .onAppear {
                localPDFURL = ExamLocalPDFStore.localPDFURL(for: paper.id)
            }
        }
    }

    private var formattedPaperScrollView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // 仿纸质真题卷头
                VStack(spacing: 8) {
                    Text(paper.sourceKind.badge(ru: ru))
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                        .foregroundStyle(Color("PangyiAccent"))

                    Text(paper.title(ru: ru))
                        .font(.title3.weight(.heavy))
                        .multilineTextAlignment(.center)

                    Text("\(paper.regionDisplay) · \(paper.examDateText)")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)

                    HStack(spacing: 16) {
                        Text(ru ? "Время: \(paper.durationMinutes) мин" : "考试时间：\(paper.durationMinutes) 分钟")
                        Text(ru ? "Макс.: \(paper.totalScore) б." : "满分：\(paper.totalScore) 分")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.primary)

                    // 模拟装订线
                    HStack {
                        Rectangle().fill(Color.secondary.opacity(0.35)).frame(height: 1)
                        Text(ru ? "ЛИНИЯ СГИБА · \(paper.year)" : "密 封 线 · \(paper.year)")
                            .font(.caption2.monospaced())
                            .foregroundStyle(.secondary)
                        Rectangle().fill(Color.secondary.opacity(0.35)).frame(height: 1)
                    }
                    .padding(.top, 4)

                    Text(paper.scoringRuleNote)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if !paper.applicableProvinces.isEmpty {
                        Text((ru ? "Регионы: " : "适用地区：") + paper.applicableProvinces.joined(separator: ru ? ", " : "、"))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                // 快捷操作条：开始机考 / 导入本地原卷 PDF / 打开官方样卷
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Button(action: onStartExam) {
                            Label(ru ? "Перейти к тесту" : "切换为软件内答题", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                        }
                        .buttonStyle(.borderedProminent)

                        Button {
                            showingPDFImporter = true
                        } label: {
                            Label(
                                localPDFURL == nil ? (ru ? "Привязать PDF" : "导入本地原卷PDF") : (ru ? "Заменить PDF" : "更换原卷PDF"),
                                systemImage: "arrow.down.doc.fill"
                            )
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.bordered)
                    }

                    HStack(spacing: 10) {
                        Button {
                            exportedPDFURL = ExamPaperPDFExporter.exportA4PDF(
                                paper: paper,
                                questions: questions,
                                includeAnswers: showAnswers,
                                ru: ru
                            )
                        } label: {
                            Label(
                                showAnswers
                                    ? (ru ? "Сформировать A4 PDF (с ответами)" : "生成 A4 打印版 PDF（含答案）")
                                    : (ru ? "Сформировать A4 PDF (бланк)" : "生成 A4 打印版 PDF（纯净卷）"),
                                systemImage: "printer.fill"
                            )
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color("PangyiAccent").opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .foregroundStyle(Color("PangyiAccent"))
                        }
                        .buttonStyle(.plain)

                        if let exportURL = exportedPDFURL {
                            ShareLink(item: exportURL) {
                                Label(ru ? "Поделиться / Печать" : "分享 / 打印", systemImage: "square.and.arrow.up")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(Color.green, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                        }
                    }

                    if let officialStr = paper.officialPDFURL, let officialURL = URL(string: officialStr) {
                        Link(destination: officialURL) {
                            Label(ru ? "Открыть официальный PDF СПбГУ" : "前往圣彼得堡大学 (SPbU) 官方原卷 PDF 页面", systemImage: "safari.fill")
                                .font(.caption.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Color.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .foregroundStyle(.teal)
                        }
                    }

                    if let err = importErrorMessage {
                        Text(err).font(.caption).foregroundStyle(.red)
                    }
                }

                // 试卷结构总览
                VStack(alignment: .leading, spacing: 10) {
                    Text(ru ? "Структура экзамена" : "试卷结构与分值分布")
                        .font(.headline.weight(.bold))
                    ForEach(paper.sections) { sec in
                        HStack(alignment: .top, spacing: 10) {
                            Text(sec.partLabel)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                                .foregroundStyle(Color("PangyiAccent"))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(ru ? sec.titleRu : sec.titleZh)
                                        .font(.subheadline.weight(.semibold))
                                    Spacer()
                                    Text(ru ? "\(sec.score) б. · \(sec.questionCount) вопр." : "\(sec.score) 分 · \(sec.questionCount) 题")
                                        .font(.caption.weight(.semibold).monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Text(sec.detailZh)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        if sec.id != paper.sections.last?.id { Divider() }
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                // 完整客观题原卷排版预览
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(ru ? "Задания варианта (\(questions.count))" : "核心试题原卷预览（\(questions.count) 题）")
                            .font(.headline.weight(.bold))
                        Spacer()
                        Text(showAnswers ? (ru ? "С ответами" : "已展开解析") : (ru ? "Чистый бланк" : "纯净原卷"))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(showAnswers ? .green : .secondary)
                    }

                    ForEach(Array(questions.enumerated()), id: \.element.id) { idx, q in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top, spacing: 6) {
                                Text("\(idx + 1).")
                                    .font(.subheadline.weight(.bold).monospacedDigit())
                                    .foregroundStyle(Color("PangyiAccent"))
                                VStack(alignment: .leading, spacing: 4) {
                                    StressedRussianText(q.promptRu)
                                        .font(.body.weight(.semibold))
                                    Text(q.promptZh)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(q.options.enumerated()), id: \.offset) { oIdx, opt in
                                    let letter = ["A", "B", "C", "D"][min(oIdx, 3)]
                                    let isCorrect = showAnswers && oIdx == q.correctIndex
                                    HStack(spacing: 6) {
                                        Text("\(letter).")
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(isCorrect ? .green : .secondary)
                                        StressedRussianText(opt)
                                            .font(.subheadline.weight(isCorrect ? .bold : .regular))
                                            .foregroundStyle(isCorrect ? .green : .primary)
                                        if isCorrect {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.caption)
                                                .foregroundStyle(.green)
                                        }
                                    }
                                    .padding(.leading, 18)
                                }
                            }

                            if showAnswers {
                                Text((ru ? "[Разбор] " : "【解析】") + q.explanation(ru: ru))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .padding(.leading, 18)
                            }
                        }
                        if idx < questions.count - 1 { Divider() }
                    }
                }
                .padding(16)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                // 写作题与高分范文
                if let essayZh = paper.essayPromptZh {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(ru ? "Письмо (Сочинение)" : "写作题与高分范文")
                            .font(.headline.weight(.bold))
                        Text(essayZh)
                            .font(.subheadline)
                        if let essayRu = paper.essayPromptRu {
                            Text(essayRu)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if showAnswers, let sample = paper.essaySampleRu {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(ru ? "Образец сочинения:" : "参考高分范文：")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.green)
                                Text(sample)
                                    .font(.subheadline)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        } else if paper.essaySampleRu != nil {
                            Text(ru ? "Нажмите «Показать ответы» вверху, чтобы увидеть образец сочинения." : "点击右上角「显示答案」可查看参考高分范文。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .padding(16)
        }
    }
}

private struct PDFKitPaperView: UIViewRepresentable {
    let url: URL

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = PDFDocument(url: url)
        return view
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document?.documentURL != url {
            uiView.document = PDFDocument(url: url)
        }
    }
}

/// 离线原生 A4 试卷 PDF 生成器（支持 AirPrint 打印、隔空投送、GoodNotes/Notability 手写刷题）
private enum ExamPaperPDFExporter {
    static func exportA4PDF(
        paper: ExamPaper,
        questions: [ExamQuestion],
        includeAnswers: Bool,
        ru: Bool
    ) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // Standard A4 at 72 DPI
        let margin: CGFloat = 44
        let contentWidth = pageRect.width - margin * 2
        let renderer = UIGraphicsPDFRenderer(bounds: pageRect)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 16, weight: .bold),
            .foregroundColor: UIColor.label
        ]
        let subtitleAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: UIColor.secondaryLabel
        ]
        let sectionAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 12.5, weight: .bold),
            .foregroundColor: UIColor(red: 0.10, green: 0.36, blue: 0.78, alpha: 1.0)
        ]
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .regular),
            .foregroundColor: UIColor.label
        ]
        let boldBodyAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
            .foregroundColor: UIColor.label
        ]
        let answerAttrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 10, weight: .medium),
            .foregroundColor: UIColor(red: 0.08, green: 0.52, blue: 0.24, alpha: 1.0)
        ]

        let data = renderer.pdfData { ctx in
            var y: CGFloat = margin
            var pageNumber = 1

            func drawBrandWatermark() {
                let cg = ctx.cgContext
                let watermarkText = "旁译俄语 · Pangyi" as NSString
                let watermarkAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 34, weight: .bold),
                    .foregroundColor: UIColor(red: 0.12, green: 0.36, blue: 0.72, alpha: 0.055)
                ]
                let textSize = watermarkText.size(withAttributes: watermarkAttrs)
                let positions: [CGPoint] = [
                    CGPoint(x: pageRect.width * 0.50, y: pageRect.height * 0.24),
                    CGPoint(x: pageRect.width * 0.50, y: pageRect.height * 0.52),
                    CGPoint(x: pageRect.width * 0.50, y: pageRect.height * 0.80)
                ]
                for pt in positions {
                    cg.saveGState()
                    cg.translateBy(x: pt.x, y: pt.y)
                    cg.rotate(by: -26.0 * .pi / 180.0)
                    watermarkText.draw(
                        at: CGPoint(x: -textSize.width / 2.0, y: -textSize.height / 2.0),
                        withAttributes: watermarkAttrs
                    )
                    cg.restoreGState()
                }

                // 顶部右侧精致品牌角标
                let cornerStamp = "旁译俄语 · Pangyi" as NSString
                let cornerAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9.5, weight: .semibold),
                    .foregroundColor: UIColor(red: 0.12, green: 0.36, blue: 0.72, alpha: 0.55)
                ]
                let cornerSize = cornerStamp.size(withAttributes: cornerAttrs)
                cornerStamp.draw(
                    at: CGPoint(x: pageRect.width - margin - cornerSize.width, y: 18),
                    withAttributes: cornerAttrs
                )
            }

            func beginNewPage() {
                ctx.beginPage()
                drawBrandWatermark()
                y = margin
                let footer = "旁译俄语 · Pangyi  |  \(paper.regionDisplay) · \(paper.year) — 第 \(pageNumber) 页" as NSString
                footer.draw(
                    in: CGRect(x: margin, y: pageRect.height - 28, width: contentWidth, height: 16),
                    withAttributes: subtitleAttrs
                )
                pageNumber += 1
            }

            func ensureSpace(_ needed: CGFloat) {
                if y + needed > pageRect.height - 46 {
                    beginNewPage()
                }
            }

            func drawText(_ text: String, attrs: [NSAttributedString.Key: Any], indent: CGFloat = 0, spacingAfter: CGFloat = 6) {
                let ns = text as NSString
                let maxW = contentWidth - indent
                let bounds = ns.boundingRect(
                    with: CGSize(width: maxW, height: .greatestFiniteMagnitude),
                    options: [.usesLineFragmentOrigin, .usesFontLeading],
                    attributes: attrs,
                    context: nil
                )
                ensureSpace(bounds.height + spacingAfter)
                ns.draw(in: CGRect(x: margin + indent, y: y, width: maxW, height: ceil(bounds.height) + 2), withAttributes: attrs)
                y += ceil(bounds.height) + spacingAfter
            }

            beginNewPage()

            // Header
            drawText(paper.title(ru: ru), attrs: titleAttrs, spacingAfter: 6)
            drawText(
                ru
                    ? "\(paper.regionDisplay)  |  \(paper.examDateText)  |  \(paper.durationMinutes) мин  |  Макс. \(paper.totalScore) б."
                    : "\(paper.regionDisplay)  |  \(paper.examDateText)  |  \(paper.durationMinutes) 分钟  |  满分 \(paper.totalScore) 分",
                attrs: subtitleAttrs,
                spacingAfter: 6
            )
            drawText(
                ru
                    ? "---------------------------------- ЛИНИЯ СГИБА · \(paper.year) ----------------------------------"
                    : "------------------------------------ 密 封 线 · \(paper.year) ------------------------------------",
                attrs: subtitleAttrs,
                spacingAfter: 8
            )
            drawText(paper.scoringRuleNote, attrs: subtitleAttrs, spacingAfter: 12)

            // Sections overview
            drawText(ru ? "Структура экзамена" : "一、试卷结构与分值分布", attrs: sectionAttrs, spacingAfter: 6)
            for sec in paper.sections {
                let secLine = ru
                    ? "\(sec.partLabel) \(sec.titleRu) (\(sec.score) б. / \(sec.questionCount) вопр.): \(sec.detailZh)"
                    : "\(sec.partLabel) \(sec.titleZh)（\(sec.score) 分 / \(sec.questionCount) 题）：\(sec.detailZh)"
                drawText(secLine, attrs: bodyAttrs, indent: 8, spacingAfter: 4)
            }
            y += 8

            // Questions
            drawText(ru ? "Задания варианта (\(questions.count))" : "二、全真试题（共 \(questions.count) 题）", attrs: sectionAttrs, spacingAfter: 8)
            for (idx, q) in questions.enumerated() {
                drawText("\(idx + 1). [\(q.topicLabel(ru: ru))] \(q.promptRu)", attrs: boldBodyAttrs, spacingAfter: 3)
                drawText(q.promptZh, attrs: subtitleAttrs, indent: 14, spacingAfter: 4)
                for (oIdx, opt) in q.options.enumerated() {
                    let letter = ["A", "B", "C", "D"][min(oIdx, 3)]
                    drawText("\(letter). \(opt)", attrs: bodyAttrs, indent: 20, spacingAfter: 2)
                }
                if includeAnswers, q.options.indices.contains(q.correctIndex) {
                    let ansLetter = ["A", "B", "C", "D"][min(max(q.correctIndex, 0), 3)]
                    let ansPrefix = ru ? "[Ответ] " : "【参考答案】"
                    drawText("\(ansPrefix)\(ansLetter). \(q.options[q.correctIndex]) — \(q.explanation(ru: ru))", attrs: answerAttrs, indent: 14, spacingAfter: 6)
                }
                y += 4
            }

            // Essay section
            if let essayZh = paper.essayPromptZh {
                y += 6
                drawText(ru ? "Письмо (Сочинение)" : "三、写作", attrs: sectionAttrs, spacingAfter: 6)
                drawText(essayZh, attrs: bodyAttrs, indent: 8, spacingAfter: 4)
                if let essayRu = paper.essayPromptRu {
                    drawText(essayRu, attrs: subtitleAttrs, indent: 8, spacingAfter: 6)
                }
                if includeAnswers, let sample = paper.essaySampleRu {
                    let sampleTitle = ru ? "[Образец сочинения]" : "【参考高分范文】"
                    drawText("\(sampleTitle)\n\(sample)", attrs: answerAttrs, indent: 8, spacingAfter: 6)
                }
            }
        }

        let safeID = ExamLocalPDFStore.sanitizedPaperID(paper.id)
        let suffix = includeAnswers ? "with-answers" : "clean"
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("Pangyi-\(safeID)-\(suffix).pdf")
        do {
            try data.write(to: outURL, options: .atomic)
            return outURL
        } catch {
            return nil
        }
    }
}

// MARK: - 2. pastPapers (高考俄语 2010–2026 & 历年省市真题档案库)

struct PastPapersView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: ExamsSession

    var body: some View {
        MockExamView(
            ru: ru,
            api: api,
            session: session,
            initialCategory: .gaokao,
            screenIdentifier: "screen.pastPapers",
            customTitle: ru ? "Гаокао 2010–2026" : "高考俄语 2010–2026"
        )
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
    @State private var cheatSheetCategory: GrammarCheatCategory?
    @State private var copiedMistakesExport = false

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
                    HStack(spacing: 10) {
                        Label(
                            ru ? "Всего: \(allItems.count) · Сегодня: \(todayIDs.count)" : "累计错题 \(allItems.count) 道 · 今日新增 \(todayIDs.count) 道",
                            systemImage: "chart.bar.doc.horizontal"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            #if canImport(UIKit)
                            let md = items.enumerated().map { idx, q in
                                "## \(idx + 1). [\(q.examType) · \(q.topicZh)]\n- 题干：\(q.promptRu) \(q.promptZh)\n- 正确解析：\(q.explanationZh)"
                            }.joined(separator: "\n\n")
                            UIPasteboard.general.string = "# 旁译俄语 · 错题复盘笔记\n\n" + md
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            copiedMistakesExport = true
                        } label: {
                            Label(
                                copiedMistakesExport
                                    ? (ru ? "Скопировано ✓" : "已复制笔记 ✓")
                                    : (ru ? "Экспорт MD" : "导出复盘笔记"),
                                systemImage: copiedMistakesExport ? "checkmark.circle.fill" : "square.and.arrow.up"
                            )
                            .font(.caption.weight(.bold))
                            .foregroundStyle(copiedMistakesExport ? .green : Color("PangyiAccent"))
                        }
                        .buttonStyle(.plain)
                    }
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
                                #if canImport(UIKit)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                                }
                                #endif
                                session.markMistakeMastered(questionID: q.id)
                            } else {
                                #if canImport(UIKit)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                                }
                                #endif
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
                        let recommendedCat = RussianGrammarCheatSheet.recommendedCategory(
                            for: "\(q.topic) \(q.promptZh) \(q.explanationZh) \(q.promptRu)"
                        )
                        Button {
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            cheatSheetCategory = recommendedCat
                        } label: {
                            Label(
                                ru ? "Справочник: \(recommendedCat.titleRu)" : "⚡ 速查对应语法：\(recommendedCat.titleZh)",
                                systemImage: "text.book.closed.fill"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.indigo)
                        }
                        .buttonStyle(.bordered)
                        .tint(.indigo)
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
        .sheet(item: $cheatSheetCategory) { cat in
            GrammarCheatSheetSheet(ru: ru, initialCategory: cat)
        }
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
