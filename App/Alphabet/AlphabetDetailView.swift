import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

struct AlphabetDetailView: View {
    let ru: Bool
    let letters: [RussianLetter]
    @ObservedObject var speechPlayer: SpeechPlayer
    @State private var speechUnavailable = false
    @Binding var masteredIDs: Set<String>
    @Binding var lastViewedLetterID: String?

    @Environment(\.colorScheme) private var colorScheme
    @State private var currentLetter: RussianLetter
    @State private var letterAudioTrigger = 0
    @State private var playedExampleID: String?
    @State private var exampleAudioTrigger = 0

    init(
        ru: Bool,
        letters: [RussianLetter],
        initialLetter: RussianLetter,
        speechPlayer: SpeechPlayer,
        masteredIDs: Binding<Set<String>>,
        lastViewedLetterID: Binding<String?>
    ) {
        self.ru = ru
        self.letters = letters
        self.speechPlayer = speechPlayer
        self._masteredIDs = masteredIDs
        self._lastViewedLetterID = lastViewedLetterID
        self._currentLetter = State(initialValue: initialLetter)
    }

    private var isMastered: Bool {
        masteredIDs.contains(currentLetter.id)
    }

    private var previousLetter: RussianLetter? {
        RussianAlphabet.previousLetter(before: currentLetter, in: letters)
    }

    private var nextLetter: RussianLetter? {
        RussianAlphabet.nextLetter(after: currentLetter, in: letters)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                heroCard
                phoneticsCard
                mouthTipCard

                if let note = currentLetter.localizedSpecialNote(ru: ru), !note.isEmpty {
                    specialNoteCard(note: note)
                }

                examplesSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .id(currentLetter.id)
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("\(currentLetter.order) / \(max(letters.count, 1))")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            bottomNavigationBar
        }
        .onAppear {
            lastViewedLetterID = currentLetter.id
        }
        .onChange(of: currentLetter.id) { _, newID in
            lastViewedLetterID = newID
            speechPlayer.stop()
        }
        .alert("speech.unavailable", isPresented: $speechUnavailable) {
            Button("OK", role: .cancel) {}
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private var heroCard: some View {
        VStack(spacing: 14) {
            HStack {
                Label(currentLetter.category.title(ru: ru), systemImage: currentLetter.category.symbolName)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(currentLetter.category.themeColor)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(currentLetter.category.badgeTint(for: colorScheme))
                    .clipShape(Capsule())

                Spacer()

                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.75)) {
                        toggleMastered()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isMastered ? "checkmark.circle.fill" : "circle")
                        Text(
                            isMastered
                                ? (ru ? "Изучено" : "已掌握")
                                : (ru ? "Отметить" : "标记掌握")
                        )
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isMastered ? .white : .primary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(isMastered ? Color.green : Color(.tertiarySystemFill))
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }

            HStack(alignment: .firstTextBaseline, spacing: 22) {
                VStack(spacing: 4) {
                    Text(currentLetter.displayPair)
                        .font(.system(size: 68, weight: .bold, design: .rounded))
                        .foregroundStyle(currentLetter.category.themeColor)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(ru ? "Печатная" : "印刷体")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Divider()
                    .frame(height: 54)

                VStack(spacing: 4) {
                    Text(currentLetter.displayPair)
                        .font(.system(size: 64, weight: .medium, design: .serif))
                        .italic()
                        .foregroundStyle(currentLetter.category.themeColor.opacity(0.88))
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(ru ? "Курсив / рукоп." : "斜体 / 手写参考")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)

            HStack(spacing: 12) {
                infoPill(
                    label: ru ? "Название" : "字母名称",
                    value: currentLetter.nameRu
                )
                infoPill(
                    label: ru ? "Звук (МФА)" : "实际音值",
                    value: currentLetter.isSilentSign
                        ? (ru ? "Нет звука" : "无独立音值")
                        : currentLetter.ipa
                )
            }

            HStack(spacing: 10) {
                Button {
                    speechUnavailable = !speechPlayer.play(currentLetter.audioText)
                    letterAudioTrigger += 1
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    #endif
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "speaker.wave.2.fill")
                            .symbolEffect(.bounce, value: letterAudioTrigger)
                        Text(
                            currentLetter.isSilentSign
                                ? (ru ? "Название знака" : "朗读符号名称")
                                : (ru ? "Прослушать букву" : "听字母发音")
                        )
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(currentLetter.category.themeColor)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    speechUnavailable = !speechPlayer.play(currentLetter.audioText, rateMultiplier: 0.7)
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                    #endif
                } label: {
                    Label("0.7×", systemImage: "tortoise.fill")
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 13)
                        .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(18)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(currentLetter.category.themeColor.opacity(0.24), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private func infoPill(label: String, value: String) -> some View {
        VStack(spacing: 3) {
            Text(label)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .background(currentLetter.category.cardTint(for: colorScheme))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var phoneticsCard: some View {
        detailSectionCard(
            icon: "waveform.and.mic",
            tint: Color("PangyiAccent"),
            title: ru ? "Произношение и звучание" : "规范发音说明",
            content: currentLetter.localizedPronunciation(ru: ru)
        )
    }

    private var mouthTipCard: some View {
        detailSectionCard(
            icon: "face.smiling",
            tint: Color(red: 0.94, green: 0.56, blue: 0.24),
            title: ru ? "Артикуляция и советы" : "发音技巧与口型提示",
            content: currentLetter.localizedMouthTip(ru: ru)
        )
    }

    private func specialNoteCard(note: String) -> some View {
        detailSectionCard(
            icon: "lightbulb.fill",
            tint: Color(red: 0.54, green: 0.39, blue: 0.82),
            title: ru ? "Важная особенность" : "重点与特殊用法",
            content: note
        )
    }

    private func detailSectionCard(
        icon: String,
        tint: Color,
        title: String,
        content: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)
            }

            Text(content)
                .font(.body)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var examplesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ru ? "Примеры слов" : "初学者例词")
                    .font(.headline)
                Spacer()
                if !currentLetter.canStartNativeWord {
                    Text(ru ? "Внутри слова" : "常位于词中或词尾")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(currentLetter.category.themeColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(currentLetter.category.badgeTint(for: colorScheme))
                        .clipShape(Capsule())
                }
            }

            ForEach(currentLetter.examples) { example in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            StressedRussianText(example.stressedWord)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(.primary)

                            Text(example.transcription)
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                        }

                        Text(example.meaningZh)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.primary.opacity(0.88))

                        if ru {
                            Text(example.meaningRu)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 8)

                    HStack(spacing: 6) {
                        Button {
                            speechUnavailable = !speechPlayer.play(example.word, rateMultiplier: 0.7)
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                        } label: {
                            Text("0.7×")
                                .font(.caption2.weight(.bold).monospacedDigit())
                                .foregroundStyle(.orange)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 7)
                                .background(Color.orange.opacity(colorScheme == .dark ? 0.22 : 0.12))
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            speechUnavailable = !speechPlayer.play(example.word)
                            playedExampleID = example.id
                            exampleAudioTrigger += 1
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(currentLetter.category.themeColor)
                                .symbolEffect(
                                    .bounce,
                                    value: playedExampleID == example.id ? exampleAudioTrigger : 0
                                )
                                .frame(width: 42, height: 42)
                                .background(currentLetter.category.badgeTint(for: colorScheme))
                                .clipShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .accessibilityLabel(
                        ru ? "Произнести слово \(example.word)" : "朗读例词 \(example.word)"
                    )
                }
                .padding(14)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    private var bottomNavigationBar: some View {
        HStack(spacing: 12) {
            Button {
                if let prev = previousLetter {
                    withAnimation(.snappy(duration: 0.25)) {
                        currentLetter = prev
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.left")
                    Text(
                        previousLetter.map { ru ? "\($0.uppercase) · Назад" : "上一个 \($0.uppercase)" }
                            ?? (ru ? "Назад" : "上一个")
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(previousLetter == nil)
            .opacity(previousLetter == nil ? 0.45 : 1)

            Button {
                if let next = nextLetter {
                    withAnimation(.snappy(duration: 0.25)) {
                        currentLetter = next
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(
                        nextLetter.map { ru ? "Далее · \($0.uppercase)" : "下一个 \($0.uppercase)" }
                            ?? (ru ? "Далее" : "下一个")
                    )
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    Image(systemName: "chevron.right")
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color("PangyiAccent"))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(nextLetter == nil)
            .opacity(nextLetter == nil ? 0.45 : 1)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
    }

    private func toggleMastered() {
        #if canImport(UIKit)
        if AppPreferencesStore.load().hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        #endif
        if masteredIDs.contains(currentLetter.id) {
            masteredIDs.remove(currentLetter.id)
        } else {
            masteredIDs.insert(currentLetter.id)
        }
    }
}
