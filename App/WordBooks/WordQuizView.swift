import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

struct WordQuizView: View {
    let ru: Bool
    let book: WordBook
    let studyRepository: StudyRepository
    @ObservedObject var session: WordBooksSession
    @ObservedObject var speechPlayer: SpeechPlayer

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var quizSession: WordQuizSession {
        get { session.quizzes[book.id] ?? WordQuizSession(questions: []) }
        nonmutating set { session.quizzes[book.id] = newValue }
    }
    @State private var preparedID: String?
    @State private var spellingInput = ""
    @State private var audioPlaybackFailed = false
    @State private var audioBounceTrigger = 0
    @State private var isCurrentWordFavorited = false
    @State private var currentStreak = 0
    @State private var hintUsedCount = 0

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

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

                HStack(spacing: 8) {
                    if currentStreak >= 2 {
                        HStack(spacing: 3) {
                            Image(systemName: "flame.fill")
                                .foregroundStyle(.orange)
                            Text(ru ? "\(currentStreak)×" : "\(currentStreak)连击")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.orange)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12))
                        .clipShape(Capsule())
                        .transition(.scale.combined(with: .opacity))
                    }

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
                    HStack(spacing: 16) {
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
                                Text(ru ? "Обычный" : "原速重播")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                        }
                        .buttonStyle(.plain)

                        Button {
                            playQuestionAudio(question, rateMultiplier: 0.7)
                        } label: {
                            VStack(spacing: 8) {
                                ZStack {
                                    Circle()
                                        .fill(Color.orange.opacity(colorScheme == .dark ? 0.24 : 0.14))
                                        .frame(width: 62, height: 62)
                                    Image(systemName: "tortoise.fill")
                                        .font(.system(size: 22, weight: .semibold))
                                        .foregroundStyle(.orange)
                                }
                                Text(ru ? "0.7× Медл." : "0.7× 慢听")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                        }
                        .buttonStyle(.plain)
                    }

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
                    StressedRussianText(question.promptPrimary)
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
                        HStack(spacing: 8) {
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

                            Button {
                                playQuestionAudio(question, rateMultiplier: 0.7)
                            } label: {
                                Label("0.7×", systemImage: "tortoise.fill")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.orange.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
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
                        HStack(spacing: 8) {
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

                            Button {
                                playQuestionAudio(question, rateMultiplier: 0.7)
                            } label: {
                                Label("0.7×", systemImage: "tortoise.fill")
                                    .font(.caption.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.orange.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }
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
                            currentStreak = submitted.isCorrect ? (currentStreak + 1) : 0
                            triggerOutcomeHaptic(isCorrect: submitted.isCorrect)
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
                            if question.kind == .chineseToRussian {
                                StressedRussianText(option.label)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else {
                                Text(option.label)
                                    .font(.headline)
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                            }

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
        let quickLetters = quickRussianLetters(for: question.targetWord.lemma)

        return VStack(spacing: 12) {
            TextField(
                ru ? "Введите русское слово..." : "请输入俄语原形，或点击下方快捷字母拼写…",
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
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(ru ? "Быстрые буквы" : "快捷俄语字母条（无需切键盘）")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button {
                            revealNextSpellingLetter(for: question.targetWord.lemma)
                        } label: {
                            Label(ru ? "Подсказка" : "提示下一字母", systemImage: "lightbulb.fill")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(quickLetters.enumerated()), id: \.offset) { _, letter in
                                Button {
                                    spellingInput.append(letter)
                                    triggerLightHaptic()
                                } label: {
                                    Text(letter)
                                        .font(.headline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .frame(minWidth: 36, minHeight: 36)
                                        .background(Color(.secondarySystemGroupedBackground))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .strokeBorder(Color(.separator).opacity(0.45), lineWidth: 1)
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }

                            if !spellingInput.isEmpty {
                                Button {
                                    spellingInput.removeLast()
                                    triggerLightHaptic()
                                } label: {
                                    Image(systemName: "delete.left.fill")
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 40, height: 36)
                                        .background(Color(.tertiarySystemFill))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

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

                HStack(spacing: 6) {
                    Button {
                        _ = speechPlayer.play(word.lemma, rateMultiplier: 0.7)
                        triggerLightHaptic()
                    } label: {
                        Text("0.7×")
                            .font(.caption2.weight(.bold).monospacedDigit())
                            .foregroundStyle(.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        _ = speechPlayer.play(word.lemma)
                        triggerLightHaptic()
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(8)
                            .background(Color(.secondarySystemGroupedBackground))
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        isCurrentWordFavorited = studyRepository.toggleFavorite(word.makeStudyItem())
                        triggerLightHaptic()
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
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                StressedRussianText(word.stressed)
                    .font(.title3.weight(.bold))
                Text("· \(word.localizedPos(ru: ru))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            Text(word.meaningZh)
                .font(.subheadline.weight(.semibold))

            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(word.exampleRu)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.primary.opacity(0.88))
                    Text(word.exampleZh)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 4)
                Button {
                    _ = speechPlayer.play(word.exampleRu)
                    triggerLightHaptic()
                } label: {
                    Image(systemName: "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
            }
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
            triggerLightHaptic()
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

    private func quickRussianLetters(for lemma: String) -> [String] {
        let clean = lemma.lowercased().filter { $0.isLetter }
        var unique: [String] = []
        for ch in clean {
            let s = String(ch)
            if !unique.contains(s) {
                unique.append(s)
            }
        }
        let decoys = ["ё", "й", "ь", "а", "е", "о", "и", "т", "н", "р"]
        for d in decoys where unique.count < min(max(unique.count + 2, 8), 12) {
            if !unique.contains(d) {
                unique.append(d)
            }
        }
        return unique.sorted()
    }

    private func revealNextSpellingLetter(for lemma: String) {
        let target = Array(lemma.lowercased())
        let current = Array(spellingInput.lowercased())
        var matched = 0
        while matched < min(target.count, current.count), target[matched] == current[matched] {
            matched += 1
        }
        if matched < target.count {
            let prefix = String(target.prefix(matched + 1))
            spellingInput = prefix
            hintUsedCount += 1
            triggerLightHaptic()
        }
    }

    private func prepareQuestion(_ question: WordQuizQuestion) {
        spellingInput = ""
        audioPlaybackFailed = false
        hintUsedCount = 0
        isCurrentWordFavorited = studyRepository.contains(id: question.targetWord.makeStudyItem().id)
        if question.kind == .listenAndChoose {
            playQuestionAudio(question)
        }
    }

    private func playQuestionAudio(_ question: WordQuizQuestion, rateMultiplier: Float? = nil) {
        guard let audio = question.audioText else { return }
        let succeeded = speechPlayer.play(audio, rateMultiplier: rateMultiplier)
        audioBounceTrigger += 1
        triggerLightHaptic()
        if question.kind == .listenAndChoose {
            audioPlaybackFailed = !succeeded
        }
    }

    private func submitSpellingAnswer() {
        guard !spellingInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        withAnimation(.snappy(duration: 0.25)) {
            if let submitted = quizSession.submitSpelling(spellingInput) {
                currentStreak = submitted.isCorrect ? (currentStreak + 1) : 0
                triggerOutcomeHaptic(isCorrect: submitted.isCorrect)
                session.recordQuizOutcome(
                    bookID: book.id,
                    wordID: submitted.question.targetWord.id,
                    isCorrect: submitted.isCorrect
                )
            }
        }
    }

    private func triggerLightHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func triggerOutcomeHaptic(isCorrect: Bool) {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(isCorrect ? .success : .warning)
        #endif
    }

    private func restartQuiz(focus: [WordEntry]?, count: Int) {
        speechPlayer.stop()
        spellingInput = ""
        preparedID = nil
        audioPlaybackFailed = false
        currentStreak = 0
        hintUsedCount = 0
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
