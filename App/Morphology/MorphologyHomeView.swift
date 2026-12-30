import SwiftUI
import PangyiCore

enum MorphologyTab: String, CaseIterable, Identifiable {
    case forms
    case practice

    var id: String { rawValue }
}

@MainActor
final class MorphologySession: ObservableObject {
    @Published var searchQuery: String = ""
    @Published var kindFilter: MorphologyWordKind? = nil
    @Published var selectedParadigmID: String? = nil
    @Published var viewedParadigmIDs: Set<String> = []

    @Published var selectedPracticeFilter: MorphologyQuestionFilter = .all
    @Published var activeRound: MorphologyPracticeRound? = nil
    @Published var completedRoundsCount: Int = 0
    @Published var answeredQuestionIDs: Set<String> = []
    @Published var correctQuestionIDs: Set<String> = []
    @Published var wrongQuestionIDs: Set<String> = []
    @Published var wrongStressItemIDs: Set<String> = []

    init() {
        let snap = MorphologyProgressStore.load()
        self.selectedParadigmID = snap.lastParadigmID
        if let lastID = snap.lastParadigmID {
            self.viewedParadigmIDs.insert(lastID)
        }
        self.answeredQuestionIDs = snap.answeredQuestionIDs
        self.wrongQuestionIDs = snap.wrongQuestionIDs
        self.wrongStressItemIDs = snap.wrongStressItemIDs
        self.activeRound = MorphologyProgressStore.loadActiveRound()
    }

    func selectParadigm(_ id: String) {
        selectedParadigmID = id
        viewedParadigmIDs.insert(id)
        MorphologyProgressStore.saveLastParadigmID(id)
    }

    func startNewRound(course: MorphologyCourse, filter: MorphologyQuestionFilter? = nil) {
        let targetFilter = filter ?? selectedPracticeFilter
        selectedPracticeFilter = targetFilter
        let next = MorphologyPracticeRound.makeRound(from: course, filter: targetFilter, limit: 10)
        activeRound = next
        MorphologyProgressStore.saveActiveRound(next)
    }

    func startWrongOnlyRound(course: MorphologyCourse) {
        let ids = course.questions.filter { q in
            wrongQuestionIDs.contains(q.id) || (q.kind == .stress && wrongStressItemIDs.contains(q.sourceCaseID ?? q.id))
        }.map(\.id)
        guard !ids.isEmpty else { return }
        let next = MorphologyPracticeRound(
            filter: selectedPracticeFilter,
            questionIDs: ids,
            isWrongOnlyRetry: true
        )
        activeRound = next
        MorphologyProgressStore.saveActiveRound(next)
    }

    func submitOption(id optionID: String, in course: MorphologyCourse) {
        guard var round = activeRound else { return }
        guard round.submitOption(id: optionID, in: course) else { return }
        recordSubmission(round: round, in: course)
    }

    func submitAnswer(_ optionIndex: Int, in course: MorphologyCourse) {
        guard var round = activeRound else { return }
        guard round.submitAnswer(optionIndex, in: course) else { return }
        recordSubmission(round: round, in: course)
    }

    private func recordSubmission(round: MorphologyPracticeRound, in course: MorphologyCourse) {
        if let questionID = round.currentQuestionID,
           let record = round.answersByQuestionID[questionID] {
            let question = course.question(withID: questionID)
            let snap = MorphologyProgressStore.recordAnswer(
                questionID: questionID,
                isCorrect: record.isCorrect,
                isStress: question?.kind == .stress,
                stressTargetID: question?.sourceCaseID ?? questionID
            )
            answeredQuestionIDs = snap.answeredQuestionIDs
            wrongQuestionIDs = snap.wrongQuestionIDs
            wrongStressItemIDs = snap.wrongStressItemIDs
            if record.isCorrect {
                correctQuestionIDs.insert(questionID)
            }
        }
        activeRound = round
        MorphologyProgressStore.saveActiveRound(round)
    }

    func advanceRound() {
        guard var round = activeRound else { return }
        let wasCompleted = round.isCompleted
        guard round.advance() else { return }
        if !wasCompleted && round.isCompleted {
            completedRoundsCount += 1
        }
        activeRound = round
        MorphologyProgressStore.saveActiveRound(round.isCompleted ? nil : round)
    }

    func retryWrongOnly() {
        guard let round = activeRound,
              let retryRound = round.makeWrongOnlyRetryRound() else {
            return
        }
        activeRound = retryRound
        MorphologyProgressStore.saveActiveRound(retryRound)
    }

    func restartRound(course: MorphologyCourse) {
        startNewRound(course: course, filter: selectedPracticeFilter)
    }

    func returnToPracticeSetup() {
        activeRound = nil
        MorphologyProgressStore.saveActiveRound(nil)
    }
}

struct MorphologyHomeView: View {
    let ru: Bool
    let course: MorphologyCourse
    @ObservedObject var session: MorphologySession
    let startWithPractice: Bool

    @State private var selectedTab: MorphologyTab
    @StateObject private var speechPlayer = SpeechPlayer()
    @State private var speechErrorMessage: String? = nil
    @State private var lastSpokenForm: String? = nil
    @State private var showingCaseQuiz = false
    @State private var showingInflectionSprint = false
    @State private var showingVerbMotionQuiz = false
    @State private var showingNumeralQuiz = false
    @Environment(\.colorScheme) private var colorScheme

    init(
        ru: Bool,
        course: MorphologyCourse,
        session: MorphologySession,
        startWithPractice: Bool
    ) {
        self.ru = ru
        self.course = course
        self.session = session
        self.startWithPractice = startWithPractice
        _selectedTab = State(initialValue: startWithPractice ? .practice : .forms)
    }

    private var filteredParadigms: [MorphologyParadigm] {
        course.searchParadigms(query: session.searchQuery, kind: session.kindFilter)
    }

    private var activeParadigm: MorphologyParadigm? {
        if let selectedID = session.selectedParadigmID,
           let matched = filteredParadigms.first(where: { $0.id == selectedID }) {
            return matched
        }
        return filteredParadigms.first
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                headerBanner
                Button {
                    showingInflectionSprint = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "bolt.circle.fill")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .background(
                                LinearGradient(colors: [.purple, Color("PangyiAccent")], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ru ? "Тренажёр падежей и спряжений (32)" : "变格变位极速刷题闯关（32 题专项）")
                                .font(.subheadline.bold())
                                .foregroundStyle(.primary)
                            Text(ru ? "6 падежей · прилагательные · спряжение · виды глагола" : "名词六格 · 形容词配合 · 人称变位 · 动词体 · 即时规则精讲")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("morphology.inflectionSprint")

                HStack(spacing: 10) {
                    Button {
                        showingCaseQuiz = true
                    } label: {
                        Label(ru ? "Тест по падежам (8)" : "格变化小测（8 题）", systemImage: "list.bullet.clipboard")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("morphology.caseQuiz")

                    Button {
                        showingVerbMotionQuiz = true
                    } label: {
                        Label(ru ? "Глаголы движения (6)" : "动词体小测（6 题）", systemImage: "arrow.left.arrow.right")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("morphology.verbMotionQuiz")
                }

                Button {
                    showingNumeralQuiz = true
                } label: {
                    Label(ru ? "Числительные + существительные (8)" : "数词与名词一致小测（8 题 · 错题可重练）", systemImage: "number.circle")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("morphology.numeralQuiz")
                modeSwitcher

                if let error = speechErrorMessage {
                    speechErrorBanner(error)
                }

                if selectedTab == .forms {
                    formsSection
                } else {
                    MorphologyPracticeView(
                        ru: ru,
                        course: course,
                        session: session,
                        onSpeak: speakForm(_:)
                    )
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 28)
        }
        .background(backgroundCanvas.ignoresSafeArea())
        .navigationTitle(ru ? "Ударение и формы" : "重音与词形")
        .accessibilityIdentifier("screen.forms")
        .sheet(isPresented: $showingInflectionSprint) {
            InflectionSprintDrillSheet(ru: ru)
        }
        .sheet(isPresented: $showingCaseQuiz) {
            CaseDeclensionQuizSheet(ru: ru, paradigms: course.paradigms)
        }
        .sheet(isPresented: $showingVerbMotionQuiz) {
            VerbMotionQuizSheet(ru: ru, paradigms: course.paradigms)
        }
        .sheet(isPresented: $showingNumeralQuiz) {
            NumeralNounQuizSheet(ru: ru, paradigms: course.paradigms)
        }
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if session.selectedParadigmID == nil, let first = course.paradigms.first {
                session.selectParadigm(first.id)
            }
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private var backgroundCanvas: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)
            LinearGradient(
                colors: [
                    Color(red: 0.11, green: 0.45, blue: 0.91).opacity(colorScheme == .dark ? 0.34 : 0.18),
                    Color("PangyiAccent").opacity(colorScheme == .dark ? 0.18 : 0.10),
                    Color.clear
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 220)
        }
    }

    private var headerBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(ru ? "Морфология и ударение" : "精校词形与重音训练")
                        .font(.headline)
                        .foregroundStyle(colorScheme == .dark ? .white : Color(red: 0.16, green: 0.14, blue: 0.12))

                    Text(
                        ru
                        ? "\(course.paradigms.count) таблиц форм · \(course.questions.count) контекстных заданий"
                        : "\(course.paradigms.count) 张精校词表 · \(course.questions.count) 道语境练习题"
                    )
                    .font(.subheadline)
                    .foregroundStyle(colorScheme == .dark ? .white.opacity(0.78) : Color(red: 0.36, green: 0.28, blue: 0.20))
                }

                Spacer(minLength: 4)

                Image(systemName: selectedTab == .forms ? "text.book.closed.fill" : "waveform.and.magnifyingglass")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color(red: 0.80, green: 0.27, blue: 0.11))
                    .padding(10)
                    .background(
                        Circle()
                            .fill(colorScheme == .dark ? Color.white.opacity(0.12) : Color.white.opacity(0.75))
                    )
                    .accessibilityHidden(true)
            }

            HStack(spacing: 10) {
                statPill(
                    icon: "book.pages",
                    text: ru
                        ? "Просмотрено \(session.viewedParadigmIDs.count)/\(course.paradigms.count)"
                        : "已看词表 \(session.viewedParadigmIDs.count)/\(course.paradigms.count)"
                )
                statPill(
                    icon: "checkmark.seal.fill",
                    text: ru
                        ? "Отвечено \(session.answeredQuestionIDs.count)/\(course.questions.count)"
                        : "已答题目 \(session.answeredQuestionIDs.count)/\(course.questions.count)"
                )
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color(red: 0.25, green: 0.20, blue: 0.15), Color(red: 0.19, green: 0.16, blue: 0.14)]
                            : [Color(red: 1.00, green: 0.96, blue: 0.86), Color(red: 1.00, green: 0.89, blue: 0.72)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.10) : Color.orange.opacity(0.22),
                    lineWidth: 1
                )
        )
    }

    private func statPill(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .font(.caption.weight(.semibold))
            .foregroundStyle(colorScheme == .dark ? .white.opacity(0.9) : Color(red: 0.38, green: 0.24, blue: 0.12))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(colorScheme == .dark ? Color.white.opacity(0.10) : Color.white.opacity(0.70))
            )
    }

    private var modeSwitcher: some View {
        HStack(spacing: 8) {
            modeButton(
                tab: .forms,
                title: ru ? "Таблицы форм" : "变格与变位",
                icon: "tablecells"
            )
            modeButton(
                tab: .practice,
                title: ru ? "Практика ударения" : "重音与语法练习",
                icon: "sparkles"
            )
        }
        .padding(5)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func modeButton(tab: MorphologyTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                selectedTab = tab
            }
        } label: {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isSelected ? Color("PangyiAccent") : Color.clear)
                )
        }
        .buttonStyle(.plain)
    }

    private func speechErrorBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.slash.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.primary)
            Spacer(minLength: 4)
            Button {
                speechErrorMessage = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(ru ? "Закрыть" : "关闭提示")
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.orange.opacity(colorScheme == .dark ? 0.18 : 0.12))
        )
    }

    private var formsSection: some View {
        VStack(spacing: 14) {
            searchAndFilterBar

            if filteredParadigms.isEmpty {
                emptySearchCard
            } else {
                paradigmSelectorStrip

                if let paradigm = activeParadigm {
                    MorphologyParadigmDetailCard(
                        paradigm: paradigm,
                        ru: ru,
                        lastSpokenForm: lastSpokenForm,
                        onSpeak: speakForm(_:)
                    )
                }
            }
        }
    }

    private var searchAndFilterBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)

                TextField(
                    ru ? "Поиск по слову, форме или переводу..." : "搜原形、变格变位词形或中文释义（如 замок / 城堡）",
                    text: $session.searchQuery
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("morphology.search")

                if !session.searchQuery.isEmpty {
                    Button {
                        session.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ru ? "Очистить поиск" : "清空搜索")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )

            HStack(spacing: 8) {
                kindFilterChip(title: ru ? "Все (\(course.paradigms.count))" : "全部 (\(course.paradigms.count))", kind: nil)
                kindFilterChip(
                    title: ru ? "Существительные" : "名词 (6)",
                    kind: .noun
                )
                kindFilterChip(
                    title: ru ? "Глаголы" : "动词 (6)",
                    kind: .verb
                )
                Spacer(minLength: 0)
            }
        }
    }

    private func kindFilterChip(title: String, kind: MorphologyWordKind?) -> some View {
        let isSelected = session.kindFilter == kind
        return Button {
            session.kindFilter = kind
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .foregroundStyle(isSelected ? .white : .primary)
                .background(
                    Capsule()
                        .fill(isSelected ? Color("PangyiAccent") : Color(.secondarySystemGroupedBackground))
                )
        }
        .buttonStyle(.plain)
    }

    private var emptySearchCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text(ru ? "Совпадений не найдено" : "未找到匹配的词表或词形")
                .font(.headline)
            Text(ru ? "Попробуйте ввести слово без ударения или значение." : "可尝试输入不带重音的俄语词形，或中文释义。")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private var paradigmSelectorStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ru ? "Выберите таблицу" : "选择精校词表")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(ru ? "Найдено: \(filteredParadigms.count)" : "匹配 \(filteredParadigms.count) 张")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 145), spacing: 10)],
                spacing: 10
            ) {
                ForEach(filteredParadigms) { paradigm in
                    let isSelected = activeParadigm?.id == paradigm.id
                    Button {
                        session.selectParadigm(paradigm.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(paradigm.stressedLemma)
                                    .font(.headline)
                                    .foregroundStyle(isSelected ? .white : .primary)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                                Text(paradigm.kind == .noun ? (ru ? "сущ." : "名") : (paradigm.kind == .verb ? (ru ? "гл." : "动") : (ru ? "прил." : "形")))
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(
                                        Capsule()
                                            .fill(
                                                isSelected
                                                    ? Color.white.opacity(0.24)
                                                    : Color("PangyiAccent").opacity(0.14)
                                            )
                                    )
                                    .foregroundStyle(isSelected ? .white : Color("PangyiAccent"))
                            }

                            Text(ru ? paradigm.meaningRu : paradigm.meaningZh)
                                .font(.caption)
                                .foregroundStyle(isSelected ? .white.opacity(0.88) : .secondary)
                                .lineLimit(1)

                            if paradigm.hasStressShift {
                                Label(
                                    ru ? "Сдвиг ударения" : "重音移动",
                                    systemImage: "arrow.left.arrow.right"
                                )
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(
                                    isSelected
                                        ? Color.yellow.opacity(0.95)
                                        : Color(red: 0.80, green: 0.27, blue: 0.11)
                                )
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(isSelected ? Color("PangyiAccent") : Color(.secondarySystemGroupedBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Color.clear : Color.primary.opacity(0.06),
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("morphology.table.\(paradigm.id)")
                }
            }
        }
    }

    private func speakForm(_ form: String) {
        let plainText = RussianTextProcessor.stripAcuteAccents(from: form)
        let started = speechPlayer.play(plainText)
        if started {
            speechErrorMessage = nil
            lastSpokenForm = form
        } else {
            speechErrorMessage = ru
                ? "Не удалось воспроизвести «\(form)». Проверьте звук устройства и системный голос."
                : "无法朗读「\(form)」，请检查设备音量或系统俄语语音包。"
        }
    }
}

private struct MorphologyParadigmDetailCard: View {
    let paradigm: MorphologyParadigm
    let ru: Bool
    let lastSpokenForm: String?
    let onSpeak: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var copiedParadigm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        StressedRussianText(paradigm.stressedLemma)
                            .font(.title2.bold())
                        Text(ru ? paradigm.meaningRu : paradigm.meaningZh)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    HStack(spacing: 6) {
                        Button {
                            #if canImport(UIKit)
                            var lines = ["# \(paradigm.stressedLemma) — \(paradigm.meaningZh)"]
                            for g in paradigm.groups {
                                lines.append("## \(g.titleZh)")
                                for r in g.rows {
                                    if let sec = r.secondaryForm {
                                        lines.append("- \(r.labelZh): \(r.primaryForm) / \(sec)")
                                    } else {
                                        lines.append("- \(r.labelZh): \(r.primaryForm)")
                                    }
                                }
                            }
                            UIPasteboard.general.string = lines.joined(separator: "\n")
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            copiedParadigm = true
                        } label: {
                            Image(systemName: copiedParadigm ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .padding(8)
                                .background(Circle().fill((copiedParadigm ? Color.green : Color.secondary).opacity(0.14)))
                                .foregroundStyle(copiedParadigm ? .green : .secondary)
                        }
                        .buttonStyle(.plain)

                        Button {
                            onSpeak(paradigm.stressedLemma)
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                        } label: {
                            Label(ru ? "Озвучить" : "朗读", systemImage: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(Color("PangyiAccent").opacity(0.14)))
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                        .buttonStyle(.plain)
                    }
                }

                HStack(spacing: 8) {
                    if let animacy = ru ? paradigm.animacyRu : paradigm.animacyZh {
                        metaBadge(animacy, tint: .blue)
                    }
                    if let aspect = ru ? paradigm.aspectRu : paradigm.aspectZh {
                        metaBadge(aspect, tint: .teal)
                    }
                }
            }

            infoBox(
                icon: "waveform",
                title: ru ? "Схема ударения" : "重音规律",
                body: ru ? paradigm.stressPatternRu : paradigm.stressPatternZh,
                tint: Color(red: 0.80, green: 0.27, blue: 0.11)
            )

            ForEach(paradigm.groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? group.titleRu : group.titleZh)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)

                    if paradigm.kind == .noun {
                        nounGroupTable(group)
                    } else {
                        verbGroupTable(group)
                    }
                }
            }

            if let futureNote = ru ? paradigm.compoundFutureNoteRu : paradigm.compoundFutureNoteZh {
                infoBox(
                    icon: "clock.arrow.2.circlepath",
                    title: ru ? "Составное будущее время" : "未完成体复合将来时",
                    body: futureNote,
                    tint: Color("PangyiAccent")
                )
            }

            infoBox(
                icon: "lightbulb.fill",
                title: ru ? "Подсказка по употреблению" : "用法提示",
                body: ru ? paradigm.usageNoteRu : paradigm.usageNoteZh,
                tint: .indigo
            )

            Text(
                ru
                ? "Нажмите на любую форму, чтобы прослушать. Системная озвучка iOS не гарантирует различение омографов (например, за́мок / замо́к)."
                : "点击任意词形即可朗读；系统语音不承诺能准确区分同形异义词（如 за́мок / замо́к）的重音。"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func metaBadge(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(tint.opacity(colorScheme == .dark ? 0.24 : 0.12)))
            .foregroundStyle(tint)
    }

    private func infoBox(icon: String, title: String, body: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(tint)
            Text(body)
                .font(.footnote)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(tint.opacity(colorScheme == .dark ? 0.14 : 0.08))
        )
    }

    private func nounGroupTable(_ group: MorphologyFormGroup) -> some View {
        VStack(spacing: 6) {
            HStack {
                Text(ru ? "Падеж" : "格")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ru ? "Ед.ч." : "单数")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(ru ? "Мн.ч." : "复数")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 10)

            ForEach(group.rows) { row in
                HStack(alignment: .center, spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            if let num = row.caseNumber {
                                Text("\(num)")
                                    .font(.caption2.bold())
                                    .foregroundStyle(.white)
                                    .frame(width: 18, height: 18)
                                    .background(Circle().fill(Color("PangyiAccent")))
                            }
                            Text(ru ? row.labelRu : row.labelZh)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
                        if row.stressShifted {
                            Text(ru ? "сдвиг" : "重音移位")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color(red: 0.80, green: 0.27, blue: 0.11))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    formSpeakButton(form: row.primaryForm, highlighted: row.stressShifted)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let plural = row.secondaryForm {
                        formSpeakButton(form: plural, highlighted: row.stressShifted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            row.stressShifted
                                ? Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.08)
                                : Color(.tertiarySystemGroupedBackground)
                        )
                )
            }
        }
    }

    private func verbGroupTable(_ group: MorphologyFormGroup) -> some View {
        VStack(spacing: 6) {
            ForEach(group.rows) { row in
                HStack(alignment: .center, spacing: 10) {
                    HStack(spacing: 6) {
                        Text(ru ? row.labelRu : row.labelZh)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                        if row.stressShifted {
                            Text(ru ? "сдвиг" : "移位")
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.orange.opacity(0.18)))
                                .foregroundStyle(Color(red: 0.80, green: 0.27, blue: 0.11))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    formSpeakButton(form: row.primaryForm, highlighted: row.stressShifted)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            row.stressShifted
                                ? Color.orange.opacity(colorScheme == .dark ? 0.14 : 0.08)
                                : Color(.tertiarySystemGroupedBackground)
                        )
                )
            }
        }
    }

    private func formSpeakButton(form: String, highlighted: Bool) -> some View {
        let isActive = lastSpokenForm == form
        return Button {
            onSpeak(form)
        } label: {
            HStack(spacing: 4) {
                StressedRussianText(form)
                    .font(.subheadline.weight(highlighted ? .bold : .semibold))
                    .foregroundStyle(highlighted ? Color(red: 0.80, green: 0.27, blue: 0.11) : .primary)
                    .multilineTextAlignment(.leading)
                Image(systemName: isActive ? "speaker.wave.2.fill" : "speaker.wave.1")
                    .font(.caption2)
                    .foregroundStyle(isActive ? Color("PangyiAccent") : .secondary)
            }
            .padding(.vertical, 2)
        }
        .buttonStyle(.plain)
    }
}


private struct CaseDeclensionQuizSheet: View {
    let ru: Bool
    let paradigms: [MorphologyParadigm]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [CaseDeclensionQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = CaseDeclensionWrongStore.load()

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
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "格变化小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? "Слово «\(q.stressedLemma)» — \(q.caseLabelRu):" : "名词「\(q.stressedLemma)」（\(q.meaningZh)）的\(q.caseLabelZh)单数词形是？")
                            .font(.headline)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            let answered = picked != nil
                            let isRight = optIdx == q.correctIndex
                            let isPicked = picked == optIdx
                            Button {
                                guard picked == nil else { return }
                                picked = optIdx
                                if isRight {
                                    score += 1
                                    savedWrongIDs = CaseDeclensionWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = CaseDeclensionWrongStore.recordWrong(questionID: q.id)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                                        .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                                    Text(opt).foregroundStyle(.primary)
                                    Spacer()
                                }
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
            .navigationTitle(ru ? "Тест по падежам" : "格变化小测")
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
        let all = CaseDeclensionQuizBuilder.buildQuestions(from: paradigms, limit: 8)
        savedWrongIDs = CaseDeclensionWrongStore.load()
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

private struct VerbMotionQuizSheet: View {
    let ru: Bool
    let paradigms: [MorphologyParadigm]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [VerbMotionQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = VerbMotionWrongStore.load()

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
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "动词体小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? q.promptRu : q.promptZh).font(.headline)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            let answered = picked != nil
                            let isRight = optIdx == q.correctIndex
                            let isPicked = picked == optIdx
                            Button {
                                guard picked == nil else { return }
                                picked = optIdx
                                if isRight {
                                    score += 1
                                    savedWrongIDs = VerbMotionWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = VerbMotionWrongStore.recordWrong(questionID: q.id)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                                        .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                                    Text(opt).foregroundStyle(.primary)
                                    Spacer()
                                }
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
            .navigationTitle(ru ? "Глаголы движения" : "动词体小测")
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
        let all = VerbMotionQuizBuilder.buildQuestions(from: paradigms, limit: 6)
        savedWrongIDs = VerbMotionWrongStore.load()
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


private struct NumeralQuizOptionRow: View {
    let text: String
    let answered: Bool
    let isRight: Bool
    let isPicked: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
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

private struct NumeralNounQuizSheet: View {
    let ru: Bool
    let paradigms: [MorphologyParadigm]
    @Environment(\.dismiss) private var dismiss
    @State private var questions: [NumeralNounQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = NumeralNounWrongStore.load()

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
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "数词与名词一致小测完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        Text(ru ? "Выберите форму для «\(q.numeralLabelRu)» + \(q.nounMeaningZh):" : "数词「\(q.numeralLabelRu)」搭配名词 \(q.nounMeaningZh) 应选哪个词形？")
                            .font(.headline)
                            .foregroundStyle(.primary)
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            NumeralQuizOptionRow(
                                text: opt,
                                answered: picked != nil,
                                isRight: optIdx == q.correctIndex,
                                isPicked: picked == optIdx
                            ) {
                                guard picked == nil else { return }
                                picked = optIdx
                                if optIdx == q.correctIndex {
                                    score += 1
                                    savedWrongIDs = NumeralNounWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = NumeralNounWrongStore.recordWrong(questionID: q.id)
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
            .navigationTitle(ru ? "Числительные и падежи" : "数词与名词一致")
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
        let all = NumeralNounQuizBuilder.buildQuestions(from: paradigms, limit: 8)
        savedWrongIDs = NumeralNounWrongStore.load()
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


// MARK: - 🎯 俄语变格/变位交互式刷题闯关（32 题专项）

private struct InflectionSprintDrillSheet: View {
    let ru: Bool
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var selectedCategory: InflectionDrillCategory? = nil
    @State private var currentIndex: Int = 0
    @State private var pickedOption: Int? = nil
    @State private var scoreCount: Int = 0
    @State private var answeredCount: Int = 0
    @State private var comboCount: Int = 0
    @State private var wrongIDs: [String] = []
    @State private var reviewingWrongOnly: Bool = false

    private var activeDrills: [InflectionDrillItem] {
        let base = RussianInflectionDrillEngine.drills(for: selectedCategory)
        if reviewingWrongOnly {
            let set = Set(wrongIDs)
            let filtered = base.filter { set.contains($0.id) }
            return filtered.isEmpty ? base : filtered
        }
        return base
    }

    private var currentItem: InflectionDrillItem {
        let list = activeDrills
        return list[currentIndex % max(list.count, 1)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    categoryChipsBar
                    scoreHudBar
                    questionCard(item: currentItem)
                    optionsList(item: currentItem)
                    if pickedOption != nil {
                        ruleExplanationCard(item: currentItem)
                    }
                    bottomActionRow
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(ru ? "Тренажёр форм (32)" : "变格变位刷题闯关")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Готово" : "完成") { dismiss() }
                }
            }
            .onDisappear { speech.stop() }
        }
    }

    private var categoryChipsBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                categoryChip(title: ru ? "Все (32)" : "全部专项 (32)", category: nil)
                ForEach(InflectionDrillCategory.allCases) { cat in
                    categoryChip(title: cat.title(ru: ru), category: cat)
                }
            }
        }
    }

    private func categoryChip(title: String, category: InflectionDrillCategory?) -> some View {
        let active = selectedCategory == category && !reviewingWrongOnly
        return Button {
            selectedCategory = category
            reviewingWrongOnly = false
            currentIndex = 0
            pickedOption = nil
        } label: {
            Text(title)
                .font(.caption.bold())
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    active ? Color("PangyiAccent") : Color(uiColor: .secondarySystemGroupedBackground),
                    in: Capsule()
                )
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private var scoreHudBar: some View {
        let accuracy = answeredCount > 0 ? Int((Double(scoreCount) / Double(answeredCount) * 100).rounded()) : 100
        return HStack(spacing: 10) {
            hudBadge(label: ru ? "Прогресс" : "进度", value: "\(min(currentIndex + 1, activeDrills.count))/\(activeDrills.count)", tint: .blue)
            hudBadge(label: ru ? "Точность" : "正确率", value: "\(accuracy)%", tint: accuracy >= 80 ? .green : .orange)
            hudBadge(label: ru ? "Серия" : "连击", value: "🔥 \(comboCount)", tint: .purple)
        }
    }

    private func hudBadge(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.caption2).foregroundStyle(.secondary)
            Text(value).font(.subheadline.bold().monospacedDigit()).foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func questionCard(item: InflectionDrillItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(item.category.title(ru: ru))
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                    .foregroundStyle(Color("PangyiAccent"))
                Text(item.targetHintZh)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    _ = speech.speakRussian(item.completeSentenceRu, ru: ru)
                } label: {
                    Image(systemName: "speaker.wave.2.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
            }

            Text(item.promptRu)
                .font(.title3.bold())
                .fixedSize(horizontal: false, vertical: true)

            Text(item.promptZh)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func optionsList(item: InflectionDrillItem) -> some View {
        VStack(spacing: 10) {
            ForEach(Array(item.options.enumerated()), id: \.offset) { idx, opt in
                optionRow(idx: idx, text: opt, item: item)
            }
        }
    }

    private func optionRow(idx: Int, text: String, item: InflectionDrillItem) -> some View {
        let isPicked = pickedOption == idx
        let isCorrect = idx == item.correctIndex
        let bg: Color = {
            guard pickedOption != nil else { return Color(uiColor: .secondarySystemGroupedBackground) }
            if isCorrect { return Color.green.opacity(0.18) }
            if isPicked { return Color.red.opacity(0.18) }
            return Color(uiColor: .secondarySystemGroupedBackground)
        }()
        let border: Color = {
            guard pickedOption != nil else { return .clear }
            if isCorrect { return .green }
            if isPicked { return .red }
            return .clear
        }()

        return Button {
            guard pickedOption == nil else { return }
            withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                pickedOption = idx
            }
            answeredCount += 1
            if isCorrect {
                if AppPreferencesStore.load().hapticsEnabled {
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                }
                scoreCount += 1
                comboCount += 1
            } else {
                if AppPreferencesStore.load().hapticsEnabled {
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                }
                comboCount = 0
                if !wrongIDs.contains(item.id) { wrongIDs.append(item.id) }
            }
            _ = speech.speakRussian(item.completeSentenceRu, ru: ru)
        } label: {
            HStack {
                Text(text)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer()
                if pickedOption != nil && isCorrect {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                } else if isPicked && !isCorrect {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                }
            }
            .padding(14)
            .background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(border, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func ruleExplanationCard(item: InflectionDrillItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(ru ? "Полная фраза и правило" : "完整重音句与变格/变位规则", systemImage: "lightbulb.fill")
                .font(.caption.bold())
                .foregroundStyle(.orange)
            Text(item.completeSentenceRu)
                .font(.subheadline.bold())
            Text(item.ruleZh)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var bottomActionRow: some View {
        HStack(spacing: 10) {
            if !wrongIDs.isEmpty {
                Button {
                    reviewingWrongOnly.toggle()
                    currentIndex = 0
                    pickedOption = nil
                } label: {
                    Label(
                        reviewingWrongOnly ? (ru ? "Все задания" : "返回全题") : (ru ? "Ошибки (\(wrongIDs.count))" : "专攻错题 (\(wrongIDs.count))"),
                        systemImage: "arrow.counterclockwise"
                    )
                    .font(.caption.bold())
                }
                .buttonStyle(.bordered)
            }
            Spacer()
            Button {
                pickedOption = nil
                currentIndex = (currentIndex + 1) % max(activeDrills.count, 1)
            } label: {
                Label(ru ? "Следующее" : "下一题", systemImage: "arrow.right")
                    .font(.subheadline.bold())
            }
            .buttonStyle(.borderedProminent)
        }
    }
}
