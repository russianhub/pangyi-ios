import AVFoundation
import SwiftUI
import PangyiCore

@MainActor
final class ListeningSession: ObservableObject {
    @Published var selectedDialogueID: String?
    @Published var revealedLineIDs: Set<String> = []
    @Published var speechRate: Float = Float(ListeningSpeedStore.loadRate()) {
        didSet {
            ListeningSpeedStore.saveRate(Double(speechRate))
        }
    }
    @Published var dictationYoPolicy: DictationYoPolicy = .strict
    @Published var wrongDictationItems: [DictationItem] = []
    @Published var customDictationItems: [DictationItem] = []

    init() {}
}

@MainActor
final class BilingualSpeechEngine: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    @Published var isSpeaking = false
    @Published var activeLineID: String?
    @Published var missingVoiceMessage: String?

    private let synthesizer = AVSpeechSynthesizer()
    private var interruptionObserver: NSObjectProtocol?

    override init() {
        super.init()
        synthesizer.delegate = self
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.stop()
            }
        }
    }

    deinit {
        if let observer = interruptionObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    @discardableResult
    func speakRussian(_ text: String, lineID: String? = nil, rate: Float = AVSpeechUtteranceDefaultSpeechRate, ru: Bool) -> Bool {
        let plain = RussianTextProcessor.stripAcuteAccents(from: text)
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else {
            missingVoiceMessage = ru
                ? "Системный русский голос (ru-RU) недоступен на устройстве."
                : "当前设备未安装系统俄语语音（ru-RU），无法合成朗读。"
            return false
        }
        stop()
        missingVoiceMessage = nil
        activeLineID = lineID
        isSpeaking = true
        let utterance = AVSpeechUtterance(string: plain)
        utterance.voice = voice
        utterance.rate = min(max(rate, 0.25), 0.65)
        synthesizer.speak(utterance)
        return true
    }

    @discardableResult
    func speakMixed(_ segments: [MixedSpeechSegment], rate: Float = AVSpeechUtteranceDefaultSpeechRate, ru: Bool) -> Bool {
        guard !segments.isEmpty else { return false }
        stop()
        missingVoiceMessage = nil

        var missingLangs: [String] = []
        var utterances: [AVSpeechUtterance] = []
        for seg in segments {
            let langCode = seg.language.rawValue
            guard let voice = AVSpeechSynthesisVoice(language: langCode) else {
                if !missingLangs.contains(langCode) { missingLangs.append(langCode) }
                continue
            }
            let text = seg.language == .russian ? RussianTextProcessor.stripAcuteAccents(from: seg.text) : seg.text
            let utterance = AVSpeechUtterance(string: text)
            utterance.voice = voice
            utterance.rate = min(max(rate, 0.25), 0.65)
            utterances.append(utterance)
        }

        if !missingLangs.isEmpty {
            missingVoiceMessage = ru
                ? "Отсутствует системный голос: \(missingLangs.joined(separator: ", "))."
                : "缺少系统语音音色：\(missingLangs.joined(separator: "、"))，请在系统设置中下载。"
        }
        guard !utterances.isEmpty else { return false }
        isSpeaking = true
        for utterance in utterances {
            synthesizer.speak(utterance)
        }
        return true
    }

    func stop() {
        synthesizer.stopSpeaking(at: .immediate)
        isSpeaking = false
        activeLineID = nil
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            if !synthesizer.isSpeaking {
                self.isSpeaking = false
                self.activeLineID = nil
            }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.activeLineID = nil
        }
    }
}

// MARK: - 1. listenSample 逐句精听

struct ListeningCourseView: View {
    let api: APIClient
    let ru: Bool
    let store: StudyRepository
    @ObservedObject var session: ListeningSession

    @State private var course: ListeningCourse?
    @State private var failure: LocalizedStringKey?
    @State private var attempt = 0
    @State private var slowSpeed = false
    @State private var repeatCurrent = false
    @State private var selectedWord: SelectedListeningWord?
    @StateObject private var speech = BilingualSpeechEngine()
    @StateObject private var recognizer = OnDeviceSpeechRecognizer()
    @State private var loopingLineID: String?
    @State private var loopTask: Task<Void, Never>?
    @State private var shadowLineID: String?
    @State private var shadowScores: [String: Int] = [:]
    @State private var shadowedLineIDs: Set<String> = SentenceShadowedStore.load()
    @State private var savedLineIDs: Set<String> = []
    @State private var activeLineIndex: Int = SentenceListeningProgressStore.load()?.lineIndex ?? 0
    @State private var quizSnapshot: SentenceListeningQuizSnapshot = SentenceListeningQuizStore.load()
    @State private var wrongLinesOnly = false
    @State private var lineCorrectMap: [String: Bool] = [:]

    private struct SelectedListeningWord: Identifiable {
        let id = UUID()
        let token: RussianTextToken
        let sentence: String
    }

    var body: some View {
        Group {
            if let course {
                dialogueList(course)
            } else if let failure {
                ScrollView {
                    VStack(spacing: 16) {
                        Image(systemName: "headphones").font(.largeTitle)
                        Text(ru ? "Не удалось загрузить диалоги" : "暂时无法加载精听课程").font(.headline)
                        Text(failure).foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            self.failure = nil
                            attempt += 1
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding()
                }
            } else {
                ProgressView("service.loading")
            }
        }
        .navigationTitle(ru ? "По предложениям" : "逐句精听")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.listenSample")
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.sentence,
                api: api,
                studyRepository: store,
                onSpeak: { speech.speakRussian($0, ru: ru) }
            )
        }
        .onDisappear { loopTask?.cancel(); loopTask = nil; loopingLineID = nil; recognizer.stop(); speech.stop() }
        .task(id: attempt) {
            guard course == nil, failure == nil else { return }
            do {
                let loaded = try await api.listening()
                try Task.checkCancellation()
                course = loaded
                if session.selectedDialogueID == nil {
                    if let savedPos = SentenceListeningProgressStore.load(),
                       loaded.dialogues.contains(where: { $0.id == savedPos.dialogueID }) {
                        session.selectedDialogueID = savedPos.dialogueID
                        activeLineIndex = savedPos.lineIndex
                    } else {
                        session.selectedDialogueID = loaded.dialogues.first?.id
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                switch error as? ServiceError {
                case .timeout: failure = "service.timeout"
                case .offline: failure = "service.offline"
                case .unconfigured: failure = "service.unconfigured"
                default: failure = "service.unavailable"
                }
            }
        }
    }

    private func dialogueList(_ course: ListeningCourse) -> some View {
        let activeDialogue = course.dialogues.first { $0.id == session.selectedDialogueID } ?? course.dialogues.first
        return List {
            Section {
                Label(
                    ru ? "Синтезированная системная речь iOS · Нажмите слово для поиска" : "系统合成语音朗读 · 支持慢速/常速/复读与句内点词",
                    systemImage: "waveform"
                )
                .font(.footnote)
                .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(course.dialogues) { dlg in
                            let selected = dlg.id == activeDialogue?.id
                            Button {
                                speech.stop()
                                session.selectedDialogueID = dlg.id
                                activeLineIndex = 0
                                wrongLinesOnly = false
                                lineCorrectMap = [:]
                                SentenceListeningProgressStore.save(dialogueID: dlg.id, lineIndex: 0)
                            } label: {
                                Text("\(dlg.level) · \(ru ? dlg.titleRu : dlg.titleZh)")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(selected ? Color("PangyiAccent") : Color(.tertiarySystemGroupedBackground)))
                                    .foregroundStyle(selected ? .white : .primary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("listening.dialogue.\(dlg.id)")
                        }
                    }
                    .padding(.vertical, 4)
                }

                HStack(spacing: 12) {
                    Toggle(ru ? "Медленно" : "慢速", isOn: $slowSpeed)
                        .accessibilityIdentifier("listening.slowToggle")
                    Toggle(ru ? "Повтор" : "重复", isOn: $repeatCurrent)
                }
                .font(.footnote)

                if let msg = speech.missingVoiceMessage {
                    Text(msg).font(.footnote).foregroundStyle(.orange)
                }
            }

            if let dlg = activeDialogue {
                let savedWrongIDs = quizSnapshot.wrongLineIDsByDialogueID[dlg.id] ?? []
                let lastQuizScore = quizSnapshot.scoresByDialogueID[dlg.id]
                let displayLines: [ListeningLine] = {
                    if wrongLinesOnly && !savedWrongIDs.isEmpty {
                        let wrongSet = Set(savedWrongIDs)
                        let sub = dlg.lines.filter { wrongSet.contains($0.id) }
                        if !sub.isEmpty { return sub }
                    }
                    return dlg.lines
                }()
                Section(ru ? "Самопроверка диалога" : "逐句听读小测（独立存储）") {
                    HStack {
                        Text(
                            lastQuizScore != nil
                                ? (ru ? "Последний счёт: \(lastQuizScore!)%" : "上次小测得分：\(lastQuizScore!) 分")
                                : (ru ? "Отметьте сложные фразы и сохраните счёт" : "听读后可勾选听错句并保存本段小测得分")
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        Spacer()
                        Button(ru ? "Сохранить счёт" : "完成本段小测") {
                            let total = max(1, dlg.lines.count)
                            let wrongIDs = dlg.lines.filter { lineCorrectMap[$0.id] == false }.map(\.id)
                            let pct = Int((Double(total - wrongIDs.count) / Double(total) * 100.0).rounded())
                            SentenceListeningQuizStore.saveResult(dialogueID: dlg.id, score: pct, wrongLineIDs: wrongIDs)
                            quizSnapshot = SentenceListeningQuizStore.load()
                        }
                        .buttonStyle(.bordered)
                        .font(.caption)
                    }
                    if !savedWrongIDs.isEmpty {
                        Toggle(
                            ru ? "Только прошлые ошибки (\(savedWrongIDs.count))" : "只重听上次答错的句子（\(savedWrongIDs.count) 句）",
                            isOn: $wrongLinesOnly
                        )
                        .font(.caption)
                        .tint(.orange)
                    }
                }
                ForEach(displayLines) { line in
                    let isPlayingLine = speech.activeLineID == line.id && speech.isSpeaking
                    let isRevealed = session.revealedLineIDs.contains(line.id)
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(ru ? line.speakerRu : line.speakerZh)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color("PangyiAccent"))
                                Spacer()
                                if isPlayingLine {
                                    Label(ru ? "Идёт озвучка" : "正在朗读", systemImage: "speaker.wave.3.fill")
                                        .font(.caption2.weight(.semibold))
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                            }

                            RussianInteractiveText(text: line.stressedRu) { token in
                                speech.stop()
                                selectedWord = SelectedListeningWord(token: token, sentence: line.ruText)
                            }

                            if isRevealed {
                                Text(line.zhText)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }

                            if shadowLineID == line.id, !recognizer.transcript.isEmpty {
                                Text((ru ? "Распознано: " : "本机跟读识别：") + recognizer.transcript)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            if let score = shadowScores[line.id] {
                                Text(ru ? "Совпадение: \(score)/100" : "跟读对照评分：\(score) / 100")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(score >= 70 ? .green : .orange)
                            }
                            if shadowLineID == line.id, let err = recognizer.statusError {
                                Text(err).font(.caption).foregroundStyle(.orange)
                            }

                            HStack(spacing: 10) {
                                let isLoopingThis = loopingLineID == line.id
                                Button {
                                    if let idx = dlg.lines.firstIndex(where: { $0.id == line.id }) {
                                        activeLineIndex = idx
                                        SentenceListeningProgressStore.save(dialogueID: dlg.id, lineIndex: idx)
                                    }
                                    if isPlayingLine || isLoopingThis {
                                        loopTask?.cancel()
                                        loopTask = nil
                                        loopingLineID = nil
                                        speech.stop()
                                    } else if repeatCurrent {
                                        loopTask?.cancel()
                                        loopingLineID = line.id
                                        let rate: Float = slowSpeed ? 0.36 : 0.50
                                        loopTask = Task {
                                            while !Task.isCancelled && loopingLineID == line.id {
                                                _ = speech.speakRussian(line.ruText, lineID: line.id, rate: rate, ru: ru)
                                                try? await Task.sleep(nanoseconds: 3_500_000_000)
                                            }
                                        }
                                    } else {
                                        let rate: Float = slowSpeed ? 0.36 : 0.50
                                        _ = speech.speakRussian(line.ruText, lineID: line.id, rate: rate, ru: ru)
                                    }
                                } label: {
                                    Label(
                                        (isPlayingLine || isLoopingThis) ? (ru ? "Стоп" : "停止") : (repeatCurrent ? (ru ? "Цикл" : "循环") : (ru ? "Слушать" : "朗读")),
                                        systemImage: (isPlayingLine || isLoopingThis) ? "stop.fill" : (repeatCurrent ? "repeat" : "play.fill")
                                    )
                                }
                                .accessibilityIdentifier("listening.play.\(line.id)")

                                Button {
                                    if recognizer.isRecording && shadowLineID == line.id {
                                        recognizer.stop()
                                        let eval = PronunciationScorer.evaluate(recognized: recognizer.transcript, target: line.ruText)
                                        shadowedLineIDs = SentenceShadowedStore.markShadowed(lineID: line.id)
                                        shadowScores[line.id] = eval.score
                                    } else {
                                        speech.stop()
                                        shadowLineID = line.id
                                        recognizer.start(localeIdentifier: "ru-RU", ru: ru)
                                    }
                                } label: {
                                    Label(
                                        (recognizer.isRecording && shadowLineID == line.id) ? (ru ? "Оценить" : "停并对照") : (ru ? "Повтор" : "跟读"),
                                        systemImage: (recognizer.isRecording && shadowLineID == line.id) ? "stop.circle.fill" : "mic"
                                    )
                                }

                                let favID = "listen:\(line.id)"
                                let isSaved = savedLineIDs.contains(line.id) || store.contains(id: favID)
                                Button {
                                    let item = StudyItem(
                                        id: favID,
                                        kind: .sentence,
                                        russianText: RussianTextProcessor.stripAcuteAccents(from: line.ruText),
                                        stressedText: line.stressedRu,
                                        lemma: nil,
                                        chineseMeaning: line.zhText,
                                        contextSentence: line.stressedRu
                                    )
                                    store.upsertFavorite(item)
                                    savedLineIDs.insert(line.id)
                                } label: {
                                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                                }

                                Spacer()

                                Button {
                                    if isRevealed {
                                        session.revealedLineIDs.remove(line.id)
                                    } else {
                                        session.revealedLineIDs.insert(line.id)
                                    }
                                } label: {
                                    Text(isRevealed ? (ru ? "Скрыть" : "隐译") : (ru ? "Перевод" : "译文"))
                                }
                            }
                            .font(.footnote.weight(.semibold))
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
    }
}

// MARK: - 2. playlist 循环听词

struct WordPlaylistView: View {
    let ru: Bool
    let store: StudyRepository
    var api: APIClient? = nil

    @State private var queue = WordPlaylistQueue(items: [])
    @State private var isPlaying = false
    @State private var singleLoop = false
    @State private var speechRate: Float = Float(ListeningSpeedStore.loadRate())
    @State private var timerMinutes = LoopWordTimerStore.loadMinutes()
    @State private var playbackTask: Task<Void, Never>?
    @StateObject private var speech = BilingualSpeechEngine()

    var body: some View {
        List {
            Section {
                Text(ru ? "Источник: избранные слова и текущий словарь (локальная озвучка, без загрузки на сервер)" : "词源：本机收藏与当前词书（仅本机合成语音，不上传数据）")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                if queue.items.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Список слов пуст" : "当前循环词表为空").font(.headline)
                        Text(ru ? "Добавьте слова в избранное в словаре или загрузите демонстрационный набор." : "请先在词典/阅读中收藏单词，或点击下方加载基础词组恢复练习。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Button(ru ? "Загрузить базовые слова" : "加载基础词组") {
                            queue = WordPlaylistQueue(items: [
                                PlaylistWordItem(id: "base-1", russian: "книга", stressed: "кни\u{0301}га", meaningZh: "书"),
                                PlaylistWordItem(id: "base-2", russian: "окно", stressed: "окно\u{0301}", meaningZh: "窗户"),
                                PlaylistWordItem(id: "base-3", russian: "говорить", stressed: "говори\u{0301}ть", meaningZh: "说话")
                            ])
                        }
                        .accessibilityIdentifier("playlist.loadStarter")
                    }
                    .padding(.vertical, 6)
                } else if let current = queue.currentItem {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(current.stressed ?? current.russian).font(.title2.bold())
                        Text(current.meaningZh).font(.subheadline).foregroundStyle(.secondary)
                        HStack(spacing: 18) {
                            Button {
                                _ = queue.previous()
                                if isPlaying { speakCurrent() }
                            } label: {
                                Image(systemName: "backward.fill")
                            }
                            Button {
                                isPlaying ? stopPlayback() : startPlayback()
                            } label: {
                                Label(isPlaying ? (ru ? "Пауза" : "暂停") : (ru ? "Играть" : "播放"), systemImage: isPlaying ? "pause.fill" : "play.fill")
                            }
                            .accessibilityIdentifier("playlist.toggle")
                            Button {
                                _ = queue.next()
                                if isPlaying { speakCurrent() }
                            } label: {
                                Image(systemName: "forward.fill")
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 6)
                }
            }

            Section(ru ? "Настройки воспроизведения" : "播放设置") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(ru ? "Скорость: \(String(format: "%.2f", speechRate))" : "语速：\(String(format: "%.2f", speechRate))")
                        .font(.subheadline)
                    Slider(value: $speechRate, in: 0.30...0.60)
                        .onChange(of: speechRate) { _, newVal in
                            ListeningSpeedStore.saveRate(Double(newVal))
                        }
                }
                Toggle(ru ? "Повтор одного слова" : "单曲循环", isOn: $singleLoop)
                    .accessibilityIdentifier("playlist.singleLoop")
                Toggle(ru ? "Повтор по кругу" : "列表循环", isOn: $queue.isLooping)
                    .onChange(of: queue.isLooping) { _, looping in
                        LoopWordProgressStore.save(lastWordID: queue.currentItem?.id, isLooping: looping)
                    }
                Toggle(ru ? "Случайный порядок" : "随机顺序", isOn: $queue.isShuffled)
                Stepper(
                    ru ? "Интервал: \(String(format: "%.1f", queue.intervalSeconds)) с" : "间隔：\(String(format: "%.1f", queue.intervalSeconds)) 秒",
                    value: $queue.intervalSeconds,
                    in: 0.5...5.0,
                    step: 0.5
                )
                Picker(ru ? "Таймер сна" : "定时停止", selection: $timerMinutes) {
                    Text(ru ? "Без таймера" : "不定时").tag(0)
                    Text(ru ? "5 мин" : "5 分钟").tag(5)
                    Text(ru ? "15 мин" : "15 分钟").tag(15)
                }
            }

            if let msg = speech.missingVoiceMessage {
                Section { Text(msg).font(.footnote).foregroundStyle(.orange) }
            }
        }
        .navigationTitle(ru ? "Слова на повторе" : "循环听词")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.playlist")
        .onChange(of: timerMinutes) { _, mins in
            LoopWordTimerStore.saveMinutes(mins)
        }
        .onChange(of: queue.currentIndex) { _, _ in
            LoopWordProgressStore.save(lastWordID: queue.currentItem?.id, isLooping: queue.isLooping)
        }
        .task {
            await loadQueueItems()
        }
        .onDisappear { stopPlayback() }
    }

    private func loadQueueItems() async {
        var combined: [PlaylistWordItem] = []
        var seen = Set<String>()
        for item in store.allItems() where item.kind == .word {
            let key = RussianTextProcessor.stripAcuteAccents(from: item.russianText).lowercased()
            if seen.insert(key).inserted {
                combined.append(PlaylistWordItem(id: item.id, russian: item.russianText, stressed: item.stressedText, meaningZh: item.chineseMeaning))
            }
        }
        if let api, let books = try? await api.wordBooks() {
            for book in books {
                for w in book.words {
                    let key = RussianTextProcessor.stripAcuteAccents(from: w.lemma).lowercased()
                    if seen.insert(key).inserted {
                        combined.append(PlaylistWordItem(id: "wb-\(w.id)", russian: w.lemma, stressed: w.stressed, meaningZh: w.meaningZh))
                    }
                }
            }
        }
        if !combined.isEmpty {
            queue = WordPlaylistQueue(items: combined)
        }
    }

    private func speakCurrent() {
        guard let item = queue.currentItem else { return }
        let segments = MixedSpeechSegmenter.segment("\(item.russian) \(item.meaningZh)")
        _ = speech.speakMixed(segments, rate: speechRate, ru: ru)
    }

    private func startPlayback() {
        guard !queue.items.isEmpty else { return }
        stopPlayback()
        isPlaying = true
        let deadline = timerMinutes > 0 ? Date().addingTimeInterval(Double(timerMinutes * 60)) : nil
        playbackTask = Task {
            while !Task.isCancelled && isPlaying {
                if let deadline, Date() >= deadline {
                    stopPlayback()
                    break
                }
                speakCurrent()
                try? await Task.sleep(nanoseconds: UInt64((queue.intervalSeconds + 2.2) * 1_000_000_000))
                guard !Task.isCancelled && isPlaying else { break }
                if !singleLoop {
                    if queue.next() == nil {
                        stopPlayback()
                        break
                    }
                }
            }
        }
    }

    private func stopPlayback() {
        isPlaying = false
        playbackTask?.cancel()
        playbackTask = nil
        speech.stop()
    }
}

// MARK: - 3. dictation 单词与整句听写

struct DictationPracticeView: View {
    let ru: Bool
    @ObservedObject var session: ListeningSession
    var api: APIClient? = nil

    @State private var selectedMode: DictationItem.Mode = .word
    @State private var wordItems: [DictationItem] = [
        DictationItem(id: "dic-1", mode: .word, russianTarget: "зелёный", hintZh: "绿色的", hintRu: "цвет травы"),
        DictationItem(id: "dic-2", mode: .word, russianTarget: "ёлка", hintZh: "冷杉树 / 圣诞树", hintRu: "хвойное дерево")
    ]
    @State private var sentenceItems: [DictationItem] = [
        DictationItem(id: "dic-3", mode: .sentence, russianTarget: "Мне нужно записаться к врачу.", hintZh: "我需要预约看医生。", hintRu: "Фраза о визите в поликлинику"),
        DictationItem(id: "dic-4", mode: .sentence, russianTarget: "Всё будет готово через десять минут.", hintZh: "十分钟后全部上齐。", hintRu: "Фраза официанта в кафе")
    ]
    @State private var activeItems: [DictationItem] = []
    @State private var index = 0
    @State private var input = ""
    @State private var evaluation: DictationEvaluation?
    @State private var wrongItems: [DictationItem] = []
    @State private var savedWrongIDs: [String] = DictationMistakesStore.load()
    @StateObject private var speech = BilingualSpeechEngine()

    private var allKnownItems: [DictationItem] {
        wordItems + session.customDictationItems + sentenceItems
    }

    private var savedWrongItems: [DictationItem] {
        let byID = Dictionary(allKnownItems.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return savedWrongIDs.compactMap { byID[$0] }
    }

    private var displayItems: [DictationItem] {
        if !activeItems.isEmpty { return activeItems }
        return selectedMode == .word ? wordItems : (session.customDictationItems + sentenceItems)
    }

    private var currentItem: DictationItem? {
        displayItems.indices.contains(index) ? displayItems[index] : nil
    }

    var body: some View {
        List {
            Section {
                Picker(ru ? "Режим диктанта" : "听写档位", selection: $selectedMode) {
                    Text(ru ? "Слова" : "单词听写").tag(DictationItem.Mode.word)
                    Text(ru ? "Предложения" : "整句听写").tag(DictationItem.Mode.sentence)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("dictation.mode")
                .onChange(of: selectedMode) { _, _ in
                    activeItems = []
                    wrongItems = []
                    index = 0
                    input = ""
                    evaluation = nil
                }

                Picker(ru ? "Правило для «ё / е»" : "ё / е 判定规则", selection: $session.dictationYoPolicy) {
                    Text(ru ? "Строго (ё ≠ е)" : "严格区分 ё / е").tag(DictationYoPolicy.strict)
                    Text(ru ? "Мягко (ё = е)" : "宽松（允许 е 替 ё）").tag(DictationYoPolicy.lenient)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("dictation.yoPolicy")

                if !savedWrongItems.isEmpty {
                    Button {
                        activeItems = savedWrongItems
                        wrongItems = []
                        index = 0
                        input = ""
                        evaluation = nil
                    } label: {
                        Label(
                            ru ? "Только прошлые ошибки (\(savedWrongItems.count))" : "只练上次错的（\(savedWrongItems.count) 题）",
                            systemImage: "arrow.counterclockwise.circle.fill"
                        )
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .accessibilityIdentifier("dictation.practiceSavedWrong")
                } else {
                    Text(ru ? "Ошибок пока нет — сначала пройдите один раунд диктанта." : "还没有错题，可以先听写一轮")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let item = currentItem {
                Section {
                    HStack {
                        Text(ru ? "Задание \(index + 1) / \(displayItems.count)" : "第 \(index + 1) / \(displayItems.count) 题")
                            .font(.subheadline.bold())
                        Spacer()
                        HStack(spacing: 10) {
                            Button {
                                _ = speech.speakRussian(item.russianTarget, rate: 0.34, ru: ru)
                                #if canImport(UIKit)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                                #endif
                            } label: {
                                Text("0.7×")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                _ = speech.speakRussian(item.russianTarget, rate: 0.44, ru: ru)
                                #if canImport(UIKit)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                                #endif
                            } label: {
                                Label(ru ? "Прослушать" : "播放 / 重播", systemImage: "speaker.wave.2.fill")
                            }
                            .accessibilityIdentifier("dictation.play")
                        }
                    }

                    Text(ru ? item.hintRu : item.hintZh)
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    TextField(ru ? "Введите услышанное по-русски" : "输入听到的俄语（提交前不显示答案）", text: $input, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(evaluation != nil)
                        .accessibilityIdentifier("dictation.input")

                    if evaluation == nil {
                        HStack(spacing: 8) {
                            Text(ru ? "Быстрые:" : "快捷字母：")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            ForEach(["ё", "й", "ь", "ъ", "щ"], id: \.self) { ch in
                                Button(ch) {
                                    input.append(ch)
                                    #if canImport(UIKit)
                                    if AppPreferencesStore.load().hapticsEnabled {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    }
                                    #endif
                                }
                                .font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .buttonStyle(.plain)
                            }
                        }

                        Button(ru ? "Проверить" : "提交听写") {
                            let eval = DictationEvaluator.evaluate(
                                expected: item.russianTarget,
                                actual: input,
                                yoPolicy: session.dictationYoPolicy
                            )
                            evaluation = eval
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UINotificationFeedbackGenerator().notificationOccurred(eval.isCorrect ? .success : .warning)
                            }
                            #endif
                            if eval.isCorrect {
                                savedWrongIDs = DictationMistakesStore.remove(itemID: item.id)
                            } else {
                                savedWrongIDs = DictationMistakesStore.recordWrong(itemID: item.id)
                                if !wrongItems.contains(where: { $0.id == item.id }) {
                                    wrongItems.append(item)
                                }
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("dictation.submit")
                    }
                }

                if let eval = evaluation {
                    Section(ru ? "Результат и разбор" : "批改与逐字差异") {
                        Label(
                            eval.isCorrect ? (ru ? "Отлично, всё верно!" : "听写完全正确！") : (ru ? "Есть расхождения" : "存在拼写差异"),
                            systemImage: eval.isCorrect ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                        )
                        .foregroundStyle(eval.isCorrect ? .green : .orange)

                        Text((ru ? "Эталон: " : "参考答案：") + item.russianTarget)
                            .font(.subheadline.weight(.semibold))

                        HStack(spacing: 2) {
                            ForEach(eval.diff) { span in
                                Text(span.text)
                                    .font(.body.monospaced())
                                    .foregroundStyle(
                                        span.kind == .match ? Color.primary :
                                            (span.kind == .missing ? Color.green : Color.red)
                                    )
                                    .underline(span.kind == .missing)
                                    .strikethrough(span.kind == .extra)
                            }
                        }

                        HStack(spacing: 12) {
                            if !eval.isCorrect {
                                Button {
                                    _ = speech.speakRussian(item.russianTarget, rate: 0.40, ru: ru)
                                } label: {
                                    Label(ru ? "Послушать ещё раз" : "重听本句", systemImage: "arrow.counterclockwise")
                                }
                                .buttonStyle(.bordered)
                            }

                            Button(index + 1 < displayItems.count ? (ru ? "Следующее" : "下一题") : (ru ? "Завершить" : "完成本轮")) {
                                if index + 1 < displayItems.count {
                                    index += 1
                                } else {
                                    index = displayItems.count
                                }
                                input = ""
                                evaluation = nil
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("dictation.next")
                        }
                    }
                }
            } else {
                Section {
                    Text(ru ? "Диктант завершён! Ошибок: \(wrongItems.count)" : "本轮听写完成！错题数：\(wrongItems.count)")
                        .font(.headline)
                    if !wrongItems.isEmpty {
                        Button(ru ? "Повторить ошибки" : "重听错题（\(wrongItems.count) 题）") {
                            activeItems = wrongItems
                            wrongItems = []
                            index = 0
                            input = ""
                            evaluation = nil
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button(ru ? "Начать заново" : "再练一轮") {
                            activeItems = []
                            index = 0
                            input = ""
                            evaluation = nil
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Диктант" : "单词与整句听写")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.dictation")
        .onAppear {
            savedWrongIDs = DictationMistakesStore.load()
        }
        .task {
            await loadMaterials()
        }
        .onDisappear { speech.stop() }
    }

    private func loadMaterials() async {
        guard let api else { return }
        if let books = try? await api.wordBooks() {
            let loadedWords = books.flatMap(\.words).prefix(12).map { w in
                DictationItem(id: "wb-\(w.id)", mode: .word, russianTarget: w.lemma, hintZh: w.meaningZh, hintRu: w.stressed)
            }
            if !loadedWords.isEmpty {
                wordItems = loadedWords
            }
        }
        if let course = try? await api.listening() {
            let loadedSentences = course.dialogues.flatMap(\.lines).prefix(12).map { line in
                DictationItem(id: "ls-\(line.id)", mode: .sentence, russianTarget: line.ruText, hintZh: line.zhText, hintRu: line.speakerRu)
            }
            if !loadedSentences.isEmpty {
                sentenceItems = loadedSentences
            }
        }
    }
}

// MARK: - 4. mixedSpeech 中俄混合朗读

struct MixedSpeechView: View {
    let ru: Bool
    var store: StudyRepository? = nil

    @State private var text = "今天学 2 个词：за́мок（城堡）和 замо́к（门锁）。"
    @State private var rate: Float = Float(MixedSpeechSpeedStore.loadRate())
    @State private var savedNotice = false
    @StateObject private var speech = BilingualSpeechEngine()

    private var segments: [MixedSpeechSegment] {
        MixedSpeechSegmenter.segment(text)
    }

    var body: some View {
        List {
            Section {
                TextField(ru ? "Введите текст на русском и китайском" : "输入中俄混排文本（仅本地系统语音朗读，不上传）", text: $text, axis: .vertical)
                    .lineLimit(3...6)
                    .accessibilityIdentifier("mixedSpeech.input")

                Slider(value: $rate, in: 0.30...0.60) {
                    Text(ru ? "Скорость" : "语速")
                }
                HStack {
                    Button {
                        _ = speech.speakMixed(segments, rate: rate, ru: ru)
                    } label: {
                        Label(ru ? "Озвучить по порядку" : "按序混合朗读", systemImage: "play.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(segments.isEmpty)
                    .accessibilityIdentifier("mixedSpeech.play")

                    if speech.isSpeaking {
                        Button(ru ? "Стоп" : "停止") {
                            speech.stop()
                        }
                        .buttonStyle(.bordered)
                    }

                    if let store {
                        Button {
                            let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !clean.isEmpty else { return }
                            let ruPart = segments.filter { $0.language == .russian }.map(\.text).joined(separator: " ")
                            let zhPart = segments.filter { $0.language == .chinese }.map(\.text).joined(separator: " ")
                            let item = StudyItem(
                                id: "mixed:\(RussianTextProcessor.stableIDHash(for: clean))",
                                kind: .sentence,
                                russianText: RussianTextProcessor.stripAcuteAccents(from: ruPart.isEmpty ? clean : ruPart),
                                stressedText: ruPart.isEmpty ? clean : ruPart,
                                lemma: nil,
                                chineseMeaning: zhPart.isEmpty ? clean : zhPart,
                                contextSentence: clean
                            )
                            store.upsertFavorite(item)
                            savedNotice = true
                        } label: {
                            Label(savedNotice ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏整句"), systemImage: savedNotice ? "bookmark.fill" : "bookmark")
                        }
                        .buttonStyle(.bordered)
                        .disabled(segments.isEmpty)
                        .accessibilityIdentifier("mixedSpeech.save")
                    }
                }

                Text(ru ? "Озвучка выполняется локально через iOS AVSpeechSynthesizer и никуда не отправляется." : "仅使用本机系统语音分段朗读，绝不把朗读文本发送给任何外部服务。")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if let msg = speech.missingVoiceMessage {
                    Text(msg).font(.footnote).foregroundStyle(.orange)
                }
            }

            Section(ru ? "Распознанные фрагменты (\(segments.count))" : "自动分段预览（\(segments.count) 段）") {
                ForEach(segments) { seg in
                    HStack {
                        Text(seg.language == .russian ? "RU" : "ZH")
                            .font(.caption2.bold())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color("PangyiAccent").opacity(0.15)))
                        Text(seg.text)
                            .font(.subheadline)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Смешанная озвучка" : "中俄混合朗读")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.mixedSpeech")
        .onChange(of: text) { _, _ in savedNotice = false }
        .onChange(of: rate) { _, newRate in MixedSpeechSpeedStore.saveRate(Double(newRate)) }
        .onDisappear { speech.stop() }
    }
}
