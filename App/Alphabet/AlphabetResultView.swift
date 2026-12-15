import SwiftUI
import PangyiCore

struct AlphabetResultView: View {
    let ru: Bool
    let summary: AlphabetQuizSummary
    @ObservedObject var speechPlayer: SpeechPlayer
    @State private var speechUnavailable = false
    let onRestartAll: () -> Void
    let onRetryWrong: ([RussianLetter]) -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    private var wrongLetters: [RussianLetter] {
        var seen = Set<String>()
        var result: [RussianLetter] = []
        for record in summary.wrongRecords {
            if seen.insert(record.question.targetLetter.id).inserted {
                result.append(record.question.targetLetter)
            }
        }
        return result
    }

    private var headlineText: String {
        switch summary.accuracyPercentage {
        case 90...100:
            return ru ? "Превосходно!" : "太棒了！字母掌握得很扎实"
        case 70..<90:
            return ru ? "Отличный результат!" : "表现不错，继续巩固细节"
        default:
            return ru ? "Хорошее начало!" : "已经迈出第一步，再练一轮吧"
        }
    }

    private var ringColor: Color {
        switch summary.accuracyPercentage {
        case 80...100:
            return .green
        case 60..<80:
            return Color("PangyiAccent")
        default:
            return Color(red: 0.96, green: 0.54, blue: 0.26)
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                scoreCard
                actionButtons

                if summary.wrongRecords.isEmpty {
                    perfectBadgeCard
                } else {
                    wrongAnswersSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
        .alert("speech.unavailable", isPresented: $speechUnavailable) {
            Button("OK", role: .cancel) {}
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private var scoreCard: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .stroke(Color(.tertiarySystemFill), lineWidth: 14)
                    .frame(width: 128, height: 128)

                Circle()
                    .trim(from: 0, to: summary.accuracy)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 128, height: 128)
                    .animation(.easeOut(duration: 0.6), value: summary.accuracy)

                VStack(spacing: 2) {
                    Text("\(summary.accuracyPercentage)%")
                        .font(.system(.title, design: .rounded).weight(.heavy).monospacedDigit())
                    Text(ru ? "Точность" : "正确率")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            Text(headlineText)
                .font(.title3.weight(.bold))
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                statTile(
                    title: ru ? "Верно" : "答对",
                    value: "\(summary.correctCount)",
                    tint: .green
                )
                statTile(
                    title: ru ? "Ошибки" : "错题",
                    value: "\(summary.wrongRecords.count)",
                    tint: summary.wrongRecords.isEmpty ? .secondary : .orange
                )
                statTile(
                    title: ru ? "Всего" : "总题数",
                    value: "\(summary.totalCount)",
                    tint: Color("PangyiAccent")
                )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func statTile(title: String, value: String, tint: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Color(.tertiarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var actionButtons: some View {
        VStack(spacing: 10) {
            Button {
                onRestartAll()
            } label: {
                Label(ru ? "Пройти ещё раз" : "重新练习（新一轮 10 题）", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(Color("PangyiAccent"))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            if !wrongLetters.isEmpty {
                Button {
                    onRetryWrong(wrongLetters)
                } label: {
                    Label(
                        ru ? "Повторить сложные буквы (\(wrongLetters.count))" : "巩固错题字母（\(wrongLetters.count) 个）",
                        systemImage: "sparkles"
                    )
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color(red: 0.94, green: 0.48, blue: 0.22))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Color(red: 0.96, green: 0.54, blue: 0.26).opacity(colorScheme == .dark ? 0.22 : 0.13))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }

            Button {
                onClose()
            } label: {
                Text(ru ? "Вернуться к алфавиту" : "返回字母表")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    private var perfectBadgeCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.title2)
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 3) {
                Text(ru ? "Ни одной ошибки!" : "本轮全对！")
                    .font(.headline)
                Text(ru ? "Все 10 вопросов решены безупречно." : "这一轮的字母辨识与分类全部正确。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var wrongAnswersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Разбор ошибок (\(summary.wrongRecords.count))" : "错题回顾（\(summary.wrongRecords.count)）")
                .font(.headline)

            ForEach(summary.wrongRecords) { record in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(record.question.targetLetter.displayPair)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(record.question.targetLetter.category.themeColor)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(record.question.targetLetter.category.badgeTint(for: colorScheme))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.question.kind.title(ru: ru))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(record.question.promptPrimary)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(2)
                        }

                        Spacer()

                        if let audio = record.question.audioText {
                            Button {
                                speechUnavailable = !speechPlayer.play(audio)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundStyle(Color("PangyiAccent"))
                                    .frame(width: 38, height: 38)
                                    .background(Color("PangyiAccent").opacity(0.12))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(ru ? "Прослушать" : "听发音")
                        }
                    }

                    HStack(spacing: 12) {
                        Label(
                            "\(ru ? "Ваш ответ:" : "你的选择：") \(record.selectedOption?.label ?? "-")",
                            systemImage: "xmark.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)

                        Label(
                            "\(ru ? "Верно:" : "正确答案：") \(record.question.correctOption?.label ?? "-")",
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                    }

                    Text(record.question.localizedExplanation(ru: ru))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }
}
