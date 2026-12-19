import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

struct GrammarLessonView: View {
    let ru: Bool
    let course: GrammarCourse
    let lesson: GrammarLesson
    @ObservedObject var session: GrammarSession
    let onSelectNextLesson: (GrammarLesson) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    private var attempt: GrammarLessonAttempt {
        session.attempt(for: lesson)
    }

    private var lessonProgress: GrammarLessonProgress {
        session.progress(for: lesson.id)
    }

    private var nextLesson: GrammarLesson? {
        course.nextLesson(after: lesson.id)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                headerCard
                ruleCard
                examplesSection
                practiceSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(lesson.localizedTitle(ru: ru))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            session.ensureAttempt(for: lesson)
        }
    }

    private var headerCard: some View {
        let isCompleted = lessonProgress.isCompleted(in: lesson)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label(lesson.group.title(ru: ru), systemImage: lesson.group.iconName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(lesson.group.accentColor)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(lesson.group.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.12))
                    .clipShape(Capsule())

                Spacer()

                if isCompleted {
                    Label(ru ? "Урок пройден" : "已完成", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                }
            }

            Text(lesson.localizedTitle(ru: ru))
                .font(.title2.weight(.bold))
                .fixedSize(horizontal: false, vertical: true)

            Text(ru ? lesson.titleZh : lesson.titleRu)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var ruleCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lightbulb.fill")
                    .foregroundStyle(warmButtonColor)
                Text(ru ? "Правило" : "核心规则")
                    .font(.headline)
            }

            Text(lesson.localizedRule(ru: ru))
                .font(.body)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var examplesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "text.quote")
                    .foregroundStyle(Color("PangyiAccent"))
                Text(ru ? "Примеры (\(lesson.examples.count))" : "双语例句（\(lesson.examples.count)）")
                    .font(.headline)
            }

            VStack(spacing: 10) {
                ForEach(Array(lesson.examples.enumerated()), id: \.offset) { index, example in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color("PangyiAccent"))
                            .frame(width: 24, height: 24)
                            .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.24 : 0.12))
                            .clipShape(Circle())

                        VStack(alignment: .leading, spacing: 4) {
                            Text(example.ru)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Text(example.zh)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
    }

    private var practiceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.bubble.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                    Text(
                        attempt.isRetryWrongOnly
                            ? (ru ? "Работа над ошибками" : "错题重练")
                            : (ru ? "Практика" : "随堂练习")
                    )
                    .font(.headline)
                }

                Spacer()

                if !attempt.isFinished {
                    Text("\(min(attempt.currentIndex + 1, attempt.questions.count)) / \(attempt.questions.count)")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if attempt.isFinished {
                completionCard
            } else if let question = attempt.currentQuestion {
                questionCard(question: question, outcome: attempt.currentOutcome)
            }
        }
    }

    private func questionCard(
        question: GrammarQuestion,
        outcome: GrammarAnswerOutcome?
    ) -> some View {
        let isAnswered = (outcome != nil)

        return VStack(alignment: .leading, spacing: 14) {
            ProgressView(value: attempt.progressFraction)
                .tint(Color("PangyiAccent"))

            Text(question.localizedPrompt(ru: ru))
                .font(.headline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 10) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { index, optionText in
                    let isSelected = (outcome?.selectedIndex == index)
                    let isCorrectOption = (index == question.answerIndex)

                    let borderColor: Color = {
                        guard isAnswered else { return Color(.separator).opacity(0.35) }
                        if isCorrectOption { return .green }
                        if isSelected { return .red }
                        return Color(.separator).opacity(0.2)
                    }()

                    let fillColor: Color = {
                        guard isAnswered else { return Color(.tertiarySystemGroupedBackground) }
                        if isCorrectOption { return Color.green.opacity(colorScheme == .dark ? 0.24 : 0.14) }
                        if isSelected { return Color.red.opacity(colorScheme == .dark ? 0.24 : 0.14) }
                        return Color(.tertiarySystemGroupedBackground).opacity(0.75)
                    }()

                    Button {
                        guard !isAnswered else { return }
                        withAnimation(.snappy(duration: 0.25)) {
                            if let outcome = session.submitAnswer(for: lesson, optionIndex: index) {
                                    #if canImport(UIKit)
                                    if AppPreferencesStore.load().hapticsEnabled {
                                        UINotificationFeedbackGenerator().notificationOccurred(outcome.isCorrect ? .success : .warning)
                                    }
                                    #endif
                                }
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Text(optionText)
                                .font(.body.weight(.semibold))
                                .foregroundStyle(.primary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 8)

                            if isAnswered && isCorrectOption {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.green)
                            } else if isAnswered && isSelected {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.red)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .background(fillColor)
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(borderColor, lineWidth: isAnswered && (isCorrectOption || isSelected) ? 2 : 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(isAnswered)
                    .accessibilityIdentifier("grammar.option.\(index)")
                }
            }

            if let outcome {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: outcome.isCorrect ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                            .foregroundStyle(outcome.isCorrect ? .green : .orange)
                        Text(
                            outcome.isCorrect
                                ? (ru ? "Верно!" : "回答正确！")
                                : (ru ? "Есть ошибка — проверьте правило" : "答错了，看看解析")
                        )
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(outcome.isCorrect ? .green : .orange)
                    }

                    Text(question.localizedWhy(ru: ru))
                        .font(.subheadline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    (outcome.isCorrect ? Color.green : Color.orange)
                        .opacity(colorScheme == .dark ? 0.18 : 0.10)
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .bottom)))

                let isLastQuestion = (attempt.currentIndex + 1 >= attempt.questions.count)
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        session.advance(for: lesson)
                    }
                } label: {
                    Text(
                        isLastQuestion
                            ? (ru ? "Завершить урок" : "查看本课结果")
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
                .accessibilityIdentifier("grammar.next")
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private var completionCard: some View {
        let wrongCount = attempt.wrongQuestions.count

        return VStack(spacing: 16) {
            Image(systemName: wrongCount == 0 ? "trophy.fill" : "sparkles")
                .font(.system(size: 38))
                .foregroundStyle(wrongCount == 0 ? .yellow : warmButtonColor)

            VStack(spacing: 4) {
                Text(
                    wrongCount == 0
                        ? (ru ? "Отлично! Все ответы верны" : "太棒了！本轮全部答对")
                        : (ru ? "Практика завершена" : "本课练习已完成")
                )
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)

                Text(
                    ru
                        ? "Верно: \(attempt.correctCount) из \(attempt.questions.count) (\(attempt.accuracyPercentage)%)"
                        : "答对 \(attempt.correctCount) / \(attempt.questions.count) 题 · 正确率 \(attempt.accuracyPercentage)%"
                )
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
            }

            VStack(spacing: 10) {
                if wrongCount > 0 {
                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            _ = session.startRetryWrong(for: lesson)
                        }
                    } label: {
                        Label(
                            ru ? "Повторить только ошибки (\(wrongCount))" : "仅重练错题（\(wrongCount) 题）",
                            systemImage: "arrow.counterclockwise"
                        )
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(warmButtonColor)
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let nextLesson {
                    Button {
                        onSelectNextLesson(nextLesson)
                    } label: {
                        Label(
                            ru ? "Следующий урок: \(nextLesson.titleRu)" : "下一课：\(nextLesson.titleZh)",
                            systemImage: "arrow.right.circle.fill"
                        )
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .padding(.horizontal, 14)
                        .background(Color("PangyiAccent"))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        _ = session.startFreshAttempt(for: lesson)
                    }
                } label: {
                    Text(ru ? "Пройти урок заново" : "重新练习本课")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}
