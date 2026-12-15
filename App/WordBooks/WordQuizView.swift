import SwiftUI
import PangyiCore

struct WordQuizView: View {
    let ru: Bool
    let book: WordBook
    let focusWords: [WordEntry]?
    let questionCount: Int
    let studyRepository: StudyRepository
    @ObservedObject var session: WordBooksSession
    @ObservedObject var speechPlayer: SpeechPlayer

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    @State private var quizSession: WordQuizSession
    @State private var preparedID: String?
    @State private var spellingInput = ""
    @State private var audioPlaybackFailed = false
    @State private var audioBounceTrigger = 0
    @State private var isCurrentWordFavorited = false

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    init(
        ru: Bool,
        book: WordBook,
        focusWords: [WordEntry]? = nil,
        questionCount: Int = 10,
        studyRepository: StudyRepository,
        session: WordBooksSession,
        speechPlayer: SpeechPlayer
    ) {
        self.ru = ru
        self.book = book
        self.focusWords = focusWords
        self.questionCount = questionCount
        self.studyRepository = studyRepository
        self.session = session
        self.speechPlayer = speechPlayer

        let initialSession = WordQuizEngine.generateSession(
            from: book.words,
            focusWords: focusWords,
            questionCount: questionCount,
            ru: ru
        )
        self._quizSession = State(initialValue: initialSession)
    }

    var body: some View {
        Group {
            if quizSession.questions.isEmpty {
                emptyQuizState
            } else if quizSession.isFinished {
                WordResultView(
                    ru: ru,
                    book: book,
                    summary: quizSession.summary,
                    studyRepository: studyRepository,
                    speechPlayer: speechPlayer,
                    onRetryWrong: { wrongWords in
                        restartQuiz(focus: wrongWords, count: wrongWords.count)
                    },
                    onRestartRound: {
                        restartQuiz(focus: nil, count: min(session.preferredRoundSize.rawValue, book.words.count))
                    },
                    onClose: {
                        speechPlayer.stop()
                        dismiss()
                    }
                )
            } else if let question = quizSession.currentQuestion {
                questionBody(question: question)
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(ru ? "Тренировка слов" : "单词练习")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private func questionBody(question: WordQuizQuestion) -> some View {
        let record = quizSession.currentAnswerRecord

        return ScrollView {
            VStack(spacing: 18) {
                progressHeader
                promptCard(question: question, isAnswered: record != nil)

                if question.isChoiceQuestion {
                    choiceOptionsView(question: question, record: record)
                } else {
                    spellingInputView(question: question, record: record)
                }

                if let record {
                    feedbackCard(record: record)
                    nextQuestionButton
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 28)
        }
        .id(question.id)
        .onAppear {
            let id = question.id
            if preparedID != id {
                speechPlayer.stop()
                preparedID = id
                prepareQuestion(question)
            } else {
                isCurrentWordFavorited = studyRepository.contains(id: question.targetWord.makeStudyItem().id)
            }
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text(
                    ru
                        ? "Вопрос \(min(quizSession.currentIndex + 1, quizSession.questions.count)) из \(quizSession.questions.count)"
                        : "第 \(min(quizSession.currentIndex + 1, quizSession.questions.count)) / \(quizSession.questions.count) 题"
                )
                .font(.subheadline.weight(.bold).monospacedDigit())

                Spacer()

                HStack(spacing: 4) {
                    Image(systemName: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text("\(quizSession.correctCount)")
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
                        .frame(width: proxy.size.width * quizSession.progressFraction)
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: quizSession.progressFraction)
                }
            }
            .frame(height: 8)
        }
    }

    private func promptCard(question: WordQuizQuestion, isAnswered: Bool) -> some View {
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
                .fixedSize(horizontal: false, vertical: true)

            switch question.kind {
            case .listenAndChoose:
                VStack(spacing: 12) {
                    Button {
                        playQuestionAudio(question)
                    } label: {
                        VStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.24 : 0.14))
                                    .frame(width: 82, height: 82)
                                Image(systemName: "speaker.wave.3.fill")
                                    .font(.system(size: 32, weight: .semibold))
                                    .foregroundStyle(Color("PangyiAccent"))
                                    .symbolEffect(.bounce, value: audioBounceTrigger)
                            }
                            Text(ru ? "Нажмите для повтора" : "点击播放单词发音")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                    }
                    .buttonStyle(.plain)

                    if audioPlaybackFailed && !isAnswered {
                        VStack(spacing: 8) {
                            Text(
                                ru
                                    ? "Не удалось воспроизвести звук. Можно заменить вопрос без штрафа."
                                    : "当前设备朗读失败，可无惩罚更换为非听力题。"
                            )
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .multilineTextAlignment(.center)

                            Button {
                                withAnimation(.snappy(duration: 0.25)) {
                                    audioPlaybackFailed = false
                                    _ = quizSession.replaceCurrentAudioQuestionWithoutPenalty(
                                        from: book.words,
                                        ru: ru
                                    )
                                }
                            } label: {
                                Label(
                                    ru ? "Заменить без штрафа" : "无惩罚换题",
                                    systemImage: "arrow.triangle.2.circlepath"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.orange)
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity)
                        .background(Color.orange.opacity(colorScheme == .dark ? 0.18 : 0.10))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }

            case .russianToChinese:
                VStack(spacing: 10) {
                    Text(question.promptPrimary)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.65)
                        .fixedSize(horizontal: false, vertical: true)

                    if let pos = question.promptSecondary {
                        Text(pos)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if question.audioText != nil {
                        Button {
                            playQuestionAudio(question)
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
                }

            case .chineseToRussian, .spelling:
                VStack(spacing: 8) {
                    Text(question.promptPrimary)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)

                    if let pos = question.promptSecondary {
                        Text(pos)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    if question.kind == .spelling, question.audioText != nil {
                        Button {
                            playQuestionAudio(question)
                        } label: {
                            Label(ru ? "Подсказка: звук" : "听发音提示", systemImage: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color("PangyiAccent"))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Color("PangyiAccent").opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func choiceOptionsView(
        question: WordQuizQuestion,
        record: WordQuizAnswerRecord?
    ) -> some View {
        let isAnswered = (record != nil)

        return VStack(spacing: 10) {
            ForEach(question.options) { option in
                let isSelected = (record?.selectedOptionID == option.id)
                let isCorrectOption = (option.id == question.correctOptionID)

                let borderColor: Color = {
                    guard isAnswered else { return Color(.separator).opacity(0.35) }
                    if isCorrectOption { return .green }
                    if isSelected { return .red }
                    return Color(.separator).opacity(0.2)
                }()

                let fillColor: Color = {
                    guard isAnswered else { return Color(.secondarySystemGroupedBackground) }
                    if isCorrectOption { return Color.green.opacity(colorScheme == .dark ? 0.24 : 0.13) }
                    if isSelected { return Color.red.opacity(colorScheme == .dark ? 0.24 : 0.13) }
                    return Color(.secondarySystemGroupedBackground).opacity(0.75)
                }()

                Button {
                    guard !isAnswered else { return }
                    withAnimation(.snappy(duration: 0.25)) {
                        if let submitted = quizSession.submitChoice(optionID: option.id) {
                            session.recordQuizOutcome(
                                bookID: book.id,
                                wordID: submitted.question.targetWord.id,
                                isCorrect: submitted.isCorrect
                            )
                        }
                    }
                } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.label)
                                .font(.headline)
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            if let secondary = option.secondaryLabel {
                                Text(secondary)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer(minLength: 8)

                        if isAnswered && isCorrectOption {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else if isAnswered && isSelected {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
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
        }
    }

    private func spellingInputView(
        question: WordQuizQuestion,
        record: WordQuizAnswerRecord?
    ) -> some View {
        let isAnswered = (record != nil)

        return VStack(spacing: 12) {
            TextField(
                ru ? "Введите русское слово..." : "请输入俄语原形…",
                text: $spellingInput
            )
            .font(.title3.weight(.semibold))
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .disabled(isAnswered)
            .padding(16)
            .background(Color(.secondarySystemGroupedBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        isAnswered
                            ? (record?.isCorrect == true ? Color.green : Color.red)
                            : Color("PangyiAccent").opacity(0.35),
                        lineWidth: 1.5
                    )
            )
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .onSubmit {
                submitSpellingAnswer()
            }

            if !isAnswered {
                Button {
                    submitSpellingAnswer()
                } label: {
                    Text(ru ? "Проверить" : "提交拼写")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            spellingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                ? Color.gray.opacity(0.45)
                                : warmButtonColor
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .disabled(spellingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func feedbackCard(record: WordQuizAnswerRecord) -> some View {
        let word = record.question.targetWord

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: record.isCorrect ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundStyle(record.isCorrect ? .green : .orange)
                    Text(
                        record.isCorrect
                            ? (ru ? "Верно!" : "回答正确！")
                            : (ru ? "Неверно" : "答错了，记住这个词")
                    )
                    .font(.headline)
                    .foregroundStyle(record.isCorrect ? .green : .orange)
                }

                Spacer()

                Button {
                    isCurrentWordFavorited = studyRepository.toggleFavorite(word.makeStudyItem())
                } label: {
                    Image(systemName: isCurrentWordFavorited ? "bookmark.fill" : "bookmark")
                        .foregroundStyle(isCurrentWordFavorited ? warmButtonColor : .secondary)
                        .padding(8)
                        .background(Color(.secondarySystemGroupedBackground))
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCurrentWordFavorited ? (ru ? "Убрать из избранного" : "取消收藏") : (ru ? "В избранное" : "收藏单词"))
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(word.stressed)
                    .font(.title3.weight(.bold))
                Text("· \(word.localizedPos(ru: ru))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(word.meaningZh)
                .font(.subheadline.weight(.semibold))

            Text("\(word.exampleRu)\n\(word.exampleZh)")
                .font(.caption)
                .foregroundStyle(.secondary)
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

    private var nextQuestionButton: some View {
        let isLast = (quizSession.currentIndex + 1 >= quizSession.questions.count)
        return Button {
            withAnimation(.snappy(duration: 0.25)) {
                quizSession.advance()
            }
        } label: {
            Text(
                isLast
                    ? (ru ? "Посмотреть итоги" : "查看练习结算")
                    : (ru ? "Следующий вопрос" : "下一题")
            )
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Color("PangyiAccent"))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private var emptyQuizState: some View {
        VStack(spacing: 12) {
            Image(systemName: "questionmark.circle")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(ru ? "Нет слов для тренировки" : "暂无可练习的单词")
                .font(.headline)
            Button(ru ? "Назад" : "返回") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func prepareQuestion(_ question: WordQuizQuestion) {
        spellingInput = ""
        audioPlaybackFailed = false
        isCurrentWordFavorited = studyRepository.contains(id: question.targetWord.makeStudyItem().id)
        if question.kind == .listenAndChoose {
            playQuestionAudio(question)
        }
    }

    private func playQuestionAudio(_ question: WordQuizQuestion) {
        guard let audio = question.audioText else { return }
        let succeeded = speechPlayer.play(audio)
        audioBounceTrigger += 1
        if question.kind == .listenAndChoose {
            audioPlaybackFailed = !succeeded
        }
    }

    private func submitSpellingAnswer() {
        guard !spellingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        withAnimation(.snappy(duration: 0.25)) {
            if let submitted = quizSession.submitSpelling(spellingInput) {
                session.recordQuizOutcome(
                    bookID: book.id,
                    wordID: submitted.question.targetWord.id,
                    isCorrect: submitted.isCorrect
                )
            }
        }
    }

    private func restartQuiz(focus: [WordEntry]?, count: Int) {
        speechPlayer.stop()
        spellingInput = ""
        preparedID = nil
        audioPlaybackFailed = false
        withAnimation(.snappy(duration: 0.25)) {
            quizSession = WordQuizEngine.generateSession(
                from: book.words,
                focusWords: focus,
                questionCount: max(1, count),
                ru: ru
            )
        }
    }
}
