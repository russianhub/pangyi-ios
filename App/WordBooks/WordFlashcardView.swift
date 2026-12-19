import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

struct WordFlashcardView: View {
    let ru: Bool
    let book: WordBook
    let studyRepository: StudyRepository
    @ObservedObject var session: WordBooksSession
    @ObservedObject var speechPlayer: SpeechPlayer
    let onStartQuiz: ([WordEntry]?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme

    private var round: WordFlashcardRound {
        get { session.activeRound(for: book.id) ?? WordFlashcardRound(bookID: book.id, words: []) }
        nonmutating set { session.updateFlashcardRound(newValue) }
    }
    @State private var isCurrentWordFavorited = false
    @State private var wordAudioTrigger = 0
    @State private var slowWordAudioTrigger = 0
    @State private var exampleAudioTrigger = 0
    @State private var copiedCurrentWord = false
    @State private var savedAgainBatchCount: Int? = nil
    @State private var offlineIndex: OfflineLexiconIndex? = nil

    private static let fallbackLexicon = OfflineLexiconIndex()
    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    var body: some View {
        Group {
            if round.words.isEmpty {
                emptyWordsState
            } else if round.isFinished {
                roundSummaryView
            } else if let word = round.currentWord {
                flashcardStudyBody(word: word)
                    .id(word.id)
            }
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(book.localizedTitle(ru: ru))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if offlineIndex == nil {
                offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
            }
        }
        .onAppear {
            refreshFavoriteState()
            autoSpeakIfEnabled(for: round.currentWord)
        }
        .onChange(of: round.currentWord?.id) { _, _ in
            speechPlayer.stop()
            copiedCurrentWord = false
            refreshFavoriteState()
            autoSpeakIfEnabled(for: round.currentWord)
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private func flashcardStudyBody(word: WordEntry) -> some View {
        ScrollView {
            VStack(spacing: 18) {
                progressHeader
                cardSurface(word: word)
                actionArea(word: word)
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, 28)
        }
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text(
                    ru
                        ? "Слово \(min(round.currentIndex + 1, round.words.count)) из \(round.words.count)"
                        : "本轮第 \(min(round.currentIndex + 1, round.words.count)) / \(round.words.count) 词"
                )
                .font(.subheadline.weight(.bold).monospacedDigit())

                Spacer()

                HStack(spacing: 10) {
                    Label("\(round.knownWordIDs.count)", systemImage: "checkmark.circle.fill")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.green)
                    Label("\(round.againWordIDs.count)", systemImage: "arrow.counterclockwise.circle.fill")
                        .font(.caption.weight(.bold).monospacedDigit())
                        .foregroundStyle(.orange)
                }
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color(.tertiarySystemFill))
                    Capsule()
                        .fill(Color("PangyiAccent"))
                        .frame(width: proxy.size.width * round.progressFraction)
                        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: round.progressFraction)
                }
            }
            .frame(height: 8)
        }
    }

    private func cardSurface(word: WordEntry) -> some View {
        VStack(spacing: 18) {
            HStack {
                Text(book.level)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("PangyiAccent"))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color("PangyiAccent").opacity(0.14))
                    .clipShape(Capsule())

                Spacer()

                HStack(spacing: 8) {
                    Button {
                        copyWord(word)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedCurrentWord ? "checkmark" : "doc.on.doc")
                            Text(copiedCurrentWord ? (ru ? "Скопировано" : "已复制") : (ru ? "Копир." : "复制"))
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(copiedCurrentWord ? .green : .secondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            copiedCurrentWord
                                ? Color.green.opacity(colorScheme == .dark ? 0.22 : 0.12)
                                : Color(.tertiarySystemFill)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        let item = word.makeStudyItem()
                        isCurrentWordFavorited = studyRepository.toggleFavorite(item)
                        triggerLightHaptic()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isCurrentWordFavorited ? "bookmark.fill" : "bookmark")
                            Text(
                                isCurrentWordFavorited
                                    ? (ru ? "В избранном" : "已收藏")
                                    : (ru ? "В избранное" : "收藏")
                            )
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isCurrentWordFavorited ? warmButtonColor : .secondary)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(
                            isCurrentWordFavorited
                                ? warmButtonColor.opacity(colorScheme == .dark ? 0.24 : 0.12)
                                : Color(.tertiarySystemFill)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            VStack(spacing: 14) {
                StressedRussianText(word.stressed)
                    .font(.system(size: 38, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        _ = speechPlayer.play(word.lemma)
                        wordAudioTrigger += 1
                        triggerLightHaptic()
                    } label: {
                        Label(ru ? "Прослушать" : "朗读单词", systemImage: "speaker.wave.2.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color("PangyiAccent"))
                            .symbolEffect(.bounce, value: wordAudioTrigger)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 9)
                            .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        _ = speechPlayer.play(word.lemma, rateMultiplier: 0.7)
                        slowWordAudioTrigger += 1
                        triggerLightHaptic()
                    } label: {
                        Label(ru ? "0.7× Медл." : "0.7× 慢读", systemImage: "tortoise.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.orange)
                            .symbolEffect(.bounce, value: slowWordAudioTrigger)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 12)

            if round.isRevealed {
                Divider()

                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(word.localizedPos(ru: ru))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color("PangyiAccent"))
                            .clipShape(Capsule())

                        Text(word.meaningZh)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            StressedRussianText(annotatedExample(for: word.exampleRu))
                                .font(.body.weight(.medium))
                                .foregroundStyle(.primary)
                                .fixedSize(horizontal: false, vertical: true)

                            Spacer(minLength: 4)

                            HStack(spacing: 6) {
                                Button {
                                    _ = speechPlayer.play(word.exampleRu, rateMultiplier: 0.7)
                                    triggerLightHaptic()
                                } label: {
                                    Text("0.7×")
                                        .font(.caption2.weight(.bold).monospacedDigit())
                                        .foregroundStyle(.orange)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 6)
                                        .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12))
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ru ? "Медленно прослушать пример" : "0.7倍慢速朗读例句")

                                Button {
                                    _ = speechPlayer.play(word.exampleRu)
                                    exampleAudioTrigger += 1
                                    triggerLightHaptic()
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(Color("PangyiAccent"))
                                        .symbolEffect(.bounce, value: exampleAudioTrigger)
                                        .frame(width: 34, height: 34)
                                        .background(Color("PangyiAccent").opacity(0.12))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ru ? "Прослушать пример" : "朗读例句")
                            }
                        }

                        Text(word.exampleZh)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.tertiarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                Text(ru ? "Нажмите на карточку, чтобы открыть значение и пример" : "先回忆词义，轻点卡片或下方按钮翻看答案与例句")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.top, 4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 280)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.05), radius: 12, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .onTapGesture {
            guard !round.isRevealed else { return }
            revealCurrentCard(word: word)
        }
    }

    @ViewBuilder
    private func actionArea(word: WordEntry) -> some View {
        if !round.isRevealed {
            Button {
                revealCurrentCard(word: word)
            } label: {
                Label(ru ? "Показать ответ" : "翻看释义与例句", systemImage: "eye.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(warmButtonColor)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("wordbooks.reveal")
        } else {
            HStack(spacing: 12) {
                Button {
                    handleAgain()
                } label: {
                    Label(ru ? "Повторить" : "再练", systemImage: "arrow.counterclockwise")
                        .font(.headline)
                        .foregroundStyle(Color(red: 0.85, green: 0.42, blue: 0.14))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wordbooks.again")

                Button {
                    handleKnown()
                } label: {
                    Label(ru ? "Знаю" : "认识", systemImage: "checkmark")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(Color.green)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wordbooks.known")
            }
        }
    }

    private var roundSummaryView: some View {
        let bookProgress = session.progress(for: book.id)
        let mastered = bookProgress.masteredCount(in: book)
        let againWords = round.words.filter { round.againWordIDs.contains($0.id) }

        return ScrollView {
            VStack(spacing: 18) {
                VStack(spacing: 14) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 42))
                        .foregroundStyle(warmButtonColor)

                    Text(ru ? "Раунд завершён!" : "本轮背词完成！")
                        .font(.title2.weight(.bold))

                    Text(
                        ru
                            ? "Книга «\(book.titleRu)»: освоено \(mastered) из \(book.wordCount)"
                            : "「\(book.titleZh)」当前已掌握 \(mastered) / \(book.wordCount) 词"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    HStack(spacing: 12) {
                        summaryStat(title: ru ? "Знаю" : "本轮认识", value: "\(round.knownWordIDs.count)", tint: .green)
                        summaryStat(title: ru ? "Повторить" : "待再练", value: "\(round.againWordIDs.count)", tint: .orange)
                        summaryStat(title: ru ? "Всего" : "本轮词数", value: "\(round.words.count)", tint: Color("PangyiAccent"))
                    }
                }
                .padding(22)
                .frame(maxWidth: .infinity)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                if !againWords.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label(ru ? "Слова для повторения" : "本轮待巩固难词（\(againWords.count)）", systemImage: "flame.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(.orange)
                            Spacer()
                            Button {
                                for w in againWords {
                                    studyRepository.upsertFavorite(w.makeStudyItem())
                                }
                                savedAgainBatchCount = againWords.count
                                triggerSuccessHaptic()
                            } label: {
                                Label(
                                    savedAgainBatchCount != nil
                                        ? (ru ? "Добавлено ✓" : "已全部入复习本 ✓")
                                        : (ru ? "Все в повторение" : "一键全入复习本"),
                                    systemImage: savedAgainBatchCount != nil ? "checkmark.circle.fill" : "plus.circle.fill"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(savedAgainBatchCount != nil ? .green : Color("PangyiAccent"))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    (savedAgainBatchCount != nil ? Color.green : Color("PangyiAccent"))
                                        .opacity(colorScheme == .dark ? 0.22 : 0.12)
                                )
                                .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(againWords) { item in
                            HStack(spacing: 10) {
                                StressedRussianText(item.stressed)
                                    .font(.subheadline.weight(.semibold))
                                Text(item.meaningZh)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                Button {
                                    _ = speechPlayer.play(item.lemma)
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.caption2)
                                        .foregroundStyle(Color("PangyiAccent"))
                                        .padding(6)
                                        .background(Color("PangyiAccent").opacity(0.12))
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemGroupedBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                }

                VStack(spacing: 10) {
                    Button {
                        onStartQuiz(round.words)
                    } label: {
                        Label(ru ? "Закрепить в тренировке" : "趁热打铁：练习本轮单词", systemImage: "checklist")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(warmButtonColor)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        savedAgainBatchCount = nil
                        withAnimation(.snappy(duration: 0.25)) {
                            _ = session.startNewFlashcardRound(for: book, roundSize: session.preferredRoundSize)
                        }
                    } label: {
                        Label(ru ? "Следующий раунд" : "再背一轮（\(session.preferredRoundSize.title(ru: ru))）", systemImage: "arrow.clockwise")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color("PangyiAccent"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.22 : 0.12))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        dismiss()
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
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .padding(.bottom, 32)
        }
    }

    private func summaryStat(title: String, value: String, tint: Color) -> some View {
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

    private var emptyWordsState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text(ru ? "В этой книге пока нет слов" : "该词书暂无词条")
                .font(.headline)
            Button(ru ? "Назад" : "返回") {
                dismiss()
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func revealCurrentCard(word: WordEntry) {
        triggerLightHaptic()
        withAnimation(.snappy(duration: 0.25)) {
            round.reveal()
        }
        if AppPreferencesStore.load().autoSpeakOnFlip {
            _ = speechPlayer.play(word.exampleRu)
        }
    }

    private func autoSpeakIfEnabled(for word: WordEntry?) {
        guard let word, !round.isFinished, AppPreferencesStore.load().autoSpeakOnFlip else { return }
        _ = speechPlayer.play(word.lemma)
    }

    private func annotatedExample(for sentence: String) -> String {
        RussianStressAnnotator.annotate(sentence, using: offlineIndex ?? Self.fallbackLexicon).annotatedText
    }

    private func copyWord(_ word: WordEntry) {
        #if canImport(UIKit)
        let text = AppPreferencesStore.load().showStressHighlights ? word.stressed : word.lemma
        UIPasteboard.general.string = "\(text) — \(word.meaningZh)"
        #endif
        copiedCurrentWord = true
        triggerLightHaptic()
    }

    private func handleKnown() {
        guard round.isRevealed else { return }
        triggerSuccessHaptic()
        withAnimation(.snappy(duration: 0.25)) {
            if let word = round.markKnown() {
                session.markWordKnown(bookID: book.id, wordID: word.id)
            }
        }
    }

    private func handleAgain() {
        guard round.isRevealed else { return }
        triggerLightHaptic()
        withAnimation(.snappy(duration: 0.25)) {
            if let word = round.markAgain() {
                session.markWordAgain(bookID: book.id, wordID: word.id)
            }
        }
    }

    private func triggerLightHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    private func triggerSuccessHaptic() {
        #if canImport(UIKit)
        guard AppPreferencesStore.load().hapticsEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    private func refreshFavoriteState() {
        guard let word = round.currentWord else {
            isCurrentWordFavorited = false
            return
        }
        isCurrentWordFavorited = studyRepository.contains(id: word.makeStudyItem().id)
    }
}
