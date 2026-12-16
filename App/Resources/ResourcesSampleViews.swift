import PangyiCore
import SwiftUI

@MainActor
final class ResourcesSession: ObservableObject {
    @Published private(set) var dataset: ResourcesSampleDataset?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    func load(api: APIClient, ru: Bool) async {
        if dataset != nil || isLoading { return }
        isLoading = true
        defer { isLoading = false }
        do {
            dataset = try await api.resources()
            errorMessage = nil
        } catch {
            errorMessage = ru ? "Не удалось загрузить примеры ресурсов." : "暂时无法加载资源示例。"
        }
    }
}

private struct SelectedResourceWord: Identifiable {
    let id = UUID()
    let token: RussianTextToken
    let sentence: String
}

private struct OriginalSampleBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "sparkles.rectangle.stack")
                .foregroundStyle(.teal)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ResourceLibraryView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0
    @State private var selectedLevel = "ALL"
    @State private var searchQuery = LibrarySearchDraftStore.load()
    @State private var lastSavedBookID: String? = AudiobookProgressStore.load().lastBookID
    @State private var lastSavedParagraphIndex: Int = AudiobookProgressStore.load().lastParagraphIndex

    private let levels = ["ALL", "A1", "A2", "B1", "B2"]

    var body: some View {
        let _ = favVersion
        List {
            Section {
                OriginalSampleBanner(text: session.dataset?.externalMediaNotice ?? "旁译原创示例 · 点击俄语词可查词，支持本机收藏与本机朗读。")
                Picker(ru ? "Уровень" : "难度筛选", selection: $selectedLevel) {
                    ForEach(levels, id: \.self) { level in
                        Text(level == "ALL" ? (ru ? "Все" : "全部") : level).tag(level)
                    }
                }
                .pickerStyle(.segmented)
            }
            if let allTexts = session.dataset?.libraryTexts {
                let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                let levelFiltered = selectedLevel == "ALL" ? allTexts : allTexts.filter { $0.level == selectedLevel }
                let texts = q.isEmpty ? levelFiltered : levelFiltered.filter { doc in
                    doc.titleZh.localizedCaseInsensitiveContains(q)
                        || doc.titleRu.localizedCaseInsensitiveContains(q)
                        || doc.paragraphs.contains { $0.ru.localizedCaseInsensitiveContains(q) || $0.zh.localizedCaseInsensitiveContains(q) }
                }
                ForEach(texts) { doc in
                    Section("\(doc.level) · \(doc.titleZh)") {
                        Text(doc.titleRu).font(.headline)
                        ForEach(doc.paragraphs) { para in
                            VStack(alignment: .leading, spacing: 6) {
                                RussianInteractiveText(text: para.ru) { token in
                                    let pIdx = doc.paragraphs.firstIndex(where: { $0.id == para.id }) ?? 0
                                    AudiobookProgressStore.save(bookID: doc.id, paragraphIndex: pIdx)
                                    lastSavedBookID = doc.id
                                    lastSavedParagraphIndex = pIdx
                                    selectedWord = SelectedResourceWord(token: token, sentence: para.ru)
                                }
                                Text(para.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(para.ru, lineID: para.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Слушать" : "朗读", systemImage: "speaker.wave.2.fill").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:lib:\(para.id)", kind: .sentence, russianText: para.ru, chineseMeaning: para.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Label(saved ? (ru ? "В избранном" : "已收藏") : (ru ? "Сохранить" : "收藏本句"), systemImage: saved ? "star.fill" : "star")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .navigationTitle(ru ? "Библиотека примеров" : "原创文库")
        .accessibilityIdentifier("screen.library")
        .searchable(text: $searchQuery, prompt: Text(ru ? "Поиск по учебникам" : "搜索课本与段落"))
        .onChange(of: searchQuery) { _, newVal in
            LibrarySearchDraftStore.save(newVal)
        }
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourceVideosView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var lastLessonID: String? = VideoCourseProgressStore.loadLastLessonID()
    @State private var favVersion = 0

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные диалоги Pangyi без внешних видеопотоков." : "旁译原创示例 · 仅提供原创情景对白与本机朗读，不包含外部影视播放地址。")
            }
            if let dialogues = session.dataset?.videoDialogues {
                ForEach(dialogues) { dlg in
                    Section(dlg.titleZh) {
                        Text(dlg.titleRu).font(.headline)
                        Text(dlg.sceneNoteZh).font(.caption).foregroundStyle(.secondary)
                        ForEach(dlg.lines) { line in
                            VStack(alignment: .leading, spacing: 6) {
                                if let speaker = line.speaker {
                                    Text(speaker).font(.caption.bold()).foregroundStyle(.teal)
                                }
                                RussianInteractiveText(text: line.ru) { token in
                                    VideoCourseProgressStore.saveLastLessonID(dlg.id)
                                    lastLessonID = dlg.id
                                    selectedWord = SelectedResourceWord(token: token, sentence: line.ru)
                                }
                                Text(line.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(line.ru, lineID: line.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Озвучить" : "朗读对白", systemImage: "speaker.wave.2.fill").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:vid:\(line.id)", kind: .sentence, russianText: line.ru, chineseMeaning: line.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: saved ? "star.fill" : "star")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Оригинальные диалоги" : "情景对白示例")
        .accessibilityIdentifier("screen.videos")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourceFilmWordsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var selectedTheme: String? = nil
    @State private var favVersion = 0
    @State private var lastClipID: String? = MovieClipProgressStore.loadLastClipID()
    @State private var learnedIDs: Set<String> = FilmWordLearnedStore.load()

    private var themes: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for w in session.dataset?.filmWords ?? [] where seen.insert(w.tagZh).inserted {
            result.append(w.tagZh)
        }
        return result
    }

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные примеры разговорных слов Pangyi." : "旁译原创示例 · 高频口语与对白词卡，支持按主题分组查看、点词查询与本机收藏，不含外部影视片段。")
            }
            if let allWords = session.dataset?.filmWords {
                if !themes.isEmpty {
                    Section(ru ? "Темы (\(themes.count))" : "按主题分组（点选只看该主题）") {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                Button(ru ? "Все (\(allWords.count))" : "全部主题（\(allWords.count)）") {
                                    selectedTheme = nil
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(selectedTheme == nil ? Color("PangyiAccent") : Color.secondary.opacity(0.14)))
                                .foregroundStyle(selectedTheme == nil ? .white : .primary)
                                .buttonStyle(.plain)

                                ForEach(themes, id: \.self) { theme in
                                    let count = allWords.filter { $0.tagZh == theme }.count
                                    let active = selectedTheme == theme
                                    Button("\(theme) (\(count))") {
                                        selectedTheme = theme
                                    }
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.14)))
                                    .foregroundStyle(active ? .white : .primary)
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                let words = selectedTheme == nil ? allWords : allWords.filter { $0.tagZh == selectedTheme }
                ForEach(words) { word in
                    let favItem = word.makeFavoriteStudyItem()
                    let saved = store.contains(id: favItem.id)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(word.wordRu).font(.headline)
                            Text("— \(word.meaningZh)").font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                _ = speech.speakRussian(word.wordRu, lineID: word.id, rate: 0.45, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.borderless)
                            Button {
                                _ = store.toggleFavorite(favItem)
                                favVersion += 1
                            } label: {
                                Image(systemName: saved ? "star.fill" : "star")
                                    .foregroundStyle(saved ? .yellow : .secondary)
                            }
                            .buttonStyle(.borderless)
                        }
                        HStack {
                            Text(word.tagZh).font(.caption2).foregroundStyle(.teal)
                            Spacer()
                            let isLearned = learnedIDs.contains(word.id)
                            Button {
                                learnedIDs = FilmWordLearnedStore.toggle(wordID: word.id)
                            } label: {
                                Label(isLearned ? (ru ? "Выучено" : "已记") : (ru ? "Отметить" : "标为已记"), systemImage: isLearned ? "checkmark.circle.fill" : "circle")
                                    .font(.caption2)
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(isLearned ? .green : .secondary)
                        }
                        .opacity(learnedIDs.contains(word.id) ? 0.55 : 1.0)
                        RussianInteractiveText(text: word.sampleLineRu) { token in
                            MovieClipProgressStore.saveLastClipID(word.id)
                            lastClipID = word.id
                            selectedWord = SelectedResourceWord(token: token, sentence: word.sampleLineRu)
                        }
                        Text(word.sampleLineZh).font(.caption).foregroundStyle(.secondary)
                        let lineFavID = "film:clip:\(word.id)"
                        let isLineSaved = store.contains(id: lineFavID)
                        Button {
                            MovieClipProgressStore.saveLastClipID(word.id)
                            lastClipID = word.id
                            store.upsertFavorite(StudyItem(
                                id: lineFavID,
                                kind: .sentence,
                                russianText: RussianTextProcessor.stripAcuteAccents(from: word.sampleLineRu),
                                stressedText: word.sampleLineRu,
                                chineseMeaning: word.sampleLineZh,
                                contextSentence: word.tagZh,
                                sourceArticleID: "film:\(word.id)",
                                sourceArticleTitle: word.tagZh
                            ))
                            favVersion += 1
                        } label: {
                            Label(
                                isLineSaved ? (ru ? "Фраза сохранена" : "已收藏原声句（含片段标题）") : (ru ? "В избранное (фраза)" : "收藏原声俄语句（带片段标题）"),
                                systemImage: isLineSaved ? "bookmark.fill" : "bookmark"
                            )
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 4)
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Слова из диалогов" : "对白高频词")
        .accessibilityIdentifier("screen.filmWords")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct ResourcePodcastsView: View {
    let ru: Bool
    let api: APIClient
    let store: StudyRepository
    @ObservedObject var session: ResourcesSession

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedWord: SelectedResourceWord?
    @State private var favVersion = 0
    @State private var selectedEpisodeIndex = 0
    @State private var currentLineIndex = 0
    @State private var loopCurrentLine = false
    @State private var didRestorePodcast = false
    @State private var completedEpisodeIDs: Set<String> = Set(PodcastProgressStore.load().completedEpisodeIDs)
    @State private var podcastRate: Float = Float(PodcastSpeedStore.loadRate())
    @State private var loopTask: Task<Void, Never>?

    private func startSentencePlay(line: ResourceBilingualLine) {
        loopTask?.cancel()
        let rate = podcastRate
        if loopCurrentLine {
            loopTask = Task {
                for _ in 0..<20 {
                    if Task.isCancelled { break }
                    _ = speech.speakRussian(line.ru, lineID: line.id, rate: rate, ru: ru)
                    try? await Task.sleep(nanoseconds: 3_600_000_000)
                }
            }
        } else {
            _ = speech.speakRussian(line.ru, lineID: line.id, rate: rate, ru: ru)
        }
    }

    var body: some View {
        List {
            Section {
                OriginalSampleBanner(text: ru ? "Оригинальные мини-аудиотексты Pangyi. Внешние радиопотоки не используются." : "旁译原创示例 · 本机语音逐句播放，支持上一句/下一句/单句循环与收藏，不接入外部广播或播客流。")
            }
            if let episodes = session.dataset?.podcastEpisodes, !episodes.isEmpty {
                let safeEpIdx = min(selectedEpisodeIndex, episodes.count - 1)
                let activeEp = episodes[safeEpIdx]
                let safeLineIdx = min(currentLineIndex, max(0, activeEp.transcript.count - 1))
                if activeEp.transcript.indices.contains(safeLineIdx) {
                    let activeLine = activeEp.transcript[safeLineIdx]
                    Section(ru ? "Построчный плеер (\(safeLineIdx + 1)/\(activeEp.transcript.count))" : "播客稿逐句精听（第 \(safeLineIdx + 1) / \(activeEp.transcript.count) 句）") {
                        Picker(ru ? "Выпуск" : "当前期数", selection: $selectedEpisodeIndex) {
                            ForEach(episodes.indices, id: \.self) { idx in
                                Text(episodes[idx].titleZh).tag(idx)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedEpisodeIndex) { _, _ in
                            loopTask?.cancel()
                            currentLineIndex = 0
                        }

                        VStack(alignment: .leading, spacing: 6) {
                            Text(activeLine.ru).font(.headline)
                            Text(activeLine.zh).font(.subheadline).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)

                        Toggle(ru ? "Повтор текущей фразы" : "单句循环当前句", isOn: $loopCurrentLine)
                            .font(.subheadline)
                            .onChange(of: loopCurrentLine) { _, on in
                                if !on { loopTask?.cancel() }
                            }

                        HStack(spacing: 10) {
                            Button {
                                loopTask?.cancel()
                                if safeLineIdx > 0 {
                                    currentLineIndex = safeLineIdx - 1
                                    PodcastProgressStore.savePosition(episodeID: activeEp.id, lineIndex: currentLineIndex)
                                }
                            } label: {
                                Label(ru ? "Назад" : "上一句", systemImage: "backward.fill").font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .disabled(safeLineIdx == 0)

                            Button {
                                startSentencePlay(line: activeLine)
                            } label: {
                                Label(ru ? "Слушать" : "朗读当前句", systemImage: "play.fill").font(.caption)
                            }
                            .buttonStyle(.borderedProminent)

                            Button {
                                loopTask?.cancel()
                                if safeLineIdx + 1 < activeEp.transcript.count {
                                    currentLineIndex = safeLineIdx + 1
                                    PodcastProgressStore.savePosition(episodeID: activeEp.id, lineIndex: currentLineIndex)
                                    if currentLineIndex == activeEp.transcript.count - 1 {
                                        let snap = PodcastProgressStore.markCompleted(episodeID: activeEp.id)
                                        completedEpisodeIDs = Set(snap.completedEpisodeIDs)
                                    }
                                }
                            } label: {
                                Label(ru ? "Далее" : "下一句", systemImage: "forward.fill").font(.caption)
                            }
                            .buttonStyle(.bordered)
                            .disabled(safeLineIdx + 1 >= activeEp.transcript.count)
                        }

                        let activeFav = StudyItem(
                            id: "sentence:pod:\(activeLine.id)",
                            kind: .sentence,
                            russianText: activeLine.ru,
                            chineseMeaning: activeLine.zh
                        )
                        let activeSaved = store.contains(id: activeFav.id)
                        Button {
                            _ = store.toggleFavorite(activeFav)
                            favVersion += 1
                        } label: {
                            Label(
                                activeSaved ? (ru ? "В избранном" : "已收藏当前句") : (ru ? "Сохранить фразу" : "收藏当前句"),
                                systemImage: activeSaved ? "star.fill" : "star"
                            )
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                ForEach(episodes) { ep in
                    Section(ep.titleZh) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ep.titleRu).font(.headline)
                                Text(ep.durationLabel).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                let allRu = ep.transcript.map(\.ru).joined(separator: " ")
                                _ = speech.speakRussian(allRu, lineID: ep.id, rate: 0.45, ru: ru)
                            } label: {
                                Label(ru ? "Всё" : "连播", systemImage: "play.circle.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        ForEach(ep.transcript) { line in
                            VStack(alignment: .leading, spacing: 6) {
                                RussianInteractiveText(text: line.ru) { token in
                                    selectedWord = SelectedResourceWord(token: token, sentence: line.ru)
                                }
                                Text(line.zh).font(.footnote).foregroundStyle(.secondary)
                                HStack {
                                    Button {
                                        _ = speech.speakRussian(line.ru, lineID: line.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Label(ru ? "Фраза" : "单句朗读", systemImage: "speaker.wave.2").font(.caption)
                                    }
                                    .buttonStyle(.borderless)
                                    Spacer()
                                    let item = StudyItem(id: "sentence:pod:\(line.id)", kind: .sentence, russianText: line.ru, chineseMeaning: line.zh)
                                    let saved = store.contains(id: item.id)
                                    Button {
                                        _ = store.toggleFavorite(item)
                                        favVersion += 1
                                    } label: {
                                        Image(systemName: saved ? "star.fill" : "star")
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .id(favVersion)
        .navigationTitle(ru ? "Мини-подкасты" : "原创听力小段")
        .accessibilityIdentifier("screen.podcasts")
        .onChange(of: podcastRate) { _, newRate in
            PodcastSpeedStore.saveRate(Double(newRate))
        }
        .onAppear {
            let snap = PodcastProgressStore.load()
            completedEpisodeIDs = Set(snap.completedEpisodeIDs)
            if !didRestorePodcast, let eps = session.dataset?.podcastEpisodes, !eps.isEmpty {
                didRestorePodcast = true
                if let epID = snap.lastEpisodeID, let idx = eps.firstIndex(where: { $0.id == epID }) {
                    selectedEpisodeIndex = idx
                    currentLineIndex = min(snap.lastLineIndex, max(0, eps[idx].transcript.count - 1))
                }
            }
        }
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}
