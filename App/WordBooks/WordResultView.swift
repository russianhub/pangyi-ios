import SwiftUI
import PangyiCore

struct WordResultView: View {
    let ru: Bool
    let book: WordBook
    let summary: WordQuizSummary
    let studyRepository: StudyRepository
    @ObservedObject var speechPlayer: SpeechPlayer
    let onRetryWrong: ([WordEntry]) -> Void
    let onRestartRound: () -> Void
    let onClose: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var favoriteIDs: Set<String> = []

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    private var ringColor: Color {
        switch summary.accuracyPercentage {
        case 80...100:
            return .green
        case 60..<80:
            return Color("PangyiAccent")
        default:
            return warmButtonColor
        }
    }

    private var headlineText: String {
        switch summary.accuracyPercentage {
        case 90...100:
            return ru ? "Отличное знание слов!" : "掌握得很扎实！"
        case 70..<90:
            return ru ? "Хороший результат!" : "表现不错，继续巩固错词"
        default:
            return ru ? "Отличная разминка!" : "再练一轮会更顺手"
        }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                scoreCard
                actionButtons

                if summary.wrongRecords.isEmpty {
                    perfectCard
                } else {
                    wrongRecordsSection
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 32)
        }
        .onAppear {
            refreshFavorites()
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
                    .frame(width: 126, height: 126)

                Circle()
                    .trim(from: 0, to: summary.accuracy)
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 126, height: 126)
                    .animation(.easeOut(duration: 0.55), value: summary.accuracy)

                VStack(spacing: 2) {
                    Text("\(summary.accuracyPercentage)%")
                        .font(.system(.title, design: .rounded).weight(.heavy).monospacedDigit())
                    Text(ru ? "Точность" : "正确率")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            VStack(spacing: 4) {
                Text(headlineText)
                    .font(.title3.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(book.localizedTitle(ru: ru))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 12) {
                statTile(title: ru ? "Верно" : "答对", value: "\(summary.correctCount)", tint: .green)
                statTile(
                    title: ru ? "Ошибки" : "错词",
                    value: "\(summary.wrongRecords.count)",
                    tint: summary.wrongRecords.isEmpty ? .secondary : .orange
                )
                statTile(title: ru ? "Всего" : "总题数", value: "\(summary.totalCount)", tint: Color("PangyiAccent"))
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
            if !summary.wrongWords.isEmpty {
                Button {
                    onRetryWrong(summary.wrongWords)
                } label: {
                    Label(
                        ru ? "Повторить ошибки (\(summary.wrongWords.count))" : "错词回练（\(summary.wrongWords.count) 词）",
                        systemImage: "sparkles"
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

            Button {
                onRestartRound()
            } label: {
                Label(ru ? "Ещё один раунд" : "再来一轮", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .foregroundStyle(summary.wrongWords.isEmpty ? .white : Color("PangyiAccent"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(
                        summary.wrongWords.isEmpty
                            ? Color("PangyiAccent")
                            : Color("PangyiAccent").opacity(colorScheme == .dark ? 0.22 : 0.12)
                    )
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                onClose()
            } label: {
                Text(ru ? "Вернуться к словарям" : "返回我的词书")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    private var perfectCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "trophy.fill")
                .font(.title2)
                .foregroundStyle(.yellow)
            VStack(alignment: .leading, spacing: 3) {
                Text(ru ? "Без единой ошибки!" : "本轮全部答对！")
                    .font(.headline)
                Text(ru ? "Все слова в этом раунде решены верно." : "这一轮所有题型都准确完成。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var wrongRecordsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Ошибки раунда (\(summary.wrongRecords.count))" : "本轮错词（\(summary.wrongRecords.count)）")
                .font(.headline)

            ForEach(summary.wrongRecords) { record in
                let word = record.question.targetWord
                let itemID = word.makeStudyItem().id
                let isFavorited = favoriteIDs.contains(itemID)

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(record.question.kind.title(ru: ru))
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(word.stressed)
                                .font(.title3.weight(.bold))
                                .fixedSize(horizontal: false, vertical: true)
                            Text("\(word.localizedPos(ru: ru)) · \(word.meaningZh)")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: 6)

                        HStack(spacing: 8) {
                            Button {
                                _ = speechPlayer.play(word.lemma)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .foregroundStyle(Color("PangyiAccent"))
                                    .frame(width: 36, height: 36)
                                    .background(Color("PangyiAccent").opacity(0.12))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(ru ? "Прослушать \(word.lemma)" : "朗读 \(word.lemma)")

                            Button {
                                let toggled = studyRepository.toggleFavorite(word.makeStudyItem())
                                if toggled {
                                    favoriteIDs.insert(itemID)
                                } else {
                                    favoriteIDs.remove(itemID)
                                }
                            } label: {
                                Image(systemName: isFavorited ? "bookmark.fill" : "bookmark")
                                    .foregroundStyle(isFavorited ? warmButtonColor : .secondary)
                                    .frame(width: 36, height: 36)
                                    .background(Color(.tertiarySystemFill))
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(isFavorited ? (ru ? "Убрать из избранного" : "取消收藏") : (ru ? "В избранное" : "收藏"))
                        }
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            "\(ru ? "Ваш ответ:" : "你的回答：") \(record.userDisplayAnswer)",
                            systemImage: "xmark.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.red)

                        Label(
                            "\(ru ? "Правильно:" : "正确答案：") \(record.correctDisplayAnswer)",
                            systemImage: "checkmark.circle.fill"
                        )
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.green)
                    }
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private func refreshFavorites() {
        var ids = Set<String>()
        for record in summary.wrongRecords {
            let itemID = record.question.targetWord.makeStudyItem().id
            if studyRepository.contains(id: itemID) {
                ids.insert(itemID)
            }
        }
        favoriteIDs = ids
    }
}
