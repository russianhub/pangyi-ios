import SwiftUI
import PangyiCore

@MainActor
final class WordBooksSession: ObservableObject {
    @Published var state: WordBooksMemoryState {
        didSet {
            state.save()
        }
    }

    @Published var quizzes: [String: WordQuizSession] = [:]

    init() {
        self.state = WordBooksMemoryState.load()
    }

    var shelfBookIDs: [String] {
        state.shelfBookIDs
    }

    var activeBookID: String? {
        state.activeBookID
    }

    var preferredRoundSize: WordRoundSize {
        get { state.preferredRoundSize }
        set { state.preferredRoundSize = newValue }
    }

    func isInShelf(bookID: String) -> Bool {
        state.isInShelf(bookID: bookID)
    }

    func progress(for bookID: String) -> WordBookProgress {
        state.progress(for: bookID)
    }

    func activeRound(for bookID: String) -> WordFlashcardRound? {
        state.activeRound(for: bookID)
    }

    func addBook(_ bookID: String) {
        state.addBook(bookID)
    }

    func selectActiveBook(_ bookID: String) {
        state.selectActiveBook(bookID)
    }

    func removeBook(_ bookID: String) {
        state.removeBook(bookID)
    }

    func ensureFlashcardRound(for book: WordBook, roundSize: WordRoundSize? = nil) -> WordFlashcardRound {
        state.ensureFlashcardRound(for: book, roundSize: roundSize)
    }

    @discardableResult
    func ensureFlashcardRound(for book: WordBook, focusingWordID wordID: String, roundSize: WordRoundSize? = nil) -> WordFlashcardRound {
        state.ensureFlashcardRound(for: book, focusingWordID: wordID, roundSize: roundSize)
    }

    @discardableResult
    func startNewFlashcardRound(for book: WordBook, roundSize: WordRoundSize) -> WordFlashcardRound {
        state.startNewFlashcardRound(for: book, roundSize: roundSize)
    }

    func updateFlashcardRound(_ round: WordFlashcardRound) {
        state.updateFlashcardRound(round)
    }

    func markWordKnown(bookID: String, wordID: String) {
        state.markWordKnown(bookID: bookID, wordID: wordID)
    }

    func markWordAgain(bookID: String, wordID: String) {
        state.markWordAgain(bookID: bookID, wordID: wordID)
    }

    func recordQuizOutcome(bookID: String, wordID: String, isCorrect: Bool) {
        state.recordQuizOutcome(bookID: bookID, wordID: wordID, isCorrect: isCorrect)
    }
}

struct WordBookCoverView: View {
    let book: WordBook
    var size: CGFloat = 62

    private var palette: (Color, Color, String) {
        switch book.id {
        case "daily":
            return (Color(red: 0.96, green: 0.52, blue: 0.28), Color(red: 0.90, green: 0.35, blue: 0.32), "Д")
        case "campus":
            return (Color(red: 0.16, green: 0.49, blue: 0.92), Color(red: 0.26, green: 0.36, blue: 0.84), "У")
        case "travel":
            return (Color(red: 0.08, green: 0.66, blue: 0.62), Color(red: 0.10, green: 0.50, blue: 0.72), "П")
        default:
            let initial = book.titleRu.first.map { String($0).uppercased() } ?? "А"
            return (Color("PangyiAccent"), Color(red: 0.12, green: 0.48, blue: 0.82), initial)
        }
    }

    var body: some View {
        let colors = palette
        ZStack {
            LinearGradient(
                colors: [colors.0, colors.1],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            Circle()
                .fill(.white.opacity(0.18))
                .frame(width: size * 0.72, height: size * 0.72)
                .offset(x: size * 0.26, y: -size * 0.24)

            RoundedRectangle(cornerRadius: size * 0.16, style: .continuous)
                .fill(.white.opacity(0.14))
                .frame(width: size * 0.52, height: size * 0.22)
                .rotationEffect(.degrees(-14))
                .offset(x: -size * 0.22, y: size * 0.28)

            VStack(spacing: 2) {
                Text(colors.2)
                    .font(.system(size: size * 0.42, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                Text(book.level)
                    .font(.system(size: max(9, size * 0.16), weight: .bold, design: .rounded))
                    .foregroundStyle(.white.opacity(0.92))
            }
        }
        .frame(width: size, height: size * 1.18)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.24, style: .continuous))
        .shadow(color: colors.1.opacity(0.25), radius: 6, y: 3)
        .accessibilityHidden(true)
    }
}

struct WordBooksHomeView: View {
    let ru: Bool
    let books: [WordBook]
    let studyRepository: StudyRepository
    @ObservedObject var session: WordBooksSession

    @StateObject private var speechPlayer = SpeechPlayer()
    @Environment(\.colorScheme) private var colorScheme

    @State private var searchQuery = ""
    @State private var selectedThemeID: String?
    @State private var pendingRemovalBook: WordBook?
    @State private var activeFlashcardBook: WordBook?
    @State private var activeQuizDestination: WordBook?
    @State private var activeWalkmanBook: WordBook?
    @State private var activeSpellingBook: WordBook?

    private let warmButtonColor = Color(red: 0.80, green: 0.27, blue: 0.13)

    init(
        ru: Bool,
        books: [WordBook],
        studyRepository: StudyRepository,
        session: WordBooksSession
    ) {
        self.ru = ru
        self.books = books
        self.studyRepository = studyRepository
        self.session = session
    }

    private var shelfBooks: [WordBook] {
        session.shelfBookIDs.compactMap { id in
            books.first(where: { $0.id == id })
        }
    }

    private var activeBook: WordBook? {
        if let activeID = session.activeBookID,
           let matched = books.first(where: { $0.id == activeID && session.isInShelf(bookID: $0.id) }) {
            return matched
        }
        return shelfBooks.first
    }

    private var filteredCatalogBooks: [WordBook] {
        WordBookShelfHelper.filterBooks(books, query: searchQuery, themeID: selectedThemeID)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                featuredStudySection

                if !shelfBooks.isEmpty {
                    myShelfSection
                }

                catalogSection
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 32)
        }
        .background(pageBackground.ignoresSafeArea())
        .navigationTitle(ru ? "Мои словари" : "我的词书")
        .navigationBarTitleDisplayMode(.large)
        .accessibilityIdentifier("screen.wordbooks")
        .sheet(item: $activeWalkmanBook) { book in
            WordAudioWalkmanView(ru: ru, book: book)
        }
        .sheet(item: $activeSpellingBook) { book in
            WordSpellingPracticeView(ru: ru, book: book)
        }
        .navigationDestination(item: $activeFlashcardBook) { book in
            WordFlashcardView(
                ru: ru,
                book: book,
                studyRepository: studyRepository,
                session: session,
                speechPlayer: speechPlayer
            ) { quizWords in
                beginQuiz(book, focus: quizWords)
            }
        }
        .navigationDestination(item: $activeQuizDestination) { destination in
            WordQuizView(
                ru: ru,
                book: destination,
                studyRepository: studyRepository,
                session: session,
                speechPlayer: speechPlayer
            )
        }
        .confirmationDialog(
            ru ? "Удалить книгу с полки?" : "移出词书架？",
            isPresented: Binding(
                get: { pendingRemovalBook != nil },
                set: { if !$0 { pendingRemovalBook = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingRemovalBook
        ) { book in
            Button(ru ? "Удалить с полки" : "确认移出", role: .destructive) {
                withAnimation(.snappy(duration: 0.25)) {
                    session.removeBook(book.id)
                }
                pendingRemovalBook = nil
            }
            Button(ru ? "Отмена" : "取消", role: .cancel) {
                pendingRemovalBook = nil
            }
        } message: { book in
            Text(
                ru
                    ? "«\(book.titleRu)» будет убрана с полки. Избранные слова сохранятся."
                    : "将「\(book.titleZh)」移出书架，不会删除你已收藏的单词。"
            )
        }
        .onDisappear {
            speechPlayer.stop()
        }
    }

    private var pageBackground: some View {
        ZStack(alignment: .top) {
            Color(.systemGroupedBackground)

            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.08, green: 0.25, blue: 0.42).opacity(0.65), Color.clear]
                    : [Color(red: 0.11, green: 0.47, blue: 0.90).opacity(0.24), Color("PangyiAccent").opacity(0.14), Color.clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .frame(height: 260)
        }
    }

    @ViewBuilder
    private var featuredStudySection: some View {
        if let book = activeBook {
            let bookProgress = session.progress(for: book.id)
            let mastered = bookProgress.masteredCount(in: book)
            let total = book.wordCount
            let hasInProgressRound = (session.activeRound(for: book.id) != nil)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    WordBookCoverView(book: book, size: 64)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(ru ? "Текущая книга" : "正在学习")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(warmButtonColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(warmButtonColor.opacity(colorScheme == .dark ? 0.25 : 0.12))
                                .clipShape(Capsule())

                            Text(book.level)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                        }

                        Text(book.localizedTitle(ru: ru))
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)

                        Text(
                            ru
                                ? "Изучено \(mastered) из \(total) · \(bookProgress.completionPercentage(in: book))%"
                                : "已掌握 \(mastered) / \(total) 词 · \(bookProgress.completionPercentage(in: book))%"
                        )
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                    }

                    Spacer(minLength: 4)
                }

                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10))
                        Capsule()
                            .fill(warmButtonColor)
                            .frame(
                                width: max(
                                    proxy.size.width * bookProgress.completionFraction(in: book),
                                    mastered > 0 ? 10 : 0
                                )
                            )
                            .animation(.spring(response: 0.4, dampingFraction: 0.85), value: mastered)
                    }
                }
                .frame(height: 8)

                roundSizeSelector

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        startStudyButton(book: book, resuming: hasInProgressRound)
                        startQuizButton(book: book)
                    }
                    VStack(spacing: 10) {
                        startStudyButton(book: book, resuming: hasInProgressRound)
                        startQuizButton(book: book)
                    }
                }

                // 旗舰多模式背词：随身听磨耳朵 + 俄语拼写默写
                HStack(spacing: 10) {
                    Button {
                        session.selectActiveBook(book.id)
                        activeWalkmanBook = book
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "headphones")
                            Text(ru ? "Аудиоплеер" : "随身听磨耳朵")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.56, blue: 0.54))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.04, green: 0.56, blue: 0.54).opacity(colorScheme == .dark ? 0.22 : 0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(book.words.isEmpty)

                    Button {
                        session.selectActiveBook(book.id)
                        activeSpellingBook = book
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "keyboard")
                            Text(ru ? "Диктант" : "拼写默写")
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color(red: 0.49, green: 0.28, blue: 0.86))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color(red: 0.49, green: 0.28, blue: 0.86).opacity(colorScheme == .dark ? 0.22 : 0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(book.words.isEmpty)
                }

                if let lastID = bookProgress.lastWordID,
                   let lastWord = book.words.first(where: { $0.id == lastID }) {
                    Button {
                        session.selectActiveBook(book.id)
                        _ = session.ensureFlashcardRound(for: book, focusingWordID: lastID)
                        activeFlashcardBook = book
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "arrow.uturn.forward.circle.fill")
                            Text(ru ? "Продолжить карточку: \(lastWord.lemma)" : "继续这一张：\(lastWord.lemma)")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(lastWord.meaningZh)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(warmButtonColor.opacity(colorScheme == .dark ? 0.22 : 0.10), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("wordbooks.continueLastCard")
                }

                let wrongWords = book.words.filter { bookProgress.wrongWordIDs.contains($0.id) }
                if !wrongWords.isEmpty {
                    Button {
                        session.selectActiveBook(book.id)
                        beginQuiz(book, focus: wrongWords)
                    } label: {
                        Label(
                            ru ? "Повторить только ошибки (\(wrongWords.count))" : "词书测验 · 只练错词（\(wrongWords.count) 词）",
                            systemImage: "exclamationmark.arrow.circlepath"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(.orange)
                    .accessibilityIdentifier("wordbooks.quizWrongOnly")
                } else {
                    Text(ru ? "Ошибок пока нет — сначала пройдите один раунд теста." : "还没有错词，先做一轮测验")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Label(
                    ru ? "Прогресс сохраняется только в этой сессии" : "学习进度与错词仅在本次会话内保留",
                    systemImage: "clock.arrow.circlepath"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(18)
            .background(warmBannerBackground)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(warmButtonColor.opacity(colorScheme == .dark ? 0.30 : 0.16), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 12, y: 5)
        } else {
            emptyShelfBanner
        }
    }

    private var warmBannerBackground: some View {
        LinearGradient(
            colors: colorScheme == .dark
                ? [Color(red: 0.24, green: 0.18, blue: 0.13), Color(red: 0.18, green: 0.15, blue: 0.13)]
                : [Color(red: 1.00, green: 0.96, blue: 0.86), Color(red: 1.00, green: 0.89, blue: 0.72)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var emptyShelfBanner: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "books.vertical.fill")
                    .font(.title2)
                    .foregroundStyle(warmButtonColor)
                VStack(alignment: .leading, spacing: 3) {
                    Text(ru ? "Полка пока пуста" : "书架还是空的")
                        .font(.headline)
                    Text(
                        ru
                            ? "Выберите одну или несколько книг ниже, чтобы начать учить слова."
                            : "从下方词书库挑选 1 本或多本词书加入书架，立即开始背词。"
                    )
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let firstBook = books.first {
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        session.selectActiveBook(firstBook.id)
                    }
                    beginCards(firstBook)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "play.fill")
                        Text(ru ? "Начать с «\(firstBook.titleRu)»" : "直接开始「\(firstBook.titleZh)」")
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(warmButtonColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("wordbooks.start")
            }

            Label(
                ru ? "Прогресс сохраняется только в этой сессии" : "学习进度与错词仅在本次会话内保留",
                systemImage: "clock.arrow.circlepath"
            )
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(warmBannerBackground)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var roundSizeSelector: some View {
        HStack(spacing: 8) {
            Text(ru ? "Слов в раунде" : "每轮词数")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            Spacer()

            ForEach(WordRoundSize.allCases) { size in
                let isSelected = (session.preferredRoundSize == size)
                Button {
                    session.preferredRoundSize = size
                } label: {
                    Text(size.title(ru: ru))
                        .font(.caption.weight(.bold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            isSelected
                                ? AnyShapeStyle(Color("PangyiAccent"))
                                : AnyShapeStyle(Color(.secondarySystemGroupedBackground).opacity(0.85))
                        )
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func startStudyButton(book: WordBook, resuming: Bool) -> some View {
        Button {
            session.selectActiveBook(book.id)
            beginCards(book)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "play.fill")
                Text(
                    resuming
                        ? (ru ? "Продолжить" : "继续学习")
                        : (ru ? "Учить слова" : "继续学习")
                )
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 14)
            .background(warmButtonColor)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(book.words.isEmpty)
        .accessibilityIdentifier("wordbooks.start")
    }

    private func beginCards(_ book: WordBook) {
        _ = session.ensureFlashcardRound(for: book)
        activeFlashcardBook = book
    }

    private func beginQuiz(_ book: WordBook, focus: [WordEntry]?) {
        if session.quizzes[book.id]?.isFinished != false {
            session.quizzes[book.id] = WordQuizEngine.generateSession(
                from: book.words, focusWords: focus,
                questionCount: min(session.preferredRoundSize.rawValue, (focus ?? book.words).count),
                ru: ru
            )
        }
        activeQuizDestination = book
    }

    private func startQuizButton(book: WordBook) -> some View {
        let wrongWords = session.progress(for: book.id).wrongWords(in: book)
        let resuming = session.quizzes[book.id]?.isFinished == false
        return Button {
            beginQuiz(book, focus: wrongWords.isEmpty ? nil : wrongWords)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checklist")
                Text(
                    resuming ? (ru ? "Продолжить тест" : "继续自测") : wrongWords.isEmpty
                        ? (ru ? "Тренировка" : "单词练习")
                        : (ru ? "Тренировка · \(wrongWords.count)" : "单词练习 · \(wrongWords.count)错词")
                )
                .lineLimit(1)
                .minimumScaleFactor(0.82)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color("PangyiAccent"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(book.words.isEmpty)
    }

    private var myShelfSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ru ? "На моей полке (\(shelfBooks.count))" : "我的书架（\(shelfBooks.count)）")
                    .font(.headline)
                Spacer()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(shelfBooks) { book in
                        let isCurrent = (activeBook?.id == book.id)
                        let bookProgress = session.progress(for: book.id)
                        let mastered = bookProgress.masteredCount(in: book)

                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .top, spacing: 10) {
                                WordBookCoverView(book: book, size: 46)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(book.localizedTitle(ru: ru))
                                        .font(.subheadline.weight(.bold))
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Text("\(mastered)/\(book.wordCount)")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }

                                Spacer(minLength: 4)

                                Button {
                                    pendingRemovalBook = book
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(ru ? "Убрать «\(book.titleRu)»" : "移出 \(book.titleZh)")
                            }

                            ProgressView(value: bookProgress.completionFraction(in: book))
                                .tint(isCurrent ? warmButtonColor : Color("PangyiAccent"))

                            HStack {
                                Text(
                                    isCurrent
                                        ? (ru ? "Активна" : "当前学习")
                                        : (ru ? "Переключить" : "设为当前")
                                )
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(isCurrent ? warmButtonColor : Color("PangyiAccent"))

                                Spacer()

                                Text("\(bookProgress.completionPercentage(in: book))%")
                                    .font(.caption.weight(.bold).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(12)
                        .frame(width: 220)
                        .background(Color(.secondarySystemGroupedBackground))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(
                                    isCurrent ? warmButtonColor.opacity(0.6) : Color(.separator).opacity(0.25),
                                    lineWidth: isCurrent ? 1.5 : 1
                                )
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onTapGesture {
                            withAnimation(.snappy(duration: 0.2)) {
                                session.selectActiveBook(book.id)
                            }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var catalogSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(ru ? "Выбор словарей" : "词书库")
                .font(.headline)

            searchBar
            themeFilterBar

            if filteredCatalogBooks.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    Text(ru ? "Подходящие словари не найдены" : "未找到匹配的词书")
                        .font(.subheadline.weight(.semibold))
                    if !searchQuery.isEmpty || selectedThemeID != nil {
                        Button(ru ? "Сбросить фильтр" : "清除筛选") {
                            searchQuery = ""
                            selectedThemeID = nil
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(Color(.secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            } else {
                VStack(spacing: 12) {
                    ForEach(filteredCatalogBooks) { book in
                        catalogBookCard(book: book)
                    }
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                ru ? "Поиск темы или слова..." : "搜索词书主题或单词…",
                text: $searchQuery
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ru ? "Очистить поиск" : "清空搜索")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(Capsule())
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.16 : 0.04), radius: 6, y: 2)
    }

    private var themeFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                themePill(id: nil, title: ru ? "Все темы" : "全部主题")
                ForEach(books) { book in
                    themePill(id: book.id, title: book.localizedTitle(ru: ru))
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func themePill(id: String?, title: String) -> some View {
        let isSelected = (selectedThemeID == id)
        return Button {
            withAnimation(.snappy(duration: 0.2)) {
                selectedThemeID = id
            }
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(isSelected ? .white : .primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    isSelected
                        ? AnyShapeStyle(Color("PangyiAccent"))
                        : AnyShapeStyle(Color(.secondarySystemGroupedBackground))
                )
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func catalogBookCard(book: WordBook) -> some View {
        let inShelf = session.isInShelf(bookID: book.id)
        let bookProgress = session.progress(for: book.id)
        let mastered = bookProgress.masteredCount(in: book)

        return HStack(spacing: 14) {
            WordBookCoverView(book: book, size: 54)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(book.localizedTitle(ru: ru))
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(book.level)
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color("PangyiAccent").opacity(0.14))
                        .clipShape(Capsule())
                }

                Text(
                    ru
                        ? "\(book.titleZh) · \(mastered)/\(book.wordCount) изучено"
                        : "\(book.titleRu) · 已学 \(mastered)/\(book.wordCount) 词"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)

                ProgressView(value: bookProgress.completionFraction(in: book))
                    .tint(Color("PangyiAccent"))
            }

            Spacer(minLength: 6)

            if inShelf {
                VStack(spacing: 6) {
                    Button {
                        session.selectActiveBook(book.id)
                        beginCards(book)
                    } label: {
                        Text(ru ? "Учить" : "去学习")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(Color("PangyiAccent"))
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)

                    Button {
                        pendingRemovalBook = book
                    } label: {
                        Text(ru ? "Убрать" : "移出")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                Button {
                    withAnimation(.snappy(duration: 0.25)) {
                        session.addBook(book.id)
                    }
                } label: {
                    Label(ru ? "Добавить" : "加入书架", systemImage: "plus")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color("PangyiAccent"))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.22 : 0.12))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.18 : 0.04), radius: 8, y: 3)
        .contentShape(Rectangle())
        .onTapGesture {
            session.selectActiveBook(book.id)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("wordbooks.book.\(book.id)")
    }
}


// MARK: - 🎧 随身听磨耳朵模式（循环听词 + 重音高光 + 例句跟读）

struct WordAudioWalkmanView: View {
    let ru: Bool
    let book: WordBook

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var currentIndex = 0
    @State private var isPlaying = false
    @State private var repeatCount = 2
    @State private var playExample = true
    @State private var loopTask: Task<Void, Never>?

    private var words: [WordEntry] { book.words }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if words.isEmpty {
                    ContentUnavailableView(
                        ru ? "Нет слов" : "当前词书为空",
                        systemImage: "headphones"
                    )
                } else {
                    let word = words[min(currentIndex, words.count - 1)]

                    // 顶部进度与计数
                    VStack(spacing: 6) {
                        HStack {
                            Text(book.localizedTitle(ru: ru))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(currentIndex + 1) / \(words.count)")
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(Color("PangyiAccent"))
                        }
                        ProgressView(value: Double(currentIndex + 1), total: Double(max(1, words.count)))
                            .tint(Color("PangyiAccent"))
                    }

                    // 极光大歌词词卡
                    VStack(spacing: 14) {
                        Text(ru ? word.posRu : word.posZh)
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4)
                            .background(Color.white.opacity(0.18), in: Capsule())
                            .foregroundStyle(.white)

                        StressedRussianText(word.stressed, accentColor: Color(red: 1.0, green: 0.84, blue: 0.36))
                            .font(.system(size: 36, weight: .heavy, design: .rounded))
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text(word.meaningZh)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center)

                        if !word.exampleRu.isEmpty {
                            VStack(spacing: 4) {
                                StressedRussianText(word.exampleRu, accentColor: Color(red: 1.0, green: 0.84, blue: 0.36))
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .multilineTextAlignment(.center)
                                Text(word.exampleZh)
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.78))
                                    .multilineTextAlignment(.center)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity)
                            .background(Color.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity)
                    .background(
                        LinearGradient(
                            colors: [Color(red: 0.10, green: 0.30, blue: 0.68), Color(red: 0.04, green: 0.54, blue: 0.56)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 26, style: .continuous)
                    )
                    .shadow(color: Color("PangyiAccent").opacity(0.24), radius: 16, y: 8)

                    // 播控参数
                    HStack(spacing: 12) {
                        HStack(spacing: 6) {
                            Text(ru ? "Повтор:" : "每词读")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            ForEach([1, 2, 3], id: \.self) { count in
                                Button {
                                    repeatCount = count
                                } label: {
                                    Text("\(count)×")
                                        .font(.caption.weight(.bold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(repeatCount == count ? Color("PangyiAccent") : Color(.tertiarySystemGroupedBackground)))
                                        .foregroundStyle(repeatCount == count ? .white : .primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        Spacer()
                        Toggle(ru ? "Пример" : "朗读例句", isOn: $playExample)
                            .labelsHidden()
                        Text(ru ? "Пример" : "读例句")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    // 主播放控制栏
                    HStack(spacing: 32) {
                        Button {
                            stepWord(delta: -1)
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.title2)
                                .foregroundStyle(.primary)
                                .frame(width: 52, height: 52)
                                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        }
                        .buttonStyle(.plain)

                        Button {
                            if isPlaying {
                                stopLoop()
                            } else {
                                startLoop()
                            }
                        } label: {
                            Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                                .font(.title)
                                .foregroundStyle(.white)
                                .frame(width: 72, height: 72)
                                .background(Color("PangyiAccent"), in: Circle())
                                .shadow(color: Color("PangyiAccent").opacity(0.32), radius: 10, y: 4)
                        }
                        .buttonStyle(.plain)

                        Button {
                            stepWord(delta: 1)
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.title2)
                                .foregroundStyle(.primary)
                                .frame(width: 52, height: 52)
                                .background(Color(.secondarySystemGroupedBackground), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
            }
            .padding(20)
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Аудиоплеер слов" : "随身听磨耳朵")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Готово" : "完成") {
                        stopLoop()
                        dismiss()
                    }
                }
            }
            .onDisappear { stopLoop() }
        }
    }

    private func stepWord(delta: Int) {
        guard !words.isEmpty else { return }
        let wasPlaying = isPlaying
        stopLoop()
        currentIndex = (currentIndex + delta + words.count) % words.count
        if wasPlaying {
            startLoop()
        } else {
            let w = words[currentIndex]
            _ = speech.speakRussian(w.lemma, lineID: w.id, ru: ru)
        }
    }

    private func startLoop() {
        guard !words.isEmpty else { return }
        isPlaying = true
        loopTask?.cancel()
        loopTask = Task { @MainActor in
            while !Task.isCancelled && isPlaying {
                let w = words[min(currentIndex, words.count - 1)]
                for _ in 0..<repeatCount {
                    if Task.isCancelled || !isPlaying { break }
                    _ = speech.speakRussian(w.lemma, lineID: w.id, ru: ru)
                    try? await Task.sleep(nanoseconds: 1_900_000_000)
                }
                if playExample && !w.exampleRu.isEmpty && !Task.isCancelled && isPlaying {
                    _ = speech.speakRussian(w.exampleRu, lineID: "\(w.id)-ex", ru: ru)
                    try? await Task.sleep(nanoseconds: 3_400_000_000)
                }
                if Task.isCancelled || !isPlaying { break }
                withAnimation(.snappy) {
                    currentIndex = (currentIndex + 1) % words.count
                }
            }
        }
    }

    private func stopLoop() {
        isPlaying = false
        loopTask?.cancel()
        loopTask = nil
        speech.stop()
    }
}

// MARK: - ⌨️ 俄语拼写默写模式（零门槛西里尔字母块 + 键盘双输入）

struct WordSpellingPracticeView: View {
    let ru: Bool
    let book: WordBook

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var index = 0
    @State private var typedInput = ""
    @State private var letterTiles: [(id: Int, char: String, used: Bool)] = []
    @State private var feedback: Bool? = nil
    @State private var correctCount = 0
    @State private var completedCount = 0

    private var words: [WordEntry] { book.words }

    private var currentWord: WordEntry? {
        guard !words.isEmpty else { return nil }
        return words[min(index, words.count - 1)]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let word = currentWord {
                    VStack(spacing: 18) {
                        HStack {
                            Text(ru ? "Слово \(index + 1) из \(words.count)" : "第 \(index + 1) / \(words.count) 词")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(ru ? "Верно: \(correctCount)/\(completedCount)" : "拼对 \(correctCount)/\(completedCount)")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.green)
                        }

                        // 提示卡片（中文释义 + 发音）
                        VStack(spacing: 10) {
                            Text(ru ? word.posRu : word.posZh)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                .foregroundStyle(Color("PangyiAccent"))

                            Text(word.meaningZh)
                                .font(.title2.weight(.bold))
                                .multilineTextAlignment(.center)

                            Button {
                                _ = speech.speakRussian(word.lemma, lineID: word.id, ru: ru)
                            } label: {
                                Label(ru ? "Прослушать слово" : "听俄语发音", systemImage: "speaker.wave.2.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity)
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))

                        // 拼写输入栏（支持俄语键盘或点击下方西里尔字母块）
                        HStack(spacing: 8) {
                            TextField(
                                ru ? "Введите или выберите буквы…" : "直接输入俄语或点击下方字母块拼词…",
                                text: $typedInput
                            )
                            .font(.title3.weight(.bold))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.center)

                            if !typedInput.isEmpty {
                                Button {
                                    typedInput = ""
                                    for i in letterTiles.indices { letterTiles[i].used = false }
                                } label: {
                                    Image(systemName: "delete.left.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(Color(.secondarySystemGroupedBackground))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(
                                    feedback == true ? Color.green : (feedback == false ? Color.red : Color("PangyiAccent").opacity(0.35)),
                                    lineWidth: 1.8
                                )
                        )

                        // 零门槛西里尔字母拼图区（没装俄语键盘也能顺畅默写！）
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                            ForEach(letterTiles.indices, id: \.self) { i in
                                let tile = letterTiles[i]
                                Button {
                                    guard !tile.used, feedback == nil else { return }
                                    letterTiles[i].used = true
                                    typedInput += tile.char
                                } label: {
                                    Text(tile.char)
                                        .font(.title3.weight(.bold))
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(tile.used ? Color(.tertiarySystemGroupedBackground) : Color(.secondarySystemGroupedBackground))
                                        )
                                        .foregroundStyle(tile.used ? .secondary.opacity(0.35) : .primary)
                                }
                                .buttonStyle(.plain)
                                .disabled(tile.used || feedback != nil)
                            }
                        }

                        if let isRight = feedback {
                            VStack(spacing: 6) {
                                Label(
                                    isRight ? (ru ? "Отлично! Верно" : "拼写完全正确！") : (ru ? "Правильное написание:" : "正确拼写："),
                                    systemImage: isRight ? "checkmark.circle.fill" : "xmark.circle.fill"
                                )
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(isRight ? .green : .red)

                                StressedRussianText(word.stressed)
                                    .font(.title2.weight(.bold))
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity)
                            .background((isRight ? Color.green : Color.red).opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }

                        // 操作按钮
                        if feedback == nil {
                            Button {
                                checkAnswer(for: word)
                            } label: {
                                Text(ru ? "Проверить" : "提交检查")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(Color("PangyiAccent"), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                            .disabled(typedInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        } else {
                            Button {
                                nextWord()
                            } label: {
                                Text(ru ? "Следующее слово" : "下一词")
                                    .font(.headline.weight(.bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 13)
                                    .background(Color.green, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                    .foregroundStyle(.white)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(18)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(ru ? "Диктант слов" : "俄语拼写默写")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Готово" : "完成") {
                        speech.stop()
                        dismiss()
                    }
                }
            }
            .onAppear { prepareCurrentWord() }
            .onDisappear { speech.stop() }
        }
    }

    private func prepareCurrentWord() {
        typedInput = ""
        feedback = nil
        guard let word = currentWord else { return }
        let clean = RussianTextProcessor.normalizeRussianWord(word.lemma)
        var chars = clean.map { String($0) }
        let distractors = ["а", "о", "е", "и", "т", "н", "р", "с", "к", "м"]
        for d in distractors where chars.count < min(12, clean.count + 3) {
            if !chars.contains(d) { chars.append(d) }
        }
        chars.shuffle()
        letterTiles = chars.enumerated().map { (id: $0.offset, char: $0.element, used: false) }
        _ = speech.speakRussian(word.lemma, lineID: word.id, ru: ru)
    }

    private func checkAnswer(for word: WordEntry) {
        let userNorm = RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(typedInput))
        let targetNorm = RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(word.lemma))
        let ok = userNorm == targetNorm
        completedCount += 1
        if ok { correctCount += 1 }
        withAnimation(.snappy) { feedback = ok }
    }

    private func nextWord() {
        guard !words.isEmpty else { return }
        index = (index + 1) % words.count
        prepareCurrentWord()
    }
}
