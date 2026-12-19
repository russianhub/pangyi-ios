import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import AVFoundation
import PangyiCore

@MainActor
final class ReadingSession: ObservableObject {
    @Published var sampleSummary: ReadingArticleSummary?
    @Published var summaries: [ReadingArticleSummary] = []
    @Published var loadedArticles: [String: ReadingArticle] = [:]
    @Published var newsItems: [ReadingNewsItem] = []

    @Published var isLoadingList = false
    @Published var listError: ServiceError?

    @Published var loadingArticleIDs: Set<String> = []
    @Published var articleErrors: [String: ServiceError] = [:]

    @Published var isLoadingNews = false
    @Published var newsError: ServiceError?

    @Published var lastReadArticleID: String?
    @Published var completedQuestionIDs: [String: Set<String>] = [:]
    @Published var sessionNotes: [ReadingNote] = ReadingNotesStore.loadReadingNotes()

    private var listTask: Task<Void, Never>?
    private var articleTasks: [String: Task<Void, Never>] = [:]
    private var newsTask: Task<Void, Never>?

    func loadListIfNeeded(using api: APIClient) {
        guard summaries.isEmpty, !isLoadingList else { return }
        reloadList(using: api)
    }

    func reloadList(using api: APIClient) {
        listTask?.cancel()
        isLoadingList = true
        listError = nil
        listTask = Task { [weak self] in
            defer { self?.isLoadingList = false }
            do {
                let payload = try await api.readingList()
                guard !Task.isCancelled else { return }
                self?.sampleSummary = payload.sampleSummary
                self?.summaries = payload.articles
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.listError = err
            } catch {
                self?.listError = .unavailable
            }
        }
    }

    func cancelListLoad() {
        listTask?.cancel()
        listTask = nil
        isLoadingList = false
    }

    func loadArticleIfNeeded(id: String, using api: APIClient) {
        if loadedArticles[id] != nil || loadingArticleIDs.contains(id) { return }
        reloadArticle(id: id, using: api)
    }

    func reloadArticle(id: String, using api: APIClient) {
        articleTasks[id]?.cancel()
        loadingArticleIDs.insert(id)
        articleErrors[id] = nil
        articleTasks[id] = Task { [weak self] in
            defer { self?.loadingArticleIDs.remove(id) }
            do {
                let article = try await api.readingArticle(id: id)
                guard !Task.isCancelled else { return }
                self?.loadedArticles[id] = article
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.articleErrors[id] = err
            } catch {
                self?.articleErrors[id] = .unavailable
            }
        }
    }

    func cancelArticleLoad(id: String) {
        articleTasks[id]?.cancel()
        articleTasks[id] = nil
        loadingArticleIDs.remove(id)
    }

    func loadNewsIfNeeded(using api: APIClient) {
        guard newsItems.isEmpty, !isLoadingNews else { return }
        reloadNews(using: api)
    }

    func reloadNews(using api: APIClient) {
        newsTask?.cancel()
        isLoadingNews = true
        newsError = nil
        newsTask = Task { [weak self] in
            defer { self?.isLoadingNews = false }
            do {
                let items = try await api.readingNews()
                guard !Task.isCancelled else { return }
                self?.newsItems = items
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.newsError = err
            } catch {
                self?.newsError = .unavailable
            }
        }
    }

    func cancelNewsLoad() {
        newsTask?.cancel()
        newsTask = nil
        isLoadingNews = false
    }

    func markRead(articleID: String) {
        lastReadArticleID = articleID
    }

    func recordCorrectQuestion(articleID: String, questionID: String) {
        completedQuestionIDs[articleID, default: []].insert(questionID)
    }

    // MARK: - Reading Notes CRUD (session-only unless explicitly favorited)

    @discardableResult
    func addNote(
        article: ReadingArticle,
        paragraphIndex: Int,
        sentenceRange: ReadingSentenceRange,
        excerptRu: String,
        excerptZh: String,
        noteText: String,
        isFavoriteExcerpt: Bool,
        store: StudyRepository
    ) -> ReadingNote {
        let note = ReadingNote(
            articleID: article.id,
            articleTitleZh: article.titleZh,
            articleTitleRu: article.titleRu,
            articleVersion: article.version,
            paragraphIndex: paragraphIndex,
            sentenceRange: sentenceRange,
            excerptRu: excerptRu,
            excerptZh: excerptZh,
            noteText: noteText.trimmingCharacters(in: .whitespacesAndNewlines),
            isFavoriteExcerpt: isFavoriteExcerpt
        )
        sessionNotes.insert(note, at: 0)
        ReadingNotesStore.saveReadingNotes(sessionNotes)
        if isFavoriteExcerpt {
            store.upsertFavorite(note.makeFavoriteStudyItem())
        }
        return note
    }

    func updateNote(id: String, noteText: String, isFavoriteExcerpt: Bool, store: StudyRepository) {
        guard let idx = sessionNotes.firstIndex(where: { $0.id == id }) else { return }
        sessionNotes[idx].noteText = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
        sessionNotes[idx].isFavoriteExcerpt = isFavoriteExcerpt
        sessionNotes[idx].updatedAt = Date()
        let updated = sessionNotes[idx]
        if isFavoriteExcerpt {
            store.upsertFavorite(updated.makeFavoriteStudyItem())
        } else {
            store.removeItems(ids: ["reading:excerpt:\(updated.id)"])
        }
        ReadingNotesStore.saveReadingNotes(sessionNotes)
    }

    func deleteNote(id: String, store: StudyRepository) {
        if let existing = sessionNotes.first(where: { $0.id == id }), existing.isFavoriteExcerpt {
            store.removeItems(ids: ["reading:excerpt:\(existing.id)"])
        }
        sessionNotes.removeAll { $0.id == id }
        ReadingNotesStore.saveReadingNotes(sessionNotes)
    }

    func clearAllNotes(store: StudyRepository) {
        let favIDs = sessionNotes.filter(\.isFavoriteExcerpt).map { "reading:excerpt:\($0.id)" }
        if !favIDs.isEmpty {
            store.removeItems(ids: Set(favIDs))
        }
        sessionNotes.removeAll()
        ReadingNotesStore.clearReadingNotes()
    }
}

// MARK: - Shared Reusable Article Reader

private enum ReaderDisplayMode: String, CaseIterable, Identifiable {
    case paragraph
    case fullText

    var id: String { rawValue }
    func label(ru: Bool) -> String {
        switch self {
        case .paragraph: return ru ? "По абзацам" : "分段精读"
        case .fullText: return ru ? "Весь текст" : "整篇阅读"
        }
    }
}

private struct TappedWordContext: Identifiable {
    let id = UUID()
    let token: RussianTextToken
    let sentence: String
}

private struct NoteDraftAnchor: Identifiable {
    let id = UUID()
    let paragraphIndex: Int
    let sentenceIndex: Int
    let sentence: ReadingSentence
}

struct ReusableArticleReaderView: View {
    let articleID: String
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ReadingSession
    var jumpTarget: ReadingJumpTarget? = nil

    @StateObject private var speech = SpeechPlayer()
    @State private var displayMode: ReaderDisplayMode = .paragraph
    @State private var fontSize: Double = 18
    @State private var showStressed = true
    @State private var revealedSentenceIDs: Set<String> = []
    @State private var selectedWord: TappedWordContext?
    @State private var noteAnchor: NoteDraftAnchor?
    @State private var noteInput = ""
    @State private var noteSaveAsFavorite = false
    @State private var selectedAnswers: [String: Int] = [:]
    @State private var clozeAnswers: [String: Int] = [:]
    @State private var fontSizeOption: ReadingFontSizeOption = ReadingFontSizeStore.load()
    @State private var speechFailed = false
    @State private var favoritedSentenceIDs: Set<String> = []

    private var article: ReadingArticle? { session.loadedArticles[articleID] }
    private var isLoading: Bool { session.loadingArticleIDs.contains(articleID) }
    private var loadError: ServiceError? { session.articleErrors[articleID] }

    private var readerFont: Font {
        .system(size: fontSize, weight: .regular, design: .default)
    }

    var body: some View {
        Group {
            if let article {
                readerContent(article)
            } else if isLoading {
                VStack(spacing: 16) {
                    ProgressView()
                    Text(ru ? "Загружаем текст статьи…" : "正在加载文章正文…")
                        .foregroundStyle(.secondary)
                    Button(ru ? "Отменить" : "取消加载", role: .cancel) {
                        session.cancelArticleLoad(id: articleID)
                    }
                    .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ContentUnavailableView {
                    Label(ru ? "Не удалось загрузить статью" : "暂未加载文章正文", systemImage: "doc.text.magnifyingglass")
                } description: {
                    Text(errorMessage(loadError))
                } actions: {
                    Button(ru ? "Повторить" : "重新加载") {
                        session.reloadArticle(id: articleID, using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
        }
        .navigationTitle(article?.title(ru: ru) ?? (ru ? "Чтение" : "阅读正文"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            session.markRead(articleID: articleID)
            GradedReadingLastArticleStore.save(articleID)
            fontSizeOption = ReadingFontSizeStore.load()
            clozeAnswers = ReadingClozeProgressStore.load(articleID: articleID).mapValues(\.selectedIndex)
            session.loadArticleIfNeeded(id: articleID, using: api)
        }
        .onChange(of: articleID) { _, newID in
            clozeAnswers = ReadingClozeProgressStore.load(articleID: newID).mapValues(\.selectedIndex)
        }
        .onDisappear {
            speech.stop()
        }
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { ctx in
            WordLookupSheet(
                token: ctx.token,
                contextSentence: ctx.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.play($0) },
                sourceArticleID: articleID,
                sourceArticleTitle: article.map { ru ? $0.titleRu : $0.titleZh }
            )
        }
        .sheet(item: $noteAnchor) { anchor in
            if let article {
                noteEditorSheet(article: article, anchor: anchor)
            }
        }
    }

    private func readerContent(_ article: ReadingArticle) -> some View {
        ScrollViewReader { proxy in
            List {
                if let target = jumpTarget, target.articleID == article.id {
                    let outdated = target.expectedVersion != article.version ||
                        !(article.paragraphs.first(where: { $0.index == target.paragraphIndex })
                            .map { target.sentenceRange.endSentenceIndex < $0.sentences.count } ?? false)
                    if outdated {
                        Section {
                            Label {
                                Text(ru ? "Текст статьи был обновлён (версия \(article.version)); исходная позиция заметки устарела." : "原文已更新（当前版本 v\(article.version)），笔记绑定定位已失效，请核对原文。")
                                    .font(.footnote)
                            } icon: {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundStyle(.orange)
                            }
                        }
                    }
                }

                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(article.level.rawValue)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color("PangyiAccent").opacity(0.15), in: Capsule())
                                .foregroundStyle(Color("PangyiAccent"))
                            Text(article.topic(ru: ru))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("v\(article.version) · \(article.estimatedMinutes) \(ru ? "мин" : "分钟")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text(article.titleRu)
                            .font(.title3.bold())
                        Text(article.titleZh)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Text(article.summary(ru: ru))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    Picker(ru ? "Режим" : "阅读模式", selection: $displayMode) {
                        ForEach(ReaderDisplayMode.allCases) { mode in
                            Text(mode.label(ru: ru)).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("reading.displayMode")

                    HStack(spacing: 12) {
                        Image(systemName: "textformat.size.smaller")
                            .foregroundStyle(.secondary)
                        Slider(value: $fontSize, in: 15...26, step: 1)
                            .accessibilityLabel(ru ? "Размер шрифта" : "字号大小")
                        Image(systemName: "textformat.size.larger")
                            .foregroundStyle(.secondary)
                        Text("\(Int(fontSize))pt")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    HStack {
                        Toggle(ru ? "Ударения" : "显示重音", isOn: $showStressed)
                            .toggleStyle(.button)
                            .buttonStyle(.bordered)
                            .font(.caption)

                        Button {
                            let allIDs = Set(article.allSentences.map(\.id))
                            if revealedSentenceIDs.count == allIDs.count {
                                revealedSentenceIDs.removeAll()
                            } else {
                                revealedSentenceIDs = allIDs
                            }
                        } label: {
                            let allOpen = revealedSentenceIDs.count == article.allSentences.count
                            Label(
                                allOpen ? (ru ? "Скрыть переводы" : "收起全部译文") : (ru ? "Все переводы" : "展开全部译文"),
                                systemImage: allOpen ? "eye.slash" : "eye"
                            )
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            let full = article.allSentences.map(\.ruText).joined(separator: " ")
                            speechFailed = !speech.play(full)
                        } label: {
                            Label(ru ? "Читать всё" : "朗读全文", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.borderedProminent)
                    }

                    if speechFailed {
                        Text("speech.unavailable")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }

                if displayMode == .paragraph {
                    ForEach(article.paragraphs) { paragraph in
                        Section(ru ? "Абзац \(paragraph.index + 1)" : "第 \(paragraph.index + 1) 段") {
                            ForEach(Array(paragraph.sentences.enumerated()), id: \.element.id) { sIdx, sentence in
                                sentenceRow(article: article, paragraphIndex: paragraph.index, sentenceIndex: sIdx, sentence: sentence)
                                    .id(sentenceAnchorID(paragraph.index, sIdx))
                            }
                        }
                    }
                } else {
                    Section(ru ? "Полный текст (нажмите на любое слово)" : "整篇正文（点击任意俄语词查义）") {
                        ForEach(article.paragraphs) { paragraph in
                            let joinedRu = paragraph.sentences.map { showStressed ? $0.stressedRu : $0.ruText }.joined(separator: " ")
                            let joinedZh = paragraph.sentences.map(\.zhText).joined(separator: " ")
                            VStack(alignment: .leading, spacing: 10) {
                                RussianInteractiveText(text: joinedRu, font: readerFont) { token in
                                    speech.stop()
                                    selectedWord = TappedWordContext(token: token, sentence: joinedRu)
                                }
                                if !revealedSentenceIDs.isEmpty {
                                    Text(joinedZh)
                                        .font(.system(size: max(14, fontSize - 2)))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 6)
                            .id("para-\(paragraph.index)")
                        }
                    }
                }

                if !article.keywords.isEmpty {
                    Section(ru ? "Ключевые слова" : "核心关键词") {
                        ForEach(article.keywords) { kw in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(kw.stressed).font(.headline)
                                    Text("\(kw.pos) · \(kw.zh)").font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button {
                                    speechFailed = !speech.play(kw.word)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(ru ? "Озвучить \(kw.word)" : "朗读 \(kw.word)")
                            }
                        }
                    }
                }

                let clozeQuestions = ReadingClozeBuilder.buildQuestions(for: article, count: 3)
                if !clozeQuestions.isEmpty {
                    Section(ru ? "Заполните пропуски (\(clozeQuestions.count))" : "文章选词填空（\(clozeQuestions.count) 题）") {
                        ForEach(Array(clozeQuestions.enumerated()), id: \.element.id) { cIdx, cq in
                            VStack(alignment: .leading, spacing: 8) {
                                Text("\(cIdx + 1). \(cq.sentenceMaskedRu)")
                                    .font(.subheadline.weight(.semibold))
                                Text(cq.sentenceZh)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                HStack(spacing: 8) {
                                    ForEach(Array(cq.options.enumerated()), id: \.offset) { optIdx, opt in
                                        let picked = clozeAnswers[cq.id]
                                        let isCorrect = optIdx == cq.correctIndex
                                        let isPicked = picked == optIdx
                                        Button(opt) {
                                            clozeAnswers[cq.id] = optIdx
                                            _ = ReadingClozeProgressStore.record(
                                                articleID: article.id,
                                                clozeID: cq.id,
                                                selectedIndex: optIdx,
                                                isCorrect: optIdx == cq.correctIndex
                                            )
                                        }
                                        .font(.caption.weight(.medium))
                                        .buttonStyle(.bordered)
                                        .tint(picked == nil ? .secondary : (isCorrect ? .green : (isPicked ? .red : .secondary)))
                                    }
                                }
                                if let picked = clozeAnswers[cq.id] {
                                    Text(picked == cq.correctIndex
                                         ? (ru ? "Верно: \(cq.answer)" : "填空正确：\(cq.answer)")
                                         : (ru ? "Правильный ответ: \(cq.answer)" : "参考答案：\(cq.answer)"))
                                        .font(.caption)
                                        .foregroundStyle(picked == cq.correctIndex ? .green : .orange)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                        if clozeQuestions.allSatisfy({ clozeAnswers[$0.id] != nil }) {
                            Label(
                                ru ? "Все пропуски заполнены! Перейдите к вопросам на понимание ниже или откройте следующую статью." : "本篇填空已全部完成！可以继续做下方阅读理解题，或切换下一篇分级短文。",
                                systemImage: "checkmark.seal.fill"
                            )
                            .font(.caption)
                            .foregroundStyle(.green)
                        }
                    }
                }

                if !article.questions.isEmpty {
                    Section(ru ? "Вопросы на понимание (\(article.questions.count))" : "阅读理解测验（\(article.questions.count) 题）") {
                        ForEach(Array(article.questions.enumerated()), id: \.element.id) { qIndex, question in
                            questionCard(article: article, index: qIndex, question: question)
                        }
                    }
                }
            }
            .onAppear {
                if let target = jumpTarget, target.articleID == article.id {
                    displayMode = .paragraph
                    let anchorID = sentenceAnchorID(target.paragraphIndex, target.sentenceRange.startSentenceIndex)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        withAnimation {
                            proxy.scrollTo(anchorID, anchor: .center)
                        }
                    }
                }
            }
        }
    }

    private func sentenceAnchorID(_ paragraphIndex: Int, _ sentenceIndex: Int) -> String {
        "p\(paragraphIndex)-s\(sentenceIndex)"
    }

    private func isHighlighted(paragraphIndex: Int, sentenceIndex: Int) -> Bool {
        guard let target = jumpTarget, target.articleID == articleID else { return false }
        return target.paragraphIndex == paragraphIndex && target.sentenceRange.contains(sentenceIndex)
    }

    private func sentenceRow(
        article: ReadingArticle,
        paragraphIndex: Int,
        sentenceIndex: Int,
        sentence: ReadingSentence
    ) -> some View {
        let displayRu = showStressed ? sentence.stressedRu : sentence.ruText
        let isRevealed = revealedSentenceIDs.contains(sentence.id)
        let isFav = favoritedSentenceIDs.contains(sentence.id) || store.contains(id: "reading:sentence:\(sentence.id)")
        let highlighted = isHighlighted(paragraphIndex: paragraphIndex, sentenceIndex: sentenceIndex)

        return VStack(alignment: .leading, spacing: 8) {
            RussianInteractiveText(text: displayRu, font: readerFont) { token in
                speech.stop()
                selectedWord = TappedWordContext(token: token, sentence: sentence.ruText)
            }

            if isRevealed {
                Text(sentence.zhText)
                    .font(.system(size: max(14, fontSize - 2)))
                    .foregroundStyle(.secondary)
            }

            HStack(spacing: 14) {
                Button {
                    speechFailed = !speech.play(sentence.ruText)
                } label: {
                    Label(ru ? "Слушать" : "朗读", systemImage: "speaker.wave.2")
                        .font(.caption)
                }

                Button {
                    if isRevealed {
                        revealedSentenceIDs.remove(sentence.id)
                    } else {
                        revealedSentenceIDs.insert(sentence.id)
                    }
                } label: {
                    Label(
                        isRevealed ? (ru ? "Скрыть" : "收起译文") : (ru ? "Перевод" : "显译"),
                        systemImage: isRevealed ? "eye.slash" : "text.bubble"
                    )
                    .font(.caption)
                }

                Button {
                    let favID = "reading:sentence:\(sentence.id)"
                    if isFav {
                        store.removeItems(ids: [favID])
                        favoritedSentenceIDs.remove(sentence.id)
                    } else {
                        store.upsertFavorite(
                            StudyItem(
                                id: favID,
                                kind: .sentence,
                                russianText: sentence.ruText,
                                stressedText: sentence.stressedRu,
                                chineseMeaning: sentence.zhText,
                                contextSentence: article.titleZh
                            )
                        )
                        favoritedSentenceIDs.insert(sentence.id)
                    }
                } label: {
                    Label(
                        isFav ? (ru ? "В избранном" : "已收藏") : (ru ? "Сохранить" : "收藏原句"),
                        systemImage: isFav ? "bookmark.fill" : "bookmark"
                    )
                    .font(.caption)
                }

                Spacer()

                Button {
                    noteInput = ""
                    noteSaveAsFavorite = false
                    noteAnchor = NoteDraftAnchor(paragraphIndex: paragraphIndex, sentenceIndex: sentenceIndex, sentence: sentence)
                } label: {
                    Label(ru ? "Заметка" : "记笔记", systemImage: "square.and.pencil")
                        .font(.caption)
                }
            }
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
        .listRowBackground(highlighted ? Color("PangyiAccent").opacity(0.12) : nil)
    }

    private func questionCard(article: ReadingArticle, index: Int, question: ReadingQuestion) -> some View {
        let picked = selectedAnswers[question.id]
        let options = question.options(ru: ru)
        return VStack(alignment: .leading, spacing: 10) {
            Text("\(index + 1). \(question.prompt(ru: ru))")
                .font(.headline)

            ForEach(Array(options.enumerated()), id: \.offset) { optIdx, option in
                let isSelected = picked == optIdx
                let isCorrect = optIdx == question.correctIndex
                Button {
                    selectedAnswers[question.id] = optIdx
                    if isCorrect {
                        session.recordCorrectQuestion(articleID: article.id, questionID: question.id)
                    }
                } label: {
                    HStack {
                        Image(systemName: optionSymbol(picked: picked, optIdx: optIdx, correctIdx: question.correctIndex))
                            .foregroundStyle(optionColor(picked: picked, optIdx: optIdx, correctIdx: question.correctIndex))
                        Text(option)
                            .foregroundStyle(.primary)
                            .multilineTextAlignment(.leading)
                        Spacer()
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(isSelected ? Color("PangyiAccent").opacity(0.12) : Color.secondary.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
            }

            if let picked {
                let right = picked == question.correctIndex
                Text((right ? (ru ? "Верно! " : "回答正确！") : (ru ? "Неверно. " : "再核对一下：")) + question.explanation(ru: ru))
                    .font(.footnote)
                    .foregroundStyle(right ? .green : .orange)
            }
        }
        .padding(.vertical, 6)
    }

    private func optionSymbol(picked: Int?, optIdx: Int, correctIdx: Int) -> String {
        guard let picked else { return "circle" }
        if optIdx == correctIdx { return "checkmark.circle.fill" }
        if optIdx == picked { return "xmark.circle.fill" }
        return "circle"
    }

    private func optionColor(picked: Int?, optIdx: Int, correctIdx: Int) -> Color {
        guard let picked else { return .secondary }
        if optIdx == correctIdx { return .green }
        if optIdx == picked { return .red }
        return .secondary
    }

    private func noteEditorSheet(article: ReadingArticle, anchor: NoteDraftAnchor) -> some View {
        NavigationStack {
            Form {
                Section(ru ? "Привязка к тексту" : "原文绑定位置") {
                    Text(article.title(ru: ru)).font(.headline)
                    Text("\(ru ? "Версия" : "版本") v\(article.version) · \(ru ? "Абзац" : "第") \(anchor.paragraphIndex + 1) · \(ru ? "Фраза" : "第") \(anchor.sentenceIndex + 1)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(anchor.sentence.stressedRu).font(.subheadline)
                    Text(anchor.sentence.zhText).font(.footnote).foregroundStyle(.secondary)
                }

                Section(ru ? "Ваша заметка" : "笔记内容") {
                    TextField(ru ? "Запишите мысль или грамматический нюанс" : "记录句型要点、生词体会或翻译思路", text: $noteInput, axis: .vertical)
                        .lineLimit(3...6)
                }

                Section {
                    Toggle(ru ? "Сохранить как избранную выдержку (постоянно)" : "收藏为持久摘录（写入本地收藏）", isOn: $noteSaveAsFavorite)
                    Text(ru ? "Обычные заметки хранятся только в текущей сессии. Постоянно сохраняются только отмеченные избранные выдержки." : "说明：普通阅读笔记仅在当前会话内保存；仅当开启「收藏为持久摘录」时才会持久化保存。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle(ru ? "Новая заметка" : "添加阅读笔记")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Отмена" : "取消") { noteAnchor = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Сохранить" : "保存") {
                        session.addNote(
                            article: article,
                            paragraphIndex: anchor.paragraphIndex,
                            sentenceRange: ReadingSentenceRange(startSentenceIndex: anchor.sentenceIndex, endSentenceIndex: anchor.sentenceIndex),
                            excerptRu: anchor.sentence.stressedRu,
                            excerptZh: anchor.sentence.zhText,
                            noteText: noteInput,
                            isFavoriteExcerpt: noteSaveAsFavorite,
                            store: store
                        )
                        noteAnchor = nil
                    }
                    .disabled(noteInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !noteSaveAsFavorite)
                }
            }
        }
    }

    private func errorMessage(_ err: ServiceError?) -> String {
        switch err {
        case .unconfigured: return ru ? "Онлайн-сервис ещё не настроен." : "在线服务尚未配置。"
        case .offline: return ru ? "Нет подключения к сети." : "当前似乎处于离线状态。"
        case .timeout: return ru ? "Превышено время ожидания." : "加载超时，请重试。"
        case .quota: return ru ? "Превышен дневной лимит." : "今日请求额度已满。"
        default: return ru ? "Попробуйте загрузить статью ещё раз." : "请点击重试以获取文章正文。"
        }
    }
}

// MARK: - 1. readingSample (Upgraded Reusable Reader)

struct ReadingSampleView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ReadingSession

    var body: some View {
        ReusableArticleReaderView(
            articleID: "sample-clinic",
            ru: ru,
            api: api,
            store: store,
            session: session
        )
    }
}

// MARK: - 2. articles (Graded Reading List -> Lazy Body Loading)

struct GradedArticlesView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ReadingSession
    @State private var lastGradedArticleID: String? = GradedReadingLastArticleStore.load()

    @State private var selectedLevel: ReadingLevel? = nil

    private var filteredSummaries: [ReadingArticleSummary] {
        guard let selectedLevel else { return session.summaries }
        return session.summaries.filter { $0.level == selectedLevel }
    }

    private var continueSummary: ReadingArticleSummary? {
        guard let lastID = session.lastReadArticleID else { return nil }
        if session.sampleSummary?.id == lastID { return session.sampleSummary }
        return session.summaries.first(where: { $0.id == lastID })
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    OfflineBilingualReaderHubView(ru: ru, store: store)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "waveform.and.magnifyingglass")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(
                                LinearGradient(
                                    colors: [Color("PangyiAccent"), Color.indigo],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(ru ? "Билингва-ридер (офлайн)" : "分级双语精读点读机")
                                    .font(.headline)
                                Text("A1–B2")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            Text(ru ? "8 текстов · ударения офлайн · озвучка по фразам · словарь по тапу" : "8 篇原创精读 · 离线重音标注 · 逐句点读跟读 · 点词一键收词书")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityIdentifier("articles.offlineBilingualReader")
            }

            if let continueItem = continueSummary {
                Section(ru ? "Продолжить чтение" : "继续阅读") {
                    NavigationLink {
                        ReusableArticleReaderView(
                            articleID: continueItem.id,
                            ru: ru,
                            api: api,
                            store: store,
                            session: session
                        )
                    } label: {
                        HStack {
                            Image(systemName: "book.pages.fill")
                                .foregroundStyle(Color("PangyiAccent"))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(continueItem.title(ru: ru)).font(.headline)
                                Text("\(continueItem.level.rawValue) · \(continueItem.topic(ru: ru))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .accessibilityIdentifier("articles.continue")
                }
            }

            Section {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        levelChip(title: ru ? "Все уровни" : "全部级别", level: nil)
                        ForEach(ReadingLevel.allCases) { level in
                            levelChip(title: level.title(ru: ru), level: level)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
            }

            if session.isLoadingList && session.summaries.isEmpty {
                Section {
                    HStack {
                        ProgressView()
                        Text(ru ? "Загружаем список статей…" : "正在加载文章列表…")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(ru ? "Отмена" : "取消") {
                            session.cancelListLoad()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            } else if let err = session.listError, session.summaries.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Не удалось загрузить каталог статей." : "未能加载分级阅读列表（\(String(describing: err))）。")
                            .foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            session.reloadList(using: api)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else {
                Section(ru ? "Статьи (\(filteredSummaries.count))" : "分级短文（\(filteredSummaries.count) 篇）") {
                    ForEach(filteredSummaries) { item in
                        NavigationLink {
                            ReusableArticleReaderView(
                                articleID: item.id,
                                ru: ru,
                                api: api,
                                store: store,
                                session: session
                            )
                        } label: {
                            articleSummaryRow(item)
                        }
                        .accessibilityIdentifier("article.\(item.id)")
                    }
                }
            }
        }
        .navigationTitle(ru ? "Градированное чтение" : "分级阅读")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.articles")
        .onAppear {
            session.loadListIfNeeded(using: api)
        }
    }

    private func levelChip(title: String, level: ReadingLevel?) -> some View {
        let active = selectedLevel == level
        return Button {
            selectedLevel = level
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12))
                )
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func articleSummaryRow(_ item: ReadingArticleSummary) -> some View {
        let doneCount = session.completedQuestionIDs[item.id]?.count ?? 0
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.level.rawValue)
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                    .foregroundStyle(Color("PangyiAccent"))
                Text(item.topic(ru: ru))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(item.estimatedMinutes) \(ru ? "мин" : "分钟") · \(item.questionCount) \(ru ? "вопр." : "题")")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(item.titleRu).font(.headline)
            Text(item.titleZh).font(.subheadline).foregroundStyle(.secondary)
            Text(item.summary(ru: ru)).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
            if doneCount > 0 {
                Text(ru ? "Пройдено вопросов: \(doneCount)/\(item.questionCount)" : "已完成理解题：\(doneCount)/\(item.questionCount)")
                    .font(.caption2)
                    .foregroundStyle(.green)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 3. notes (Reading Notes CRUD + Jump Back + Stale Anchor Detection)

struct ReadingNotesView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ReadingSession

    @State private var searchText = ""
    @State private var favoritesOnly = false
    @State private var editingNote: ReadingNote?
    @State private var editDraftText = ""
    @State private var editFavoriteFlag = false

    private var visibleNotes: [ReadingNote] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return session.sessionNotes.filter { note in
            (!favoritesOnly || note.isFavoriteExcerpt) &&
            (q.isEmpty ||
                note.noteText.localizedCaseInsensitiveContains(q) ||
                note.excerptRu.localizedCaseInsensitiveContains(q) ||
                note.excerptZh.localizedCaseInsensitiveContains(q) ||
                note.articleTitleZh.localizedCaseInsensitiveContains(q) ||
                note.articleTitleRu.localizedCaseInsensitiveContains(q))
        }
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Обычные заметки и избранные выдержки сохраняются локально на этом устройстве (без загрузки в сеть). Избранные выдержки также добавляются в повторение с указанием статьи." : "存储说明：普通阅读笔记与收藏摘录均保存在本机（不上传云端）；收藏摘录会同步进入收藏夹并附带文章标题与 ID。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                Toggle(ru ? "Только избранные выдержки" : "仅看持久收藏摘录", isOn: $favoritesOnly)
                if !session.sessionNotes.isEmpty {
                    Button(role: .destructive) {
                        session.clearAllNotes(store: store)
                    } label: {
                        Label(ru ? "Очистить все заметки" : "清空全部阅读笔记", systemImage: "trash")
                    }
                }
            }

            if visibleNotes.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label(searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? (ru ? "Заметок пока нет" : "暂无阅读笔记") : (ru ? "Ничего не найдено" : "未找到匹配的阅读笔记"), systemImage: searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "note.text" : "magnifyingglass")
                    } description: {
                        Text(ru ? "Откройте любую статью в разделе чтения и нажмите «Заметка» под предложением." : "可在「阅读点词」或「分级阅读」中点击任意句子下方的「记笔记」来创建。")
                    }
                }
            } else {
                Section(ru ? "Заметки (\(visibleNotes.count))" : "笔记列表（\(visibleNotes.count) 条）") {
                    ForEach(visibleNotes) { note in
                        noteRow(note)
                    }
                    .onDelete { offsets in
                        for idx in offsets {
                            session.deleteNote(id: visibleNotes[idx].id, store: store)
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Заметки чтения" : "阅读笔记")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.notes")
        .searchable(text: $searchText, prompt: Text(ru ? "Поиск по заметкам" : "搜索笔记或摘录"))
        .sheet(item: $editingNote) { note in
            NavigationStack {
                Form {
                    Section(ru ? "Цитата" : "绑定原句") {
                        Text(note.excerptRu).font(.subheadline)
                        Text(note.excerptZh).font(.footnote).foregroundStyle(.secondary)
                    }
                    Section(ru ? "Текст заметки" : "编辑笔记") {
                        TextField(ru ? "Заметка" : "笔记内容", text: $editDraftText, axis: .vertical)
                            .lineLimit(3...6)
                        Toggle(ru ? "Избранная выдержка (постоянно)" : "收藏为持久摘录", isOn: $editFavoriteFlag)
                    }
                }
                .navigationTitle(ru ? "Редактировать заметку" : "编辑阅读笔记")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(ru ? "Отмена" : "取消") { editingNote = nil }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button(ru ? "Сохранить" : "保存") {
                            session.updateNote(id: note.id, noteText: editDraftText, isFavoriteExcerpt: editFavoriteFlag, store: store)
                            editingNote = nil
                        }
                    }
                }
            }
        }
    }

    private func noteRow(_ note: ReadingNote) -> some View {
        let loaded = session.loadedArticles[note.articleID]
        let outdated = loaded.map { note.isAnchorOutdated(for: $0) } ?? false

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(note.articleTitle(ru: ru))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color("PangyiAccent"))
                Text("v\(note.articleVersion) · P\(note.paragraphIndex + 1):S\(note.sentenceRange.startSentenceIndex + 1)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if note.isFavoriteExcerpt {
                    Label(ru ? "Постоянно" : "已持久收藏", systemImage: "bookmark.fill")
                        .font(.caption2)
                        .foregroundStyle(.orange)
                } else {
                    Text(ru ? "Сессия" : "仅本会话")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }

            if outdated {
                Label(ru ? "Оригинал обновлён — привязка устарела" : "原文已更新，原句定位可能失效", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            Text(note.excerptRu)
                .font(.subheadline)
                .lineLimit(2)

            if !note.noteText.isEmpty {
                Text(note.noteText)
                    .font(.body)
            }

            HStack(spacing: 14) {
                NavigationLink {
                    ReusableArticleReaderView(
                        articleID: note.articleID,
                        ru: ru,
                        api: api,
                        store: store,
                        session: session,
                        jumpTarget: ReadingJumpTarget(
                            articleID: note.articleID,
                            paragraphIndex: note.paragraphIndex,
                            sentenceRange: note.sentenceRange,
                            expectedVersion: note.articleVersion
                        )
                    )
                } label: {
                    Label(ru ? "К оригиналу" : "回到原文", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                }

                Button {
                    session.updateNote(
                        id: note.id,
                        noteText: note.noteText,
                        isFavoriteExcerpt: !note.isFavoriteExcerpt,
                        store: store
                    )
                } label: {
                    Label(
                        note.isFavoriteExcerpt ? (ru ? "В избранном" : "已收进收藏") : (ru ? "В избранное" : "收进收藏"),
                        systemImage: note.isFavoriteExcerpt ? "bookmark.fill" : "bookmark"
                    )
                    .font(.caption)
                }
                .buttonStyle(.borderless)

                Button {
                    editDraftText = note.noteText
                    editFavoriteFlag = note.isFavoriteExcerpt
                    editingNote = note
                } label: {
                    Label(ru ? "Изменить" : "编辑", systemImage: "pencil")
                        .font(.caption)
                }
                .buttonStyle(.borderless)

                Spacer()

                Button(role: .destructive) {
                    session.deleteNote(id: note.id, store: store)
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - 4. news (Current Affairs Reading Exercises + Attribution Guardrails)

private enum NewsDateFilter: String, CaseIterable, Identifiable {
    case all, recent7, recent30
    var id: String { rawValue }
    func label(ru: Bool) -> String {
        switch self {
        case .all: return ru ? "Все даты" : "全部日期"
        case .recent7: return ru ? "За 7 дней" : "近 7 天"
        case .recent30: return ru ? "За 30 дней" : "近 30 天"
        }
    }
}

struct NewsReadingView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ReadingSession

    @State private var selectedTopic: String? = nil
    @State private var dateFilter: NewsDateFilter = .all
    @State private var activeItem: ReadingNewsItem?
    @State private var readIDs: Set<String> = NewsReadStore.load()
    @State private var unreadOnly = false

    private var topics: [(id: String, label: String)] {
        var seen = Set<String>()
        var list: [(String, String)] = []
        for item in session.newsItems where seen.insert(item.topic).inserted {
            list.append((item.topic, item.topicLabel(ru: ru)))
        }
        return list
    }

    private var filteredItems: [ReadingNewsItem] {
        let referenceDate = session.newsItems
            .compactMap { Self.isoDateFormatter.date(from: $0.publishedDate) }
            .max() ?? Date()

        return session.newsItems.filter { item in
            if unreadOnly && readIDs.contains(item.id) { return false }
            if let selectedTopic, item.topic != selectedTopic { return false }
            guard dateFilter != .all, let itemDate = Self.isoDateFormatter.date(from: item.publishedDate) else {
                return true
            }
            let days = Calendar.current.dateComponents([.day], from: itemDate, to: referenceDate).day ?? 0
            switch dateFilter {
            case .all: return true
            case .recent7: return days <= 7
            case .recent30: return days <= 30
            }
        }
    }

    private static let isoDateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.calendar = Calendar(identifier: .gregorian)
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy-MM-dd"
        return df
    }()

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Учебные материалы ниже помечены как авторские примеры. Реальные новости отображаются только при наличии проверенной ссылки и даты источника." : "以下自编时事短文均标注「原创示例练习」，不伪造新闻或抓取外部正文；接入真实资讯时仅展示可核实的授权来源链接与发布日期。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "newspaper.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                Picker(ru ? "Период" : "日期筛选", selection: $dateFilter) {
                    ForEach(NewsDateFilter.allCases) { f in
                        Text(f.label(ru: ru)).tag(f)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(ru ? "Только непрочитанные" : "只看未读", isOn: $unreadOnly)
                    .font(.subheadline)

                if !topics.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            topicChip(id: nil, title: ru ? "Все темы" : "全部主题")
                            ForEach(topics, id: \.id) { t in
                                topicChip(id: t.id, title: t.label)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }

            if session.isLoadingNews && session.newsItems.isEmpty {
                Section {
                    HStack {
                        ProgressView()
                        Text(ru ? "Загружаем упражнения…" : "正在加载时事阅读练习…")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(ru ? "Отмена" : "取消") { session.cancelNewsLoad() }
                            .buttonStyle(.bordered)
                    }
                }
            } else if session.newsError != nil && session.newsItems.isEmpty {
                Section {
                    Button(ru ? "Повторить загрузку" : "重新加载") {
                        session.reloadNews(using: api)
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else {
                Section(ru ? "Материалы (\(filteredItems.count))" : "时事短文（\(filteredItems.count) 篇）") {
                    ForEach(filteredItems) { item in
                        Button {
                            readIDs = NewsReadStore.markRead(item.id)
                            activeItem = item
                        } label: {
                            newsRow(item)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("news.\(item.id)")
                    }
                }
            }
        }
        .navigationTitle(ru ? "Чтение новостей" : "时事阅读")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.news")
        .onAppear {
            readIDs = NewsReadStore.load()
            session.loadNewsIfNeeded(using: api)
        }
        .sheet(item: $activeItem) { item in
            NewsArticleDetailSheet(item: item, ru: ru, api: api, store: store)
        }
    }

    private func topicChip(id: String?, title: String) -> some View {
        let active = selectedTopic == id
        return Button {
            selectedTopic = id
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12)))
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func newsRow(_ item: ReadingNewsItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if item.isSampleExercise {
                    Text(ru ? "Учебный пример" : "原创示例练习")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.15), in: Capsule())
                        .foregroundStyle(.orange)
                }
                Text(item.topicLabel(ru: ru))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if readIDs.contains(item.id) {
                    Text(ru ? "Прочитано" : "已读")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.green.opacity(0.14), in: Capsule())
                        .foregroundStyle(.green)
                }
                Text(item.publishedDate)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            Text(item.titleRu).font(.headline)
            Text(item.titleZh).font(.subheadline).foregroundStyle(.secondary)
            Text(item.sourceLabel(ru: ru))
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
}

private struct NewsArticleDetailSheet: View {
    let item: ReadingNewsItem
    let ru: Bool
    let api: APIClient
    let store: StudyRepository

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = SpeechPlayer()
    @State private var revealedIDs: Set<String> = []
    @State private var selectedWord: TappedWordContext?
    @State private var speechFailed = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        if item.isSampleExercise {
                            Text(ru ? "Учебный пример" : "原创示例练习")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.orange.opacity(0.15), in: Capsule())
                                .foregroundStyle(.orange)
                        }
                        Spacer()
                        Text(item.publishedDate).font(.caption).foregroundStyle(.secondary)
                    }
                    Text(item.titleRu).font(.title3.bold())
                    Text(item.titleZh).font(.subheadline).foregroundStyle(.secondary)
                    Text(item.sourceLabel(ru: ru)).font(.caption).foregroundStyle(.secondary)
                    if let url = item.verifiedSourceURL {
                        Link(destination: url) {
                            Label(ru ? "Открыть источник" : "查看原始出处链接", systemImage: "link")
                                .font(.caption)
                        }
                    }
                    if speechFailed { Text("speech.unavailable").font(.caption).foregroundStyle(.orange) }
                }

                Section(ru ? "Текст (нажмите на слово)" : "正文（支持句内点词）") {
                    ForEach(item.sentences) { sentence in
                        VStack(alignment: .leading, spacing: 8) {
                            RussianInteractiveText(text: sentence.stressedRu) { token in
                                speech.stop()
                                selectedWord = TappedWordContext(token: token, sentence: sentence.ruText)
                            }
                            if revealedIDs.contains(sentence.id) {
                                Text(sentence.zhText).font(.subheadline).foregroundStyle(.secondary)
                            }
                            HStack {
                                Button {
                                    speechFailed = !speech.play(sentence.ruText)
                                } label: {
                                    Label(ru ? "Слушать" : "朗读", systemImage: "speaker.wave.2").font(.caption)
                                }
                                Spacer()
                                Button {
                                    if revealedIDs.contains(sentence.id) {
                                        revealedIDs.remove(sentence.id)
                                    } else {
                                        revealedIDs.insert(sentence.id)
                                    }
                                } label: {
                                    Text(revealedIDs.contains(sentence.id) ? (ru ? "Скрыть" : "收起译文") : (ru ? "Перевод" : "显示译文"))
                                        .font(.caption)
                                }
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if !item.keywords.isEmpty {
                    Section(ru ? "Словарь" : "关键词") {
                        ForEach(item.keywords) { kw in
                            HStack {
                                Text(kw.stressed).font(.headline)
                                Spacer()
                                Text("\(kw.pos) · \(kw.zh)").font(.subheadline).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(item.topicLabel(ru: ru))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Готово" : "完成") { dismiss() }
                }
            }
            .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { ctx in
                WordLookupSheet(
                    token: ctx.token,
                    contextSentence: ctx.sentence,
                    api: api,
                    studyRepository: store,
                    onSpeak: { speech.play($0) }
                )
            }
            .onDisappear { speech.stop() }
        }
    }
}


// MARK: - 📖 分级俄语双语精读点读机（离线重音标注 · 逐句点读跟读 · 点词收词书）

struct OfflineBilingualReaderHubView: View {
    let ru: Bool
    let store: StudyRepository

    @State private var selectedLevel: BilingualReadingLevel? = nil

    private var filteredArticles: [BilingualReadingArticle] {
        BilingualReadingLibrary.articles(for: selectedLevel)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heroHeader
                levelFilterBar
                ForEach(filteredArticles) { article in
                    NavigationLink {
                        OfflineBilingualReaderDetailView(article: article, ru: ru, store: store)
                    } label: {
                        articleCard(article)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(ru ? "Билингва-ридер" : "双语精读点读机")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ru ? "Интенсивное чтение с озвучкой и ударениями" : "离线重音 · 逐句点读 · 生词秒收")
                .font(.headline.bold())
                .foregroundStyle(.white)
            Text(ru ? "Нажимайте на любое предложение для озвучки или на любое слово для мгновенного разбора офлайн." : "无需联网：点任意句子立即朗读，点任意俄语单词查词元释义并一键加入生词本。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(
                colors: [Color("PangyiAccent"), Color.indigo],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private var levelFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterChip(title: ru ? "Все (8)" : "全部 (8)", level: nil)
                ForEach(BilingualReadingLevel.allCases) { level in
                    filterChip(title: level.title(ru: ru), level: level)
                }
            }
        }
    }

    private func filterChip(title: String, level: BilingualReadingLevel?) -> some View {
        let active = selectedLevel == level
        return Button {
            selectedLevel = level
        } label: {
            Text(title)
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    active ? Color("PangyiAccent") : Color(uiColor: .secondarySystemGroupedBackground),
                    in: Capsule()
                )
                .foregroundStyle(active ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func articleCard(_ article: BilingualReadingArticle) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(article.level.rawValue)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(levelTint(article.level).opacity(0.16), in: Capsule())
                    .foregroundStyle(levelTint(article.level))
                Text(article.category(ru: ru))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                Label(ru ? "\(article.estimatedMinutes) мин" : "约 \(article.estimatedMinutes) 分钟", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Text(article.titleRu)
                .font(.headline.bold())
                .foregroundStyle(.primary)
            Text(article.titleZh)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("PangyiAccent"))
            Text(article.summaryZh)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            HStack(spacing: 12) {
                Label(ru ? "\(article.sentences.count) фраз" : "\(article.sentences.count) 句点读", systemImage: "speaker.wave.2")
                Label(ru ? "\(article.keyVocab.count) слов" : "\(article.keyVocab.count) 核心词", systemImage: "bookmark")
                Label(ru ? "Тест" : "含精读测验", systemImage: "checkmark.seal")
            }
            .font(.caption2)
            .foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func levelTint(_ level: BilingualReadingLevel) -> Color {
        switch level {
        case .a1: return .green
        case .a2: return .blue
        case .b1: return .purple
        case .b2: return .orange
        }
    }
}

private struct BilingualTappedWord: Identifiable {
    let id = UUID()
    let surface: String
    let stressed: String
    let lemma: String?
    let gloss: String?
    let sentence: String
}

struct OfflineBilingualReaderDetailView: View {
    let article: BilingualReadingArticle
    let ru: Bool
    let store: StudyRepository

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var showStressMarks: Bool = AppPreferencesStore.load().showStressHighlights
    @State private var showTranslation: Bool = true
    @State private var speechRateMultiplier: Double = 0.85
    @State private var readingFontSize: CGFloat = 17
    @State private var activeSentenceIndex: Int? = nil
    @State private var isAutoPlaying: Bool = false
    @State private var loopCurrentSentence: Bool = false
    @State private var autoPlayTask: Task<Void, Never>? = nil
    @State private var peekedSentenceIDs: Set<String> = []
    @State private var savedAllKeyVocab: Bool = false
    @State private var copiedInspectedWord: Bool = false

    @State private var offlineIndex: OfflineLexiconIndex? = nil
    @State private var inspectedWord: BilingualTappedWord? = nil
    @State private var savedToastWord: String? = nil
    @State private var pickedQuizOption: Int? = nil

    private var actualSpeechRate: Float {
        let base = AVSpeechUtteranceDefaultSpeechRate
        return max(0.32, min(0.62, base * Float(speechRateMultiplier)))
    }

    private var slowSpeechRate: Float {
        let base = AVSpeechUtteranceDefaultSpeechRate
        return max(0.30, base * 0.70)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                articleHeaderCard
                audioControlBar
                if let toast = savedToastWord {
                    savedWordToast(toast)
                }
                sentencesListSection
                keyVocabSection
                culturalTipCard
                comprehensionQuizCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(article.level.rawValue + " · " + article.category(ru: ru))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showStressMarks.toggle()
                    triggerLightHaptic()
                } label: {
                    Text(showStressMarks ? (ru ? "Удар. ✓" : "重音 ✓") : (ru ? "Удар." : "重音"))
                        .font(.caption.bold())
                }
                Button {
                    showTranslation.toggle()
                    if showTranslation {
                        peekedSentenceIDs.removeAll()
                    }
                    triggerLightHaptic()
                } label: {
                    Text(showTranslation ? (ru ? "Перев. ✓" : "译文 ✓") : (ru ? "Перев." : "译文"))
                        .font(.caption.bold())
                }
            }
        }
        .task {
            if offlineIndex == nil {
                offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
            }
        }
        .onDisappear {
            stopAutoPlay()
            speech.stop()
        }
        .sheet(item: $inspectedWord) { item in
            wordInspectorSheet(item)
                .presentationDetents([.medium])
        }
    }

    // MARK: - Sections

    private var articleHeaderCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            if showStressMarks {
                StressedRussianText(annotatedResult(for: article.titleRu).annotatedText)
                    .font(.title3.bold())
            } else {
                Text(article.titleRu)
                    .font(.title3.bold())
            }
            Text(article.titleZh)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color("PangyiAccent"))
            Text(article.summaryZh)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var audioControlBar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    triggerLightHaptic()
                    if isAutoPlaying {
                        stopAutoPlay()
                        speech.stop()
                    } else {
                        startAutoPlay(from: activeSentenceIndex ?? 0)
                    }
                } label: {
                    Label(
                        isAutoPlaying ? (ru ? "Пауза" : "暂停连播") : (ru ? "Слушать всё" : "全文连播"),
                        systemImage: isAutoPlaying ? "pause.fill" : "play.fill"
                    )
                    .font(.subheadline.bold())
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color("PangyiAccent"), in: Capsule())
                    .foregroundStyle(.white)
                }
                .buttonStyle(.plain)

                Button {
                    let prev = max(0, (activeSentenceIndex ?? 0) - 1)
                    playSingleSentence(at: prev)
                } label: {
                    Image(systemName: "backward.end.fill")
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)

                Button {
                    let next = min(article.sentences.count - 1, (activeSentenceIndex ?? -1) + 1)
                    playSingleSentence(at: next)
                } label: {
                    Image(systemName: "forward.end.fill")
                        .padding(8)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                }
                .buttonStyle(.plain)

                Spacer()

                Button {
                    loopCurrentSentence.toggle()
                    triggerLightHaptic()
                } label: {
                    Label(ru ? "Повтор" : "单句复读", systemImage: "repeat.1")
                        .font(.caption.weight(.bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            (loopCurrentSentence ? Color.orange : Color.secondary).opacity(0.14),
                            in: Capsule()
                        )
                        .foregroundStyle(loopCurrentSentence ? .orange : .secondary)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                Text(ru ? "Скорость:" : "语速：")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                ForEach([0.7, 0.85, 1.0], id: \.self) { mult in
                    let active = abs(speechRateMultiplier - mult) < 0.01
                    Button(String(format: "%.2g×", mult)) {
                        speechRateMultiplier = mult
                        triggerLightHaptic()
                    }
                    .font(.caption.bold().monospacedDigit())
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(active ? Color("PangyiAccent").opacity(0.18) : Color.secondary.opacity(0.1), in: Capsule())
                    .foregroundStyle(active ? Color("PangyiAccent") : .primary)
                    .buttonStyle(.plain)
                }

                Spacer()

                HStack(spacing: 6) {
                    Button("A-") {
                        readingFontSize = max(15, readingFontSize - 2)
                        triggerLightHaptic()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1), in: Capsule())
                    .foregroundStyle(readingFontSize <= 15 ? .secondary : .primary)
                    .buttonStyle(.plain)

                    Button("A+") {
                        readingFontSize = min(21, readingFontSize + 2)
                        triggerLightHaptic()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.1), in: Capsule())
                    .foregroundStyle(readingFontSize >= 21 ? .secondary : .primary)
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func savedWordToast(_ word: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
            Text(ru ? "Сохранено в словарь: \(word)" : "已加入生词本：\(word)")
                .font(.caption.bold())
            Spacer()
        }
        .padding(10)
        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var sentencesListSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(article.sentences.enumerated()), id: \.element.id) { idx, sentence in
                sentenceCard(index: idx, sentence: sentence)
            }
        }
    }

    private func sentenceCard(index: Int, sentence: BilingualReadingSentence) -> some View {
        let isActive = activeSentenceIndex == index
        let annotated = annotatedResult(for: sentence.russian)
        let displayText = showStressMarks ? annotated.annotatedText : sentence.russian
        let tokens = annotated.tokens.filter(\.isRussianWord)
        let cardBG: Color = isActive ? Color("PangyiAccent").opacity(0.08) : Color(uiColor: .secondarySystemGroupedBackground)
        let borderColor: Color = isActive ? Color("PangyiAccent").opacity(0.45) : .clear

        return VStack(alignment: .leading, spacing: 10) {
            sentenceMainRow(index: index, sentence: sentence, displayText: displayText, isActive: isActive)
            sentenceTokenStrip(tokens: tokens, sentenceText: sentence.russian)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardBG, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(borderColor, lineWidth: 1.5)
        )
    }

    private func sentenceMainRow(
        index: Int,
        sentence: BilingualReadingSentence,
        displayText: String,
        isActive: Bool
    ) -> some View {
        let translationVisible = showTranslation || peekedSentenceIDs.contains(sentence.id)

        return HStack(alignment: .top, spacing: 10) {
            VStack(spacing: 6) {
                Button {
                    playSingleSentence(at: index)
                } label: {
                    Image(systemName: isActive ? "speaker.wave.3.fill" : "play.circle.fill")
                        .font(.title3)
                        .foregroundStyle(isActive ? Color("PangyiAccent") : .secondary)
                }
                .buttonStyle(.plain)

                Button {
                    playSingleSentence(at: index, rateOverride: slowSpeechRate)
                } label: {
                    Text("0.7×")
                        .font(.system(size: 10, weight: .bold).monospacedDigit())
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Color.orange.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 6) {
                Group {
                    if showStressMarks {
                        StressedRussianText(displayText)
                    } else {
                        Text(displayText)
                    }
                }
                .font(.system(size: readingFontSize, weight: isActive ? .semibold : .regular))
                .lineSpacing(4)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
                .onTapGesture {
                    playSingleSentence(at: index)
                }

                if translationVisible {
                    Text(sentence.chinese)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            _ = peekedSentenceIDs.insert(sentence.id)
                        }
                        triggerLightHaptic()
                    } label: {
                        Label(ru ? "Показать перевод" : "轻点偷看本句译文", systemImage: "eye")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Color("PangyiAccent").opacity(0.10), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let note = sentence.noteZh {
                    Text("📌 " + note)
                        .font(.caption)
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }
        }
    }

    private func sentenceTokenStrip(tokens: [AnnotatedRussianToken], sentenceText: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(tokens) { tok in
                    tokenChipButton(tok: tok, sentenceText: sentenceText)
                }
            }
        }
    }

    private func tokenChipButton(tok: AnnotatedRussianToken, sentenceText: String) -> some View {
        let chipBG: Color = (tok.matchedLexeme?.gloss != nil ? Color("PangyiAccent") : Color.secondary).opacity(0.10)
        return Button {
            copiedInspectedWord = false
            inspectedWord = BilingualTappedWord(
                surface: tok.original,
                stressed: tok.annotated,
                lemma: tok.matchedLexeme?.lemma,
                gloss: tok.matchedLexeme?.gloss,
                sentence: sentenceText
            )
            triggerLightHaptic()
        } label: {
            Text(showStressMarks ? tok.annotated : tok.original)
                .font(.caption2.weight(.medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(chipBG, in: Capsule())
                .foregroundStyle(.primary)
        }
        .buttonStyle(.plain)
    }

    private var keyVocabSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(ru ? "Ключевые слова статьи" : "本篇核心高频词")
                    .font(.headline)
                Spacer()
                Button {
                    saveAllKeyVocabToBook()
                } label: {
                    Label(
                        savedAllKeyVocab
                            ? (ru ? "Все сохранены ✓" : "已全部入复习本 ✓")
                            : (ru ? "Сохранить все" : "一键全入复习本"),
                        systemImage: savedAllKeyVocab ? "checkmark.circle.fill" : "bookmark.circle.fill"
                    )
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        (savedAllKeyVocab ? Color.green : Color("PangyiAccent")).opacity(0.14),
                        in: Capsule()
                    )
                    .foregroundStyle(savedAllKeyVocab ? .green : Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
            }

            ForEach(article.keyVocab) { vocab in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            StressedRussianText(vocab.stressed)
                                .font(.subheadline.bold())
                            Text(vocab.posZh)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.secondary.opacity(0.12), in: Capsule())
                                .foregroundStyle(.secondary)
                        }
                        Text(vocab.glossZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        _ = speech.speakRussian(vocab.lemma, rate: actualSpeechRate, ru: ru)
                        triggerLightHaptic()
                    } label: {
                        Image(systemName: "speaker.wave.2")
                            .padding(7)
                            .background(Color.secondary.opacity(0.12), in: Circle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        saveWordToBook(russian: vocab.lemma, stressed: vocab.stressed, lemma: vocab.lemma, gloss: vocab.glossZh, sentence: article.titleRu)
                    } label: {
                        Label(ru ? "В словарь" : "收词书", systemImage: "plus.circle.fill")
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)
                }
                .padding(10)
                .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
        }
    }

    private var culturalTipCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(ru ? "Культурная заметка" : "俄罗斯文化与语言贴士", systemImage: "sparkles")
                .font(.subheadline.bold())
                .foregroundStyle(.orange)
            Text(article.culturalTipZh)
                .font(.caption)
                .foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var comprehensionQuizCard: some View {
        let quiz = article.quiz
        return VStack(alignment: .leading, spacing: 10) {
            Label(ru ? "Проверка понимания" : "精读理解小测", systemImage: "checkmark.seal.fill")
                .font(.headline)
                .foregroundStyle(Color("PangyiAccent"))
            Text(ru ? quiz.questionRu : quiz.questionZh)
                .font(.subheadline.weight(.semibold))
            ForEach(Array(quiz.options.enumerated()), id: \.offset) { idx, option in
                let isPicked = pickedQuizOption == idx
                let isCorrect = idx == quiz.correctIndex
                let bg: Color = {
                    guard pickedQuizOption != nil else { return Color.secondary.opacity(0.10) }
                    if isCorrect { return Color.green.opacity(0.18) }
                    if isPicked { return Color.red.opacity(0.18) }
                    return Color.secondary.opacity(0.08)
                }()
                Button {
                    pickedQuizOption = idx
                    triggerLightHaptic()
                } label: {
                    HStack {
                        Text(option)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer()
                        if pickedQuizOption != nil && isCorrect {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                        } else if isPicked && !isCorrect {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.red)
                        }
                    }
                    .padding(11)
                    .background(bg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if pickedQuizOption != nil {
                Text("💡 " + quiz.explanationZh)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func wordInspectorSheet(_ item: BilingualTappedWord) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 4) {
                        StressedRussianText(item.stressed)
                            .font(.title2.bold())
                        if let lemma = item.lemma, lemma.lowercased() != item.surface.lowercased() {
                            Text(ru ? "Начальная форма: \(lemma)" : "词典原形：\(lemma)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()

                    Button {
                        #if canImport(UIKit)
                        UIPasteboard.general.string = showStressMarks ? item.stressed : item.surface
                        #endif
                        copiedInspectedWord = true
                        triggerLightHaptic()
                    } label: {
                        Image(systemName: copiedInspectedWord ? "checkmark" : "doc.on.doc")
                            .font(.subheadline.weight(.semibold))
                            .padding(9)
                            .background((copiedInspectedWord ? Color.green : Color.secondary).opacity(0.14), in: Circle())
                            .foregroundStyle(copiedInspectedWord ? .green : .secondary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        _ = speech.speakRussian(item.surface, rate: slowSpeechRate, ru: ru)
                        triggerLightHaptic()
                    } label: {
                        Text("0.7×")
                            .font(.caption.bold().monospacedDigit())
                            .padding(.horizontal, 9)
                            .padding(.vertical, 8)
                            .background(Color.orange.opacity(0.14), in: Capsule())
                            .foregroundStyle(.orange)
                    }
                    .buttonStyle(.plain)

                    Button {
                        _ = speech.speakRussian(item.surface, rate: actualSpeechRate, ru: ru)
                        triggerLightHaptic()
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.title3)
                            .padding(10)
                            .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)
                }

                Text(item.gloss ?? (ru ? "Перевод не найден в базовом индексе" : "离线基础释义暂未收录该变形，可保存至生词本"))
                    .font(.body)
                    .foregroundStyle(.primary)

                Text(item.sentence)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                Button {
                    saveWordToBook(
                        russian: item.lemma ?? item.surface,
                        stressed: item.stressed,
                        lemma: item.lemma ?? item.surface,
                        gloss: item.gloss ?? item.surface,
                        sentence: item.sentence
                    )
                    inspectedWord = nil
                } label: {
                    Label(ru ? "Добавить в словарь" : "一键加入生词本", systemImage: "bookmark.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)

                Spacer()
            }
            .padding(20)
            .navigationTitle(ru ? "Разбор слова" : "离线点词释义")
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    // MARK: - Helpers

    private static let fallbackLexicon = OfflineLexiconIndex()

    private func annotatedResult(for text: String) -> RussianStressAnnotationResult {
        RussianStressAnnotator.annotate(text, using: offlineIndex ?? Self.fallbackLexicon)
    }

    private func playSingleSentence(at index: Int, rateOverride: Float? = nil) {
        stopAutoPlay()
        guard article.sentences.indices.contains(index) else { return }
        activeSentenceIndex = index
        let sentence = article.sentences[index]
        _ = speech.speakRussian(sentence.russian, lineID: sentence.id, rate: rateOverride ?? actualSpeechRate, ru: ru)
        triggerLightHaptic()
    }

    private func startAutoPlay(from startIndex: Int) {
        stopAutoPlay()
        isAutoPlaying = true
        autoPlayTask = Task { @MainActor in
            var idx = max(0, min(startIndex, article.sentences.count - 1))
            while !Task.isCancelled && isAutoPlaying && idx < article.sentences.count {
                activeSentenceIndex = idx
                let sentence = article.sentences[idx]
                _ = speech.speakRussian(sentence.russian, lineID: sentence.id, rate: actualSpeechRate, ru: ru)
                let estSeconds = max(2.2, Double(sentence.russian.count) * 0.085 / max(speechRateMultiplier, 0.5))
                try? await Task.sleep(nanoseconds: UInt64(estSeconds * 1_000_000_000))
                if !loopCurrentSentence {
                    idx += 1
                }
            }
            isAutoPlaying = false
        }
    }

    private func stopAutoPlay() {
        isAutoPlaying = false
        autoPlayTask?.cancel()
        autoPlayTask = nil
    }

    private func saveAllKeyVocabToBook() {
        for vocab in article.keyVocab {
            let item = StudyItem(
                kind: .word,
                russianText: vocab.lemma,
                stressedText: vocab.stressed,
                lemma: vocab.lemma,
                chineseMeaning: vocab.glossZh,
                contextSentence: article.titleRu,
                sourceArticleID: article.id,
                sourceArticleTitle: article.titleZh
            )
            store.upsertFavorite(item)
        }
        savedAllKeyVocab = true
        savedToastWord = ru ? "\(article.keyVocab.count) слов" : "全部 \(article.keyVocab.count) 个核心词"
        triggerSuccessHaptic()
    }

    private func saveWordToBook(russian: String, stressed: String, lemma: String, gloss: String, sentence: String) {
        let item = StudyItem(
            kind: .word,
            russianText: russian,
            stressedText: stressed,
            lemma: lemma,
            chineseMeaning: gloss,
            contextSentence: sentence,
            sourceArticleID: article.id,
            sourceArticleTitle: article.titleZh
        )
        _ = store.toggleFavorite(item)
        savedToastWord = stressed
        triggerLightHaptic()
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
}
