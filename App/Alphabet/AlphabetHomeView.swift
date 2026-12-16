import SwiftUI
import PangyiCore

extension RussianLetterCategory {
    var themeColor: Color {
        switch self {
        case .vowel:
            return Color(red: 0.90, green: 0.35, blue: 0.42)
        case .consonant:
            return Color(red: 0.14, green: 0.55, blue: 0.78)
        case .sign:
            return Color(red: 0.54, green: 0.39, blue: 0.82)
        }
    }

    var symbolName: String {
        switch self {
        case .vowel:
            return "waveform"
        case .consonant:
            return "mouth.fill"
        case .sign:
            return "sparkles"
        }
    }

    func cardTint(for colorScheme: ColorScheme) -> Color {
        themeColor.opacity(colorScheme == .dark ? 0.20 : 0.10)
    }

    func badgeTint(for colorScheme: ColorScheme) -> Color {
        themeColor.opacity(colorScheme == .dark ? 0.30 : 0.15)
    }
}

struct AlphabetHomeView: View {
    let ru: Bool
    let letters: [RussianLetter]

    @StateObject private var speechPlayer = SpeechPlayer()
    @Environment(\.colorScheme) private var colorScheme

    @State private var selectedFilter: AlphabetFilter = .all
    @State private var masteredIDs: Set<String> = []
    @State private var lastViewedLetterID: String? = UserDefaults.standard.string(forKey: "pangyi.alphabet.lastViewedLetterID.v1")
    @State private var selectedLetter: RussianLetter?
    @State private var isShowingQuiz = false
    @State private var isShowingListeningDrill = false
    @State private var savedWrongIDs: [String] = AlphabetListeningMistakesStore.load()

    private let gridColumns = [
        GridItem(.adaptive(minimum: 94, maximum: 132), spacing: 12)
    ]

    init(ru: Bool = false, letters: [RussianLetter]) {
        self.ru = ru
        self.letters = letters
    }

    private var sortedLetters: [RussianLetter] {
        letters.sorted { $0.order < $1.order }
    }

    private var filteredLetters: [RussianLetter] {
        RussianAlphabet.filter(sortedLetters, by: selectedFilter)
    }

    private var progress: AlphabetProgress {
        RussianAlphabet.progress(for: sortedLetters, masteredIDs: masteredIDs)
    }

    private var continueLetter: RussianLetter? {
        RussianAlphabet.continueLearningLetter(
            in: sortedLetters,
            masteredIDs: masteredIDs,
            lastViewedID: lastViewedLetterID
        )
    }

    private var savedWrongLetters: [RussianLetter] {
        let byID = Dictionary(uniqueKeysWithValues: sortedLetters.map { ($0.id, $0) })
        return savedWrongIDs.compactMap { byID[$0] }
    }

    var body: some View {
        ScrollViewReader { scrollProxy in
        ScrollView {
            VStack(spacing: 18) {
                heroBanner

                if !savedWrongLetters.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Label(ru ? "Ошибки прошлых раундов" : "上次听错（点击再听）", systemImage: "ear.trianglebadge.exclamationmark")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.orange)
                            Spacer()
                            Button(ru ? "Очистить" : "清空") {
                                AlphabetListeningMistakesStore.clear()
                                savedWrongIDs = []
                            }
                            .font(.caption)
                        }
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(savedWrongLetters) { letter in
                                    Button {
                                        _ = speechPlayer.play(letter.audioText)
                                    } label: {
                                        HStack(spacing: 4) {
                                            Text(letter.displayPair).font(.subheadline.bold())
                                            Image(systemName: "speaker.wave.2.fill").font(.caption2)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 6)
                                        .background(Color.orange.opacity(0.14), in: Capsule())
                                        .foregroundStyle(.primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }

                filterBar

                if filteredLetters.isEmpty {
                    emptyStateCard
                } else {
                    letterGrid
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
        .background(pageBackground.ignoresSafeArea())
        .navigationTitle(ru ? "Алфавит" : "俄语字母表")
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier("screen.alphabet")
        .onChange(of: lastViewedLetterID) { _, newID in
            if let newID, !newID.isEmpty {
                UserDefaults.standard.set(newID, forKey: "pangyi.alphabet.lastViewedLetterID.v1")
            }
        }
        .navigationDestination(item: $selectedLetter) { letter in
            AlphabetDetailView(
                ru: ru,
                letters: sortedLetters,
                initialLetter: letter,
                speechPlayer: speechPlayer,
                masteredIDs: $masteredIDs,
                lastViewedLetterID: $lastViewedLetterID
            )
        }
        .fullScreenCover(isPresented: $isShowingQuiz) {
            AlphabetQuizView(
                ru: ru,
                letters: sortedLetters,
                speechPlayer: speechPlayer
            ) {
                isShowingQuiz = false
            }
        }
        .sheet(isPresented: $isShowingListeningDrill, onDismiss: {
            savedWrongIDs = AlphabetListeningMistakesStore.load()
        }) {
            AlphabetListeningDrillSheet(
                ru: ru,
                letters: sortedLetters,
                speechPlayer: speechPlayer
            )
        }
        .onAppear {
            savedWrongIDs = AlphabetListeningMistakesStore.load()
            if let lid = lastViewedLetterID {
                DispatchQueue.main.async {
                    scrollProxy.scrollTo(lid, anchor: .center)
                }
            }
        }
        .onDisappear {
            speechPlayer.stop()
        }
        }
    }

    private var pageBackground: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(.systemBackground), Color(.secondarySystemBackground)]
                : [Color("PangyiAccent").opacity(0.08), Color(.systemGroupedBackground)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var heroBanner: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ru ? "33 буквы русского языка" : "俄语 33 个字母")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)

                    Text(
                        ru
                            ? "Освоено \(progress.masteredCount) из \(progress.totalCount) (\(progress.completionPercentage)%)"
                            : "已掌握 \(progress.masteredCount) / \(progress.totalCount) 个字母（\(progress.completionPercentage)%）"
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.92))
                }

                Spacer(minLength: 8)

                ZStack {
                    Circle()
                        .fill(.white.opacity(0.22))
                        .frame(width: 48, height: 48)
                    Text("АЯ")
                        .font(.headline.weight(.heavy))
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
            }

            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(.white.opacity(0.25))
                    Capsule()
                        .fill(.white)
                        .frame(width: max(proxy.size.width * progress.completionFraction, progress.masteredCount > 0 ? 12 : 0))
                        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: progress.completionFraction)
                }
            }
            .frame(height: 8)

            HStack(spacing: 8) {
                categoryStatChip(
                    title: ru ? "Гласн." : "元音",
                    mastered: progress.masteredVowels,
                    total: progress.totalVowels
                )
                categoryStatChip(
                    title: ru ? "Согл." : "辅音",
                    mastered: progress.masteredConsonants,
                    total: progress.totalConsonants
                )
                categoryStatChip(
                    title: ru ? "Знаки" : "符号",
                    mastered: progress.masteredSigns,
                    total: progress.totalSigns
                )
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    continueButton
                    quizButton
                }
                VStack(spacing: 10) {
                    continueButton
                    quizButton
                }
            }

            Button {
                speechPlayer.stop()
                isShowingListeningDrill = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "ear.and.waveform")
                    Text(ru ? "Слушать и выбрать букву (33 буквы)" : "听发音选字母（33 字母专项练耳）")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
                .background(.white.opacity(0.20))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .disabled(sortedLetters.count < 4)
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [
                    Color("PangyiAccent"),
                    Color(red: 0.10, green: 0.62, blue: 0.68)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .shadow(color: Color("PangyiAccent").opacity(colorScheme == .dark ? 0.25 : 0.20), radius: 14, y: 6)
    }

    private func categoryStatChip(title: String, mastered: Int, total: Int) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
            Text("\(mastered)/\(total)")
                .font(.caption.monospacedDigit())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(.white.opacity(0.18))
        .clipShape(Capsule())
    }

    private var continueButton: some View {
        Button {
            if let next = continueLetter {
                selectedLetter = next
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "play.circle.fill")
                if let next = continueLetter {
                    Text(ru ? "Продолжить: \(next.uppercase)" : "继续学习 \(next.uppercase)")
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                } else {
                    Text(ru ? "Начать" : "开始学习")
                }
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color("PangyiAccent"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(.white)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(continueLetter == nil)
        .opacity(continueLetter == nil ? 0.55 : 1)
    }

    private var quizButton: some View {
        Button {
            speechPlayer.stop()
            isShowingQuiz = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "gamecontroller.fill")
                Text(ru ? "Викторина" : "趣味练习")
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(Color(red: 0.98, green: 0.56, blue: 0.28))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .disabled(sortedLetters.isEmpty)
        .opacity(sortedLetters.isEmpty ? 0.55 : 1)
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(AlphabetFilter.allCases) { filter in
                    let isSelected = (selectedFilter == filter)
                    let count = RussianAlphabet.count(in: sortedLetters, for: filter)
                    let tintColor = filter.category?.themeColor ?? Color("PangyiAccent")

                    Button {
                        withAnimation(.snappy(duration: 0.25)) {
                            selectedFilter = filter
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(filter.title(ru: ru))
                                .font(.subheadline.weight(.semibold))
                            Text("\(count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(isSelected ? .white.opacity(0.24) : tintColor.opacity(0.14))
                                .clipShape(Capsule())
                        }
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(
                            isSelected
                                ? AnyShapeStyle(tintColor)
                                : AnyShapeStyle(Color(.secondarySystemGroupedBackground))
                        )
                        .clipShape(Capsule())
                        .overlay(
                            Capsule()
                                .strokeBorder(isSelected ? .clear : tintColor.opacity(0.22), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var letterGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 12) {
            ForEach(filteredLetters) { letter in
                Button {
                    selectedLetter = letter
                } label: {
                    AlphabetLetterCard(
                        letter: letter,
                        ru: ru,
                        isMastered: masteredIDs.contains(letter.id),
                        colorScheme: colorScheme
                    )
                }
                .buttonStyle(AlphabetCardPressStyle())
                .accessibilityIdentifier("alphabet.letter.\(letter.order)")
                .accessibilityLabel(
                    ru
                        ? "Буква \(letter.nameRu), \(letter.category.title(ru: true))"
                        : "字母 \(letter.uppercase) \(letter.lowercase)，\(letter.category.title(ru: false))"
                )
            }
        }
    }

    private var emptyStateCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "character.book.closed")
                .font(.largeTitle)
                .foregroundStyle(Color("PangyiAccent"))
            Text(ru ? "Нет букв для отображения" : "暂无字母数据")
                .font(.headline)
            Text(ru ? "Попробуйте выбрать другой фильтр." : "请切换其他分类或稍后重试。")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

private struct AlphabetLetterCard: View {
    let letter: RussianLetter
    let ru: Bool
    let isMastered: Bool
    let colorScheme: ColorScheme

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Text("\(letter.order)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)

                Spacer()

                if isMastered {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.green)
                } else {
                    Circle()
                        .fill(letter.category.themeColor)
                        .frame(width: 8, height: 8)
                }
            }

            Text(letter.displayPair)
                .font(.system(.title, design: .rounded).weight(.bold))
                .foregroundStyle(letter.category.themeColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(letter.nameRu)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)

            Text(letter.category.title(ru: ru))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(letter.category.themeColor)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(letter.category.badgeTint(for: colorScheme))
                .clipShape(Capsule())
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(
                    isMastered ? Color.green.opacity(0.45) : letter.category.themeColor.opacity(0.22),
                    lineWidth: isMastered ? 1.5 : 1
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct AlphabetCardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

private struct AlphabetListeningDrillSheet: View {
    let ru: Bool
    let letters: [RussianLetter]
    @ObservedObject var speechPlayer: SpeechPlayer
    @Environment(\.dismiss) private var dismiss

    @State private var index = 0
    @State private var selectedIndex: Int?
    @State private var score = 0
    @State private var wrongLetters: [RussianLetter] = []
    @State private var finished = false

    private var questions: [AlphabetListeningQuestion] {
        AlphabetListeningQuizBuilder.buildQuestions(from: letters, limit: 10)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if finished {
                    VStack(spacing: 14) {
                        Text(ru ? "Раунд завершён: \(score) / \(questions.count)" : "本轮听音完成：答对 \(score) / \(questions.count)")
                            .font(.headline)
                        if wrongLetters.isEmpty {
                            Label(ru ? "Ошибок нет!" : "本轮全部听对！", systemImage: "checkmark.seal.fill")
                                .foregroundStyle(.green)
                        } else {
                            Text(ru ? "Ошибочные буквы (нажмите, чтобы прослушать снова):" : "本轮听错字母（点击再听一遍）：")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            ForEach(wrongLetters) { letter in
                                HStack {
                                    Text(letter.displayPair).font(.title3.bold())
                                    Text(letter.nameRu).font(.subheadline).foregroundStyle(.secondary)
                                    Spacer()
                                    Button {
                                        _ = speechPlayer.play(letter.audioText)
                                    } label: {
                                        Label(ru ? "Слушать" : "再听一遍", systemImage: "speaker.wave.2.fill")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                            }
                        }
                        Button(ru ? "Закрыть" : "完成返回") { dismiss() }
                            .buttonStyle(.borderedProminent)
                    }
                    Spacer()
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Text(ru ? "Вопрос \(index + 1) / \(questions.count) · Верно: \(score)" : "第 \(index + 1) / \(questions.count) 题 · 已答对 \(score) 题")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)

                    Button {
                        _ = speechPlayer.play(q.target.audioText)
                    } label: {
                        Label(ru ? "Прослушать букву" : "播放字母发音", systemImage: "speaker.wave.2.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .buttonStyle(.borderedProminent)

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, option in
                            let chosen = selectedIndex == optIdx
                            let isCorrect = optIdx == q.correctIndex
                            Button {
                                guard selectedIndex == nil else { return }
                                selectedIndex = optIdx
                                if isCorrect {
                                    score += 1
                                } else {
                                    AlphabetListeningMistakesStore.recordWrong(letterID: q.target.id)
                                    if !wrongLetters.contains(where: { $0.id == q.target.id }) {
                                        wrongLetters.append(q.target)
                                    }
                                }
                            } label: {
                                VStack(spacing: 4) {
                                    Text(option.displayPair)
                                        .font(.title.weight(.bold))
                                    Text(option.nameRu)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(
                                            selectedIndex == nil
                                                ? Color(.secondarySystemGroupedBackground)
                                                : (isCorrect ? Color.green.opacity(0.22) : (chosen ? Color.red.opacity(0.20) : Color(.secondarySystemGroupedBackground)))
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if selectedIndex != nil {
                        Text(q.target.pronunciationZh)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button(index + 1 < questions.count ? (ru ? "Дальше" : "下一题") : (ru ? "Завершить" : "完成练习")) {
                            if index + 1 < questions.count {
                                index += 1
                                selectedIndex = nil
                            } else {
                                finished = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Spacer()
                } else {
                    Text(ru ? "Недостаточно букв для упражнения." : "字母数量不足，无法开始听音练习。")
                        .foregroundStyle(.secondary)
                }
            }
            .padding()
            .navigationTitle(ru ? "Слушать и выбрать букву" : "听发音选字母")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .onDisappear { speechPlayer.stop() }
        }
    }
}
