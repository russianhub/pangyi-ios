import SwiftUI
import PangyiCore

struct MorphologyPracticeView: View {
    let ru: Bool
    let course: MorphologyCourse
    @ObservedObject var session: MorphologySession
    let onSpeak: (String) -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: 14) {
            if let round = session.activeRound {
                if round.isCompleted {
                    summaryCard(round: round)
                } else if let question = round.currentQuestion(in: course) {
                    activeQuestionView(round: round, question: question)
                } else {
                    setupCard
                }
            } else {
                setupCard
            }
        }
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(ru ? "Тренировка в контексте" : "语境重音与词形练习")
                    .font(.title3.bold())
                Text(
                    ru
                    ? "10 уникальных заданий в раунде. Ответ и разбор открываются только после выбора."
                    : "每轮 10 道不重复语境题；提交后揭晓答案与双语解析，支持按题型训练与错题回练。"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(ru ? "Режим заданий" : "选择题型")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                VStack(spacing: 8) {
                    ForEach(MorphologyQuestionFilter.allCases) { filter in
                        filterRow(filter)
                    }
                }
            }

            Button {
                session.startNewRound(course: course, filter: session.selectedPracticeFilter)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                    Text(ru ? "Начать раунд (10 вопросов)" : "开始本轮练习（10 题）")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .fill(Color(red: 0.80, green: 0.27, blue: 0.11))
                )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("morphology.start")

            if !session.wrongQuestionIDs.isEmpty || !session.wrongStressItemIDs.isEmpty {
                let wrongCount = course.questions.filter { q in
                    session.wrongQuestionIDs.contains(q.id) || (q.kind == .stress && session.wrongStressItemIDs.contains(q.sourceCaseID ?? q.id))
                }.count
                if wrongCount > 0 {
                    Button {
                        session.startWrongOnlyRound(course: course)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.counterclockwise")
                            Text(ru ? "Только ошибки (\(wrongCount))" : "只练错词（\(wrongCount) 题）")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            Capsule()
                                .strokeBorder(Color("PangyiAccent"), lineWidth: 1.2)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("morphology.wrongOnly")
                }
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func filterRow(_ filter: MorphologyQuestionFilter) -> some View {
        let isSelected = session.selectedPracticeFilter == filter
        let count = course.questions(matching: filter).count
        return Button {
            session.selectedPracticeFilter = filter
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color("PangyiAccent") : .secondary)
                    .font(.title3)

                VStack(alignment: .leading, spacing: 2) {
                    Text(filterTitle(filter))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(filterSubtitle(filter, count: count))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 4)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        isSelected
                            ? Color("PangyiAccent").opacity(colorScheme == .dark ? 0.20 : 0.10)
                            : Color(.tertiarySystemGroupedBackground)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private func filterTitle(_ filter: MorphologyQuestionFilter) -> String {
        switch filter {
        case .all:
            return ru ? "Смешанный раунд" : "综合题型（推荐）"
        case .stress:
            return ru ? "Только ударение по смыслу" : "仅练重音辨析"
        case .formOrGrammar:
            return ru ? "Только формы и грамматика" : "仅练词形与语法"
        }
    }

    private func filterSubtitle(_ filter: MorphologyQuestionFilter, count: Int) -> String {
        switch filter {
        case .all:
            return ru ? "Ударение + формы и грамматика (всего \(count))" : "重音与语法均衡出题（题库共 \(count) 题）"
        case .stress:
            return ru ? "Определите ударение по контексту (всего \(count))" : "根据句意选择正确重音（共 \(count) 题）"
        case .formOrGrammar:
            return ru ? "Падеж, число, время, вид и омонимы (всего \(count))" : "辨析格、数、体、时态与同音词（共 \(count) 题）"
        }
    }

    private func activeQuestionView(round: MorphologyPracticeRound, question: MorphologyQuestion) -> some View {
        let answer = round.currentAnswer
        let isLast = round.currentIndex + 1 >= round.totalCount
        let displayOptions = round.displayOptions(for: question, ru: ru)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(
                    ru
                    ? "Вопрос \(round.currentIndex + 1) / \(round.totalCount)"
                    : "第 \(round.currentIndex + 1) / \(round.totalCount) 题"
                )
                .font(.subheadline.weight(.bold))

                if round.isWrongOnlyRetry {
                    Text(ru ? "Ошибки" : "错题回练")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.orange.opacity(0.18)))
                        .foregroundStyle(Color(red: 0.80, green: 0.27, blue: 0.11))
                }

                Spacer()

                Text(
                    ru
                    ? "Верно: \(round.correctCount)"
                    : "已答对 \(round.correctCount)"
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color("PangyiAccent"))

                Button {
                    session.returnToPracticeSetup()
                } label: {
                    Text(ru ? "Режим" : "换题型")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            ProgressView(
                value: Double(round.currentIndex + (answer != nil ? 1 : 0)),
                total: Double(max(1, round.totalCount))
            )
            .tint(Color("PangyiAccent"))

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(
                        question.kind == .stress
                        ? (ru ? "Ударение по контексту" : "语境选重音")
                        : (ru ? "Форма и грамматика" : "选词形 / 辨语法")
                    )
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color("PangyiAccent").opacity(0.14)))
                    .foregroundStyle(Color("PangyiAccent"))

                    Spacer()

                    Button {
                        onSpeak(question.context)
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.subheadline)
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(8)
                            .background(Circle().fill(Color("PangyiAccent").opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ru ? "Озвучить предложение" : "朗读例句")
                }

                Text(question.context)
                    .font(.title3.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)

                Text(ru ? question.promptRu : question.promptZh)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
            )

            VStack(spacing: 10) {
                ForEach(Array(displayOptions.enumerated()), id: \.element.id) { displayIndex, option in
                    optionButton(
                        displayIndex: displayIndex,
                        option: option,
                        round: round,
                        question: question,
                        answer: answer
                    )
                }
            }

            if let answer {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        answer.isCorrect
                            ? (ru ? "Верно!" : "回答正确")
                            : (ru ? "Неверно" : "回答有误"),
                        systemImage: answer.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill"
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(answer.isCorrect ? .green : .red)

                    if !answer.isCorrect, let correctText = question.correctOption(ru: ru) {
                        Text((ru ? "Правильный ответ: " : "正确答案：") + correctText)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.green)
                    }

                    Text(ru ? question.whyRu : question.whyZh)
                        .font(.footnote)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill((answer.isCorrect ? Color.green : Color.red).opacity(colorScheme == .dark ? 0.16 : 0.09))
                )
            }

            Button {
                session.advanceRound()
            } label: {
                Text(
                    isLast
                    ? (ru ? "Показать итог" : "查看本轮结算")
                    : (ru ? "Следующий вопрос" : "下一题")
                )
                .font(.headline)
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .fill(
                            round.canAdvance
                                ? Color(red: 0.80, green: 0.27, blue: 0.11)
                                : Color.gray.opacity(0.38)
                        )
                )
            }
            .buttonStyle(.plain)
            .disabled(!round.canAdvance)
            .accessibilityIdentifier("morphology.next")
        }
    }

    private func optionButton(
        displayIndex: Int,
        option: MorphologyDisplayOption,
        round: MorphologyPracticeRound,
        question: MorphologyQuestion,
        answer: MorphologyAnswerRecord?
    ) -> some View {
        let isSubmitted = answer != nil
        let isSelected = (answer?.selectedOptionID == option.id) || (answer?.selectedOptionID == nil && answer?.selectedIndex == option.canonicalIndex)
        let isCorrectOption = option.id == round.correctOptionID(for: question)

        let backgroundColor: Color
        let borderColor: Color
        if !isSubmitted {
            backgroundColor = Color(.secondarySystemGroupedBackground)
            borderColor = Color.primary.opacity(0.08)
        } else if isCorrectOption {
            backgroundColor = Color.green.opacity(colorScheme == .dark ? 0.24 : 0.14)
            borderColor = .green
        } else if isSelected {
            backgroundColor = Color.red.opacity(colorScheme == .dark ? 0.24 : 0.14)
            borderColor = .red
        } else {
            backgroundColor = Color(.secondarySystemGroupedBackground).opacity(0.75)
            borderColor = Color.primary.opacity(0.05)
        }

        return Button {
            session.submitOption(id: option.id, in: course)
        } label: {
            HStack(spacing: 12) {
                Text(["A", "B", "C"][min(displayIndex, 2)])
                    .font(.caption.bold())
                    .frame(width: 26, height: 26)
                    .background(
                        Circle()
                            .fill(
                                isSubmitted && isCorrectOption
                                    ? Color.green
                                    : (isSubmitted && isSelected ? Color.red : Color("PangyiAccent").opacity(0.15))
                            )
                    )
                    .foregroundStyle(
                        isSubmitted && (isCorrectOption || isSelected)
                            ? .white
                            : Color("PangyiAccent")
                    )

                Text(option.text)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)

                Spacer(minLength: 4)

                if isSubmitted && isCorrectOption {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else if isSubmitted && isSelected {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.red)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(backgroundColor)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: isSubmitted && (isCorrectOption || isSelected) ? 1.5 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isSubmitted)
        .accessibilityIdentifier("morphology.option.\(displayIndex)")
    }

    private func summaryCard(round: MorphologyPracticeRound) -> some View {
        let percent = Int((round.accuracy * 100).rounded())
        let wrongQuestions = round.wrongQuestionIDs.compactMap { course.question(withID: $0) }

        return VStack(alignment: .leading, spacing: 16) {
            VStack(spacing: 8) {
                Image(systemName: wrongQuestions.isEmpty ? "trophy.fill" : "chart.bar.fill")
                    .font(.largeTitle)
                    .foregroundStyle(wrongQuestions.isEmpty ? .orange : Color("PangyiAccent"))

                Text(ru ? "Раунд завершён!" : "本轮练习完成")
                    .font(.title2.bold())

                Text(
                    ru
                    ? "Результат: \(round.correctCount) из \(round.totalCount) (\(percent)%)"
                    : "本轮答对 \(round.correctCount) / \(round.totalCount) 题 · 正确率 \(percent)%"
                )
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)

            if !wrongQuestions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(ru ? "Разбор ошибок (\(wrongQuestions.count))" : "错题回顾（\(wrongQuestions.count) 题）")
                        .font(.subheadline.weight(.bold))

                    ForEach(wrongQuestions) { q in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(q.context)
                                .font(.footnote.weight(.semibold))
                            if let correct = q.correctOption(ru: ru) {
                                Text((ru ? "Верно: " : "正确答案：") + correct)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.green)
                            }
                            Text(ru ? q.whyRu : q.whyZh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(.tertiarySystemGroupedBackground))
                        )
                    }
                }
            }

            VStack(spacing: 10) {
                if !wrongQuestions.isEmpty {
                    Button {
                        session.retryWrongOnly()
                    } label: {
                        Text(ru ? "Повторить только ошибки (\(wrongQuestions.count))" : "重音/词形错题再练（\(wrongQuestions.count) 题）")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(
                                Capsule()
                                    .fill(Color(red: 0.80, green: 0.27, blue: 0.11))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("morphology.retryWrong")
                }

                Button {
                    session.restartRound(course: course)
                } label: {
                    Text(ru ? "Начать новый раунд" : "再来一轮")
                        .font(.headline)
                        .foregroundStyle(wrongQuestions.isEmpty ? .white : Color("PangyiAccent"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(
                            Capsule()
                                .fill(
                                    wrongQuestions.isEmpty
                                        ? Color(red: 0.80, green: 0.27, blue: 0.11)
                                        : Color("PangyiAccent").opacity(0.14)
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("morphology.start")

                Button {
                    session.returnToPracticeSetup()
                } label: {
                    Text(ru ? "Сменить режим заданий" : "返回选择题型")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }
}
