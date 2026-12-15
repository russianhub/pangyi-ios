import SwiftUI
import PangyiCore

struct AlphabetQuizView: View {
    let ru: Bool
    let letters: [RussianLetter]
    @ObservedObject var speechPlayer: SpeechPlayer
    @State private var speechUnavailable = false
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var session: AlphabetQuizSession
    @State private var audioBounceTrigger = 0

    private let twoColumnGrid = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    init(
        ru: Bool,
        letters: [RussianLetter],
        speechPlayer: SpeechPlayer,
        onClose: @escaping () -> Void
    ) {
        self.ru = ru
        self.letters = letters
        self.speechPlayer = speechPlayer
        self.onClose = onClose
        let initialSession = AlphabetQuizEngine.generateSession(
            from: letters,
            questionCount: AlphabetQuizEngine.defaultQuestionCount,
            ru: ru
        )
        self._session = State(initialValue: initialSession)
    }

    var body: some View {
        NavigationStack {
            Group {
                if session.questions.isEmpty {
                    emptyQuizState
                } else if session.isFinished {
                    AlphabetResultView(
                        ru: ru,
                        summary: session.summary,
                        speechPlayer: speechPlayer,
                        onRestartAll: {
                            restartQuiz(focusLetters: nil)
                        },
                        onRetryWrong: { wrongLetters in
                            restartQuiz(focusLetters: wrongLetters)
                        },
                        onClose: {
                            speechPlayer.stop()
                            onClose()
                        }
                    )
                } else if let question = session.currentQuestion {
                    quizQuestionBody(question: question)
                }
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(ru ? "Весёлая практика" : "字母趣味练习")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        speechPlayer.stop()
                        onClose()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(ru ? "Закрыть" : "关闭")
                }
            }
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private func quizQuestionBody(question: AlphabetQuizQuestion) -> some View {
        let answerRecord = session.currentAnswerRecord

        return ScrollView {
            VStack(spacing: 18) {
                progressHeader
                promptCard(question: question)
                if speechUnavailable {
                    Text("speech.unavailable").font(.subheadline)
                    if question.kind == .listenAndChoose {
                        Text(question.targetLetter.nameRu).font(.title2.bold())
                    }
                }
                optionsSection(question: question, record: answerRecord)

                if let record = answerRecord {
                    feedbackCard(record: record)
                    nextStepButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .onAppear {
            speechPlayer.stop()
            speechUnavailable = false
            if question.kind == .listenAndChoose, let audio = question.audioText {
                speechUnavailable = !speechPlayer.play(audio)
                audioBounceTrigger += 1
            }
        }
        .id(session.currentIndex)
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text(
                    ru
                        ? "Вопрос \(min(session.currentIndex + 1, session.questions.count)) из \(session.questions.count)"
                        : "第 \(min(session.currentIndex + 1, session.questions.count)) / \(session.questions.count) 题"
                )
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(.primary)

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text("\(session.correctCount)")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(Capsule())
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(Color("PangyiAccent"))
                        .frame(width: proxy.size.width * session.progressFraction)
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: session.progressFraction)
                }
            }
            .frame(height: 8)
        }
    }

    private func promptCard(question: AlphabetQuizQuestion) -> some View {
        VStack(spacing: 14) {
            Text(question.kind.title(ru: ru))
                .font(.caption.weight(.bold))
                .foregroundStyle(Color("PangyiAccent"))
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.24 : 0.12))
                .clipShape(Capsule())

            Text(question.kind.instruction(ru: ru))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            switch question.kind {
            case .listenAndChoose:
                Button {
                    if let audio = question.audioText {
                        speechUnavailable = !speechPlayer.play(audio)
                        audioBounceTrigger += 1
                    }
                } label: {
                    VStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.25 : 0.14))
                                .frame(width: 84, height: 84)
                            Image(systemName: "speaker.wave.3.fill")
                                .font(.system(size: 34, weight: .semibold))
                                .foregroundStyle(Color("PangyiAccent"))
                                .symbolEffect(.bounce, value: audioBounceTrigger)
                        }

                        Text(ru ? "Нажмите ещё раз для повтора" : "点击重听发音")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)

            case .caseMatch:
                Text(question.promptPrimary)
                    .font(.system(size: 72, weight: .bold, design: .rounded))
                    .foregroundStyle(question.targetLetter.category.themeColor)
                    .padding(.vertical, 4)

                if let hint = question.promptSecondary {
                    Text(hint)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }

            case .categoryClassify:
                Text(question.promptPrimary)
                    .font(.system(size: 64, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .padding(.vertical, 4)

                if let audio = question.audioText {
                    Button {
                        speechUnavailable = !speechPlayer.play(audio)
                        audioBounceTrigger += 1
                    } label: {
                        Label(ru ? "Прослушать" : "听发音", systemImage: "speaker.wave.2.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color("PangyiAccent").opacity(0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

            case .exampleWordIdentify:
                VStack(spacing: 8) {
                    Text(question.promptPrimary)
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)

                    if let secondary = question.promptSecondary {
                        Text(secondary)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    if let audio = question.audioText {
                        Button {
                            speechUnavailable = !speechPlayer.play(audio)
                            audioBounceTrigger += 1
                        } label: {
                            Label(ru ? "Озвучить слово" : "朗读例词", systemImage: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("PangyiAccent"))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7)
                                .background(Color("PangyiAccent").opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    @ViewBuilder
    private func optionsSection(
        question: AlphabetQuizQuestion,
        record: AlphabetQuizAnswerRecord?
    ) -> some View {
        if question.kind == .categoryClassify {
            VStack(spacing: 10) {
                ForEach(question.options) { option in
                    optionButton(option: option, question: question, record: record, compact: false)
                }
            }
        } else {
            LazyVGrid(columns: twoColumnGrid, spacing: 12) {
                ForEach(question.options) { option in
                    optionButton(option: option, question: question, record: record, compact: true)
                }
            }
        }
    }

    private func optionButton(
        option: AlphabetQuizOption,
        question: AlphabetQuizQuestion,
        record: AlphabetQuizAnswerRecord?,
        compact: Bool
    ) -> some View {
        let isAnswered = (record != nil)
        let isSelected = (record?.selectedOptionID == option.id)
        let isCorrectOption = (option.id == question.correctOptionID)

        let borderColor: Color = {
            guard isAnswered else {
                return option.category?.themeColor.opacity(0.25) ?? Color(.separator).opacity(0.4)
            }
            if isCorrectOption { return .green }
            if isSelected { return .red }
            return Color(.separator).opacity(0.25)
        }()

        let fillColor: Color = {
            guard isAnswered else {
                return Color(.secondarySystemGroupedBackground)
            }
            if isCorrectOption { return Color.green.opacity(colorScheme == .dark ? 0.25 : 0.14) }
            if isSelected { return Color.red.opacity(colorScheme == .dark ? 0.25 : 0.14) }
            return Color(.secondarySystemGroupedBackground).opacity(0.75)
        }()

        return Button {
            guard !isAnswered else { return }
            withAnimation(.snappy(duration: 0.25)) {
                _ = session.submitAnswer(optionID: option.id)
            }
        } label: {
            Group {
                if compact {
                    VStack(spacing: 4) {
                        Text(option.label)
                            .font(.system(.title, design: .rounded).weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if isAnswered, let secondary = option.secondaryLabel {
                            Text(secondary)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 74)
                } else {
                    HStack(spacing: 10) {
                        if let category = option.category {
                            Image(systemName: category.symbolName)
                                .foregroundStyle(category.themeColor)
                        }
                        Text(option.label)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Spacer()
                        if isAnswered && isCorrectOption {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else if isAnswered && isSelected {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(maxWidth: .infinity, minHeight: 56)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(fillColor)
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isAnswered && (isCorrectOption || isSelected) ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isAnswered)
    }

    private func feedbackCard(record: AlphabetQuizAnswerRecord) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: record.isCorrect ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(record.isCorrect ? .green : .orange)
                Text(
                    record.isCorrect
                        ? (ru ? "Верно! Отличная работа" : "回答正确！")
                        : (ru ? "Есть ошибка — разберёмся" : "答错了，看看解析")
                )
                .font(.headline)
                .foregroundStyle(record.isCorrect ? .green : .orange)
            }

            Text(record.question.localizedExplanation(ru: ru))
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            (record.isCorrect ? Color.green : Color.orange)
                .opacity(colorScheme == .dark ? 0.18 : 0.10)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .transition(.opacity.combined(with: .move(edge: .bottom)))
    }

    private var nextStepButton: some View {
        let isLastQuestion = (session.currentIndex + 1 >= session.questions.count)
        return Button {
            withAnimation(.snappy(duration: 0.25)) {
                session.advance()
            }
        } label: {
            Text(
                isLastQuestion
                    ? (ru ? "Посмотреть результат" : "查看练习结果")
                    : (ru ? "Следующий вопрос" : "下一题")
            )
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color("PangyiAccent"))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var emptyQuizState: some View {
        VStack(spacing: 14) {
            Image(systemName: "questionmark.circle")
                .font(.largeTitle)
                .foregroundStyle(Color("PangyiAccent"))
            Text(ru ? "Недостаточно данных для викторины" : "暂无可用字母题目")
                .font(.headline)
            Button(ru ? "Вернуться" : "返回") {
                onClose()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    private func restartQuiz(focusLetters: [RussianLetter]?) {
        speechPlayer.stop()
        let questionCount: Int
        if let focusLetters, !focusLetters.isEmpty {
            questionCount = min(AlphabetQuizEngine.defaultQuestionCount, focusLetters.count)
        } else {
            questionCount = AlphabetQuizEngine.defaultQuestionCount
        }
        withAnimation(.snappy(duration: 0.25)) {
            session = AlphabetQuizEngine.generateSession(
                from: letters,
                focusLetters: focusLetters,
                questionCount: questionCount,
                ru: ru
            )
        }
    }
}
