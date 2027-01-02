import SwiftUI
import UIKit
import AVFoundation
import Speech
import PangyiCore

// MARK: - Session State

@MainActor
final class SpeakingSession: ObservableObject {
    @Published var course: SpeakingCourse?
    @Published var isLoading = false
    @Published var loadError: ServiceError?
    @Published var completedTurnIDs: [String: Set<String>] = [:]
    @Published var rehearsalEntries: [RehearsalSubtitleEntry] = SimultaneousHistoryStore.load()

    private var loadTask: Task<Void, Never>?

    func loadIfNeeded(using api: APIClient) {
        guard course == nil, !isLoading else { return }
        reload(using: api)
    }

    func reload(using api: APIClient) {
        loadTask?.cancel()
        isLoading = true
        loadError = nil
        loadTask = Task { [weak self] in
            defer { self?.isLoading = false }
            do {
                let loaded = try await api.speaking()
                guard !Task.isCancelled else { return }
                self?.course = loaded
            } catch is CancellationError {
                return
            } catch let err as ServiceError {
                self?.loadError = err
            } catch {
                self?.loadError = .unavailable
            }
        }
    }

    func cancelLoad() {
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
    }

    func markTurnCompleted(scenarioID: String, turnID: String) {
        completedTurnIDs[scenarioID, default: []].insert(turnID)
    }

    func resetScenario(_ scenarioID: String) {
        completedTurnIDs[scenarioID] = []
    }
}

// MARK: - Strictly On-Device Speech Recognizer (Audio Never Leaves Device)

@MainActor
final class OnDeviceSpeechRecognizer: ObservableObject {
    @Published var transcript: String = ""
    @Published var isRecording: Bool = false
    @Published var statusError: String?

    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var interruptionObserver: NSObjectProtocol?

    init() {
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

    func start(localeIdentifier: String, ru: Bool) {
        stop()
        statusError = nil
        transcript = ""

        Task { [weak self] in
            guard let self else { return }

            let speechAuth = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { status in
                    continuation.resume(returning: status)
                }
            }
            guard speechAuth == .authorized else {
                self.statusError = ru
                    ? "Нет разрешения на распознавание речи. Включите доступ в настройках iOS."
                    : "未获得语音识别权限，请在系统设置中开启语音识别授权。"
                return
            }

            let micAllowed = await AVAudioApplication.requestRecordPermission()
            guard micAllowed else {
                self.statusError = ru
                    ? "Нет доступа к микрофону. Запись остаётся только на устройстве."
                    : "未获得麦克风权限。本机录音仅用于离线识别，绝不上传服务器。"
                return
            }

            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeIdentifier)),
                  recognizer.isAvailable else {
                self.statusError = ru
                    ? "Распознаватель речи для этого языка недоступен. Сетевое распознавание запрещено."
                    : "当前语言的本机语音识别不可用（已禁止改走网络识别）。"
                return
            }

            guard recognizer.supportsOnDeviceRecognition else {
                self.statusError = ru
                    ? "Локальное распознавание на устройстве недоступно для этого языка; отправка аудио в сеть запрещена."
                    : "当前设备不支持该语言的本机离线语音识别，已明确禁止改走网络识别。请在系统设置下载离线语音包后重试。"
                return
            }

            do {
                let session = AVAudioSession.sharedInstance()
                try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
                try session.setActive(true, options: .notifyOthersOnDeactivation)

                let request = SFSpeechAudioBufferRecognitionRequest()
                // 硬性约束：强制仅使用本机离线识别，录音绝不离开手机
                request.requiresOnDeviceRecognition = true
                request.shouldReportPartialResults = true
                self.recognitionRequest = request

                let inputNode = audioEngine.inputNode
                let format = inputNode.outputFormat(forBus: 0)
                inputNode.removeTap(onBus: 0)
                inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
                    request?.append(buffer)
                }

                audioEngine.prepare()
                try audioEngine.start()
                self.isRecording = true

                self.recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                    Task { @MainActor in
                        guard let self else { return }
                        if let result {
                            self.transcript = result.bestTranscription.formattedString
                            if result.isFinal {
                                self.stop()
                            }
                        }
                        if error != nil, self.isRecording {
                            self.stop()
                        }
                    }
                }
            } catch {
                self.stop()
                self.statusError = ru
                    ? "Не удалось запустить локальную запись на устройстве."
                    : "无法启动本机麦克风录音，请稍后重试。"
            }
        }
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}

// MARK: - 1. scenario (情景口语)

struct SpeakingScenarioView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: SpeakingSession
    var store: StudyRepository? = nil

    @State private var lastScenarioID: String? = SpeakingScenarioStore.loadLastScenarioID()
    @State private var scenarioScores: [String: Int] = SpeakingScenarioScoreStore.loadAll()

    var body: some View {
        List {
            Section {
                NavigationLink {
                    OfflineSpeakingRoleplayHubView(ru: ru, store: store)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "mic.badge.plus")
                            .font(.title2.bold())
                            .foregroundStyle(.white)
                            .frame(width: 46, height: 46)
                            .background(
                                LinearGradient(colors: [.mint, .teal], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(ru ? "Ролевые диалоги и теневой повтор" : "情景口语跟读与角色扮演")
                                    .font(.headline)
                                Text(ru ? "6 тем" : "6 场景")
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.teal.opacity(0.16), in: Capsule())
                                    .foregroundStyle(.teal)
                            }
                            Text(ru ? "Аэропорт, метро, кафе, отель, вуз · озвучка · самооценка" : "机场/地铁/餐厅/酒店/大学/购物 · 离线示范 · 角色扮演跟读自评")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .accessibilityIdentifier("speaking.offlineRoleplayHub")
            }

            Section {
                Label {
                    Text(ru ? "Выберите ситуацию: прослушайте реплику собеседника и выберите единственный верный ответ из трёх." : "选择生活场景：听懂对方俄语提问后，从 3 个答句中选出唯一恰当的回应，并查看解析。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }

            if session.isLoading && session.course == nil {
                Section {
                    HStack {
                        ProgressView()
                        Text(ru ? "Загружаем сценарии…" : "正在加载情景口语课程…")
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(ru ? "Отмена" : "取消") { session.cancelLoad() }
                            .buttonStyle(.bordered)
                    }
                }
            } else if session.loadError != nil && session.course == nil {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Не удалось загрузить сценарии." : "未能加载情景口语数据，请检查网络后重试。")
                            .foregroundStyle(.secondary)
                        Button(ru ? "Повторить" : "重新加载") {
                            session.reload(using: api)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            } else if let scenarios = session.course?.scenarios {
                if let lastID = lastScenarioID,
                   let lastScenario = scenarios.first(where: { $0.id == lastID }) {
                    Section(ru ? "Последний сценарий" : "继续上次场景") {
                        NavigationLink {
                            ScenarioDialoguePracticeView(scenario: lastScenario, ru: ru, session: session, store: store)
                        } label: {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundStyle(Color("PangyiAccent"))
                                Text(lastScenario.title(ru: ru))
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                    }
                }
                Section(ru ? "Сценарии (\(scenarios.count))" : "情景列表（\(scenarios.count) 个）") {
                    ForEach(scenarios) { scenario in
                        let done = session.completedTurnIDs[scenario.id]?.count ?? 0
                        let lastScore = scenarioScores[scenario.id]
                        NavigationLink {
                            ScenarioDialoguePracticeView(scenario: scenario, ru: ru, session: session, store: store)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(scenario.level)
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                        .foregroundStyle(Color("PangyiAccent"))
                                    Text("\(scenario.turns.count) \(ru ? "реплик" : "轮对话")")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if done > 0 {
                                        Text(lastScore != nil ? "\(done)/\(scenario.turns.count) · \(lastScore!)分" : "\(done)/\(scenario.turns.count)")
                                            .font(.caption.monospacedDigit())
                                            .foregroundStyle(.green)
                                    }
                                }
                                Text(scenario.title(ru: ru)).font(.headline)
                                Text(scenario.summary(ru: ru))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                        .accessibilityIdentifier("speaking.scenario.\(scenario.id)")
                    }
                }
            }
        }
        .navigationTitle(ru ? "Разговорные ситуации" : "情景口语")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.scenario")
        .onAppear {
            lastScenarioID = SpeakingScenarioStore.loadLastScenarioID()
            scenarioScores = SpeakingScenarioScoreStore.loadAll()
            session.loadIfNeeded(using: api)
        }
    }
}

private struct ScenarioDialoguePracticeView: View {
    let scenario: SpeakingScenario
    let ru: Bool
    @ObservedObject var session: SpeakingSession
    var store: StudyRepository? = nil

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var currentIndex = 0
    @State private var selectedOptionID: String?
    @State private var showStressed = true
    @State private var showTranslation = true
    @State private var speechAlert = false
    @State private var savedPartnerTurnIDs: Set<String> = []

    private var currentTurn: SpeakingTurn {
        scenario.turns[min(currentIndex, max(0, scenario.turns.count - 1))]
    }

    var body: some View {
        List {
            Section {
                HStack {
                    Text("\(ru ? "Реплика" : "第") \(currentIndex + 1) / \(scenario.turns.count)")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color("PangyiAccent"))
                    Spacer()
                    Toggle(ru ? "Ударения" : "重音", isOn: $showStressed)
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                        .font(.caption)
                    Toggle(ru ? "Перевод" : "译文", isOn: $showTranslation)
                        .toggleStyle(.button)
                        .buttonStyle(.bordered)
                        .font(.caption)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(currentTurn.partnerRole(ru: ru))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Text(showStressed ? currentTurn.partnerStressedRu : currentTurn.partnerRu)
                        .font(.title3.weight(.medium))
                    if showTranslation {
                        Text(currentTurn.partnerZh)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Button {
                            speechAlert = !speech.speakRussian(currentTurn.partnerRu, lineID: currentTurn.id, ru: ru)
                        } label: {
                            Label(ru ? "Озвучить фразу" : "朗读对方语句", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.borderedProminent)
                        if let store {
                            let favID = "speaking:partner:\(scenario.id):\(currentTurn.id)"
                            let isSaved = savedPartnerTurnIDs.contains(currentTurn.id) || store.contains(id: favID)
                            Button {
                                let item = StudyItem(
                                    id: favID,
                                    kind: .sentence,
                                    russianText: currentTurn.partnerRu,
                                    stressedText: currentTurn.partnerStressedRu,
                                    chineseMeaning: currentTurn.partnerZh,
                                    contextSentence: scenario.titleZh
                                )
                                store.upsertFavorite(item)
                                savedPartnerTurnIDs.insert(currentTurn.id)
                            } label: {
                                Label(isSaved ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏对方俄语"), systemImage: isSaved ? "star.fill" : "star")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                        if speechAlert {
                            Text("speech.unavailable").font(.caption).foregroundStyle(.orange)
                        }
                    }
                    .onAppear {
                        SpeakingScenarioStore.saveLastScenarioID(scenario.id)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Выберите 1 правильный ответ из 3" : "从以下 3 个答句中选出 1 个正确回应") {
                ForEach(currentTurn.options) { option in
                    let isPicked = selectedOptionID == option.id
                    let answered = selectedOptionID != nil
                    Button {
                        selectedOptionID = option.id
                        if option.isCorrect {
                            session.markTurnCompleted(scenarioID: scenario.id, turnID: currentTurn.id)
                        }
                        let doneCount = session.completedTurnIDs[scenario.id]?.count ?? 0
                        let pct = Int((Double(doneCount) / Double(max(1, scenario.turns.count)) * 100.0).rounded())
                        SpeakingScenarioScoreStore.save(score: pct, for: scenario.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top, spacing: 10) {
                                Image(systemName: iconName(option: option, isPicked: isPicked, answered: answered))
                                    .foregroundStyle(iconColor(option: option, isPicked: isPicked, answered: answered))
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(showStressed ? option.stressedRu : option.ruText)
                                        .font(.body)
                                        .foregroundStyle(.primary)
                                        .multilineTextAlignment(.leading)
                                    if showTranslation || answered {
                                        Text(option.zhText)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Button {
                                    _ = speech.speakRussian(option.ruText, lineID: option.id, ru: ru)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.borderless)
                            }

                            if answered && (isPicked || option.isCorrect) {
                                Text(option.explanation(ru: ru))
                                    .font(.caption)
                                    .foregroundStyle(option.isCorrect ? .green : .orange)
                                    .padding(.top, 2)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }

            Section {
                HStack {
                    Button {
                        if currentIndex > 0 {
                            currentIndex -= 1
                            selectedOptionID = nil
                        }
                    } label: {
                        Label(ru ? "Назад" : "上一句", systemImage: "chevron.left")
                    }
                    .disabled(currentIndex == 0)

                    Spacer()

                    if currentIndex + 1 < scenario.turns.count {
                        Button {
                            currentIndex += 1
                            selectedOptionID = nil
                        } label: {
                            Label(ru ? "Далее" : "下一句", systemImage: "chevron.right")
                        }
                        .buttonStyle(.borderedProminent)
                    } else {
                        Button {
                            currentIndex = 0
                            selectedOptionID = nil
                            session.resetScenario(scenario.id)
                        } label: {
                            Label(ru ? "Пройти заново" : "重新练习", systemImage: "arrow.counterclockwise")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
            }
        }
        .navigationTitle(scenario.title(ru: ru))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { speech.stop() }
    }

    private func iconName(option: SpeakingOption, isPicked: Bool, answered: Bool) -> String {
        guard answered else { return "circle" }
        if option.isCorrect { return "checkmark.circle.fill" }
        if isPicked { return "xmark.circle.fill" }
        return "circle"
    }

    private func iconColor(option: SpeakingOption, isPicked: Bool, answered: Bool) -> Color {
        guard answered else { return .secondary }
        if option.isCorrect { return .green }
        if isPicked { return .red }
        return .secondary
    }
}

// MARK: - 2. pronunciation (跟读评分：本机录音 + 强制离线识别 + RussianTextProcessor 重合比评分)

struct PronunciationPracticeView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: SpeakingSession

    @StateObject private var speech = BilingualSpeechEngine()
    @StateObject private var recognizer = OnDeviceSpeechRecognizer()
    @State private var sampleIndex = 0
    @State private var evaluation: PronunciationEvaluation?
    @State private var filterGroup: String = "ALL"
    @State private var recentScores: [PronunciationScoreEntry] = PronunciationRecentScoresStore.load()
    @State private var bestScores: [String: Int] = {
        guard let raw = UserDefaults.standard.dictionary(forKey: "pangyi.pronunciation.best.v1") else { return [:] }
        var out: [String: Int] = [:]
        for (k, v) in raw {
            if let num = v as? NSNumber { out[k] = num.intValue }
            else if let i = v as? Int { out[k] = i }
        }
        return out
    }()

    private struct PracticeLine: Identifiable {
        let id: String
        let ruText: String
        let stressedRu: String
        let zhText: String
    }

    private let bonusRhythmLines: [PracticeLine] = [
        PracticeLine(
            id: "rhythm-1",
            ruText: "Шесть шустрых мышат в камышах шуршат.",
            stressedRu: "Шесть шу\u{0301}стрых мыша\u{0301}т в камыша\u{0301}х шурша\u{0301}т.",
            zhText: "【发音节奏练习 · ш】六只机灵的小老鼠在芦苇丛中沙沙作响。"
        ),
        PracticeLine(
            id: "rhythm-2",
            ruText: "На дворе трава, на траве дрова.",
            stressedRu: "На дворе\u{0301} трава\u{0301}, на траве\u{0301} дрова\u{0301}.",
            zhText: "【颤音练习 · р】院子里有草，草地上有木柴。"
        ),
        PracticeLine(
            id: "rhythm-3",
            ruText: "Старый замок закрыт на большой замок.",
            stressedRu: "Ста\u{0301}рый за\u{0301}мок закры\u{0301}т на большо\u{0301}й замо\u{0301}к.",
            zhText: "【重音对比练习】古老的城堡上了一把大锁。"
        )
    ]

    private var practiceLines: [PracticeLine] {
        if let scenarios = session.course?.scenarios, !scenarios.isEmpty {
            let fromScenarios = scenarios.flatMap { scn in
                scn.turns.compactMap { turn -> PracticeLine? in
                    guard let best = turn.correctOption else { return nil }
                    return PracticeLine(id: best.id, ruText: best.ruText, stressedRu: best.stressedRu, zhText: best.zhText)
                }
            }
            return fromScenarios + bonusRhythmLines
        }
        return [
            PracticeLine(
                id: "fallback-1",
                ruText: "Принесите, пожалуйста, тёплый ягодный морс.",
                stressedRu: "Принеси\u{0301}те, пожа\u{0301}луйста, тёплый я\u{0301}годный морс.",
                zhText: "请给我来一杯温热的浆果饮。"
            ),
            PracticeLine(
                id: "fallback-2",
                ruText: "Подскажите, пожалуйста, как пройти к историческому музею?",
                stressedRu: "Подскажи\u{0301}те, пожа\u{0301}луйста, как пройти\u{0301} к истори\u{0301}ческому музе\u{0301}ю?",
                zhText: "请问去历史博物馆怎么走？"
            )
        ]
    }

    private var filteredLines: [PracticeLine] {
        switch filterGroup {
        case "ш":
            let m = practiceLines.filter { $0.ruText.lowercased().contains("ш") }
            return m.isEmpty ? practiceLines : m
        case "р":
            let m = practiceLines.filter { $0.ruText.lowercased().contains("р") }
            return m.isEmpty ? practiceLines : m
        case "stress":
            let m = practiceLines.filter { $0.stressedRu.contains("\u{0301}") }
            return m.isEmpty ? practiceLines : m
        default:
            return practiceLines
        }
    }

    private var currentLine: PracticeLine {
        let list = filteredLines
        return list[min(sampleIndex, max(0, list.count - 1))]
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Запись и распознавание выполняются только на устройстве (requiresOnDeviceRecognition = true). Аудио не отправляется на сервер." : "本机隐私说明：录音与语音识别仅在设备本地完成（强制开启离线识别），音频绝不离开手机，且禁止在离线不可用时改走网络。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "lock.shield.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }

            Section {
                Picker(ru ? "Группа звуков" : "专项筛选", selection: $filterGroup) {
                    Text(ru ? "Все" : "全部").tag("ALL")
                    Text("ш").tag("ш")
                    Text("р").tag("р")
                    Text(ru ? "Ударение" : "重音").tag("stress")
                }
                .pickerStyle(.segmented)
                .onChange(of: filterGroup) { _, _ in
                    sampleIndex = 0
                    evaluation = nil
                }
            }

            Section(ru ? "Целевая фраза (\(sampleIndex + 1)/\(filteredLines.count))" : "目标跟读句（\(sampleIndex + 1)/\(filteredLines.count)）") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(currentLine.stressedRu)
                        .font(.title3.weight(.semibold))
                    Text(currentLine.zhText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let best = bestScores[currentLine.id] {
                        Label(ru ? "Лучший результат: \(best)/100" : "本句历史最高：\(best) / 100", systemImage: "trophy.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 12) {
                        Button {
                            _ = speech.speakRussian(currentLine.ruText, lineID: currentLine.id, ru: ru)
                        } label: {
                            Label(ru ? "Образец" : "听示范", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)

                        Spacer()

                        Button {
                            recognizer.stop()
                            evaluation = nil
                            sampleIndex = (sampleIndex + 1) % max(1, filteredLines.count)
                        } label: {
                            Label(ru ? "Другая фраза" : "换一句", systemImage: "arrow.triangle.2.circlepath")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Локальная запись и оценка" : "本机录音与重合度评分") {
                Button {
                    if recognizer.isRecording {
                        recognizer.stop()
                        evaluation = PronunciationScorer.evaluate(recognized: recognizer.transcript, target: currentLine.ruText)
                    } else {
                        speech.stop()
                        evaluation = nil
                        recognizer.start(localeIdentifier: "ru-RU", ru: ru)
                    }
                } label: {
                    HStack {
                        Image(systemName: recognizer.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                            .font(.title2)
                        Text(recognizer.isRecording ? (ru ? "Остановить и оценить" : "停止录音并评分") : (ru ? "Начать локальную запись" : "开始本机跟读录音"))
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(recognizer.isRecording ? .red : Color("PangyiAccent"))
                .accessibilityIdentifier("pronunciation.record")

                if let err = recognizer.statusError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                if !recognizer.transcript.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ru ? "Распознано на устройстве:" : "本机识别文本：")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(recognizer.transcript)
                            .font(.body)
                    }
                }

                if let eval = evaluation {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(ru ? "Оценка совпадения:" : "词元重合评分：")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text("\(eval.score) / 100")
                                .font(.title2.bold().monospacedDigit())
                                .foregroundStyle(eval.score >= 80 ? .green : (eval.score >= 50 ? .orange : .red))
                        }

                        if !eval.matchedWords.isEmpty {
                            Text((ru ? "Совпало: " : "已匹配词：") + eval.matchedWords.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                        if !eval.missedWords.isEmpty {
                            Text((ru ? "Пропущено / неточно: " : "漏读或偏差词：") + eval.missedWords.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section(ru ? "Последние 10 оценок (локально)" : "最近 10 次跟读分数（仅本机）") {
                if recentScores.isEmpty {
                    Text(ru ? "Оценок пока нет" : "还没有跟读分数")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(recentScores) { entry in
                        HStack(alignment: .center, spacing: 10) {
                            Text(entry.phraseText)
                                .font(.subheadline)
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            Spacer()
                            Text("\(entry.score)")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(entry.score >= 80 ? .green : (entry.score >= 50 ? .orange : .red))
                        }
                        .padding(.vertical, 2)
                    }
                    let avg = Int((Double(recentScores.map(\.score).reduce(0, +)) / Double(max(1, recentScores.count))).rounded())
                    HStack {
                        Text(ru ? "Средний балл (последние \(recentScores.count))" : "最近 \(recentScores.count) 次平均分")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(avg)")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                }
            }
        }
        .navigationTitle(ru ? "Оценка произношения" : "跟读评分")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.pronunciation")
        .onChange(of: evaluation) { _, newEval in
            guard let newEval else { return }
            let prev = bestScores[currentLine.id] ?? 0
            if newEval.score > prev {
                bestScores[currentLine.id] = newEval.score
                UserDefaults.standard.set(bestScores, forKey: "pangyi.pronunciation.best.v1")
            }
            recentScores = PronunciationRecentScoresStore.record(
                phraseID: currentLine.id,
                phraseText: currentLine.ruText,
                score: newEval.score
            )
        }
        .onAppear {
            recentScores = PronunciationRecentScoresStore.load()
            session.loadIfNeeded(using: api)
        }
        .onDisappear {
            recognizer.stop()
            speech.stop()
        }
    }
}

// MARK: - 3. interpret (语音对译：本机听写 -> 先看文字确认 -> 手动触发 POST /v1/translate，超时不自动重发)

struct VoiceInterpretView: View {
    let ru: Bool
    let api: APIClient

    @StateObject private var speech = BilingualSpeechEngine()
    @StateObject private var recognizer = OnDeviceSpeechRecognizer()

    @State private var sourceLanguage: Language = .russian
    @State private var draftText: String = ""
    @State private var translatedText: String?
    @State private var isTranslating = false
    @State private var diagnostic: TranslationDiagnostic?
    @State private var activeTask: Task<Void, Never>?
    @State private var history: [VoiceConversationEntry] = VoiceConversationHistoryStore.load()

    private struct InterpretHistoryEntry: Identifiable {
        let id = UUID()
        let sourceText: String
        let translatedText: String
        let sourceLanguage: Language
    }

    private var recognizerLocale: String {
        sourceLanguage == .russian ? "ru-RU" : "zh-Hans-CN"
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "1) Локальная диктовка на устройстве -> 2) Проверьте текст и подтвердите отправку -> 3) Перевод через /v1/translate (лимит 300/день, без автоповтора при таймауте)." : "流程：本机离线听写一句 → 先核对识别文字并手动点击确认 → 再调用现有翻译接口（受每日 300 次额度限制，超时绝不自动重发）。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "waveform.badge.mic")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                Picker(ru ? "Язык речи" : "听写方向", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)
                .onChange(of: sourceLanguage) { _, _ in
                    recognizer.stop()
                    translatedText = nil
                    diagnostic = nil
                }
            }

            Section(ru ? "Шаг 1 · Локальная диктовка" : "第一步 · 本机离线听写") {
                Button {
                    if recognizer.isRecording {
                        recognizer.stop()
                        if !recognizer.transcript.isEmpty {
                            draftText = recognizer.transcript
                        }
                    } else {
                        speech.stop()
                        translatedText = nil
                        diagnostic = nil
                        recognizer.start(localeIdentifier: recognizerLocale, ru: ru)
                    }
                } label: {
                    HStack {
                        Image(systemName: recognizer.isRecording ? "stop.circle.fill" : "mic.fill")
                        Text(recognizer.isRecording ? (ru ? "Остановить диктовку" : "停止听写") : (ru ? "Начать диктовку (локально)" : "开始本机听写"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(recognizer.isRecording ? .red : Color("PangyiAccent"))
                .accessibilityIdentifier("interpret.record")

                if let err = recognizer.statusError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            Section(ru ? "Шаг 2 · Проверьте текст и подтвердите" : "第二步 · 核对文字后确认翻译") {
                TextField(
                    ru ? "Распознанный текст появится здесь…" : "本机听写结果将显示在此，也可手动微调后再确认…",
                    text: $draftText,
                    axis: .vertical
                )
                .lineLimit(2...5)
                .onChange(of: recognizer.transcript) { _, newValue in
                    if !newValue.isEmpty {
                        draftText = newValue
                    }
                }

                HStack {
                    Button {
                        runConfirmedTranslation()
                    } label: {
                        if isTranslating {
                            ProgressView()
                        } else {
                            Label(ru ? "Подтвердить и перевести" : "确认文字并翻译", systemImage: "checkmark.bubble.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isTranslating || recognizer.isRecording || draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("interpret.confirm")

                    if isTranslating {
                        Spacer()
                        Button(ru ? "Отмена" : "取消", role: .cancel) {
                            activeTask?.cancel()
                            activeTask = nil
                            isTranslating = false
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if let diagnostic {
                Section(ru ? "Ошибка перевода (без автоповтора)" : "翻译未完成（不自动重发）") {
                    Label(diagnostic.label(ru: ru), systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text(ru ? "Запрос не повторяется автоматически. При необходимости нажмите кнопку подтверждения вручную." : "为保护每日 300 次翻译额度，系统不会在超时或失败后自动重发，请手动确认后重试。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if let translatedText {
                Section(ru ? "Результат перевода" : "对译结果") {
                    Text(translatedText)
                        .font(.title3)
                        .textSelection(.enabled)
                    if sourceLanguage == .chinese {
                        Button {
                            _ = speech.speakRussian(translatedText, ru: ru)
                        } label: {
                            Label(ru ? "Озвучить по-русски" : "朗读俄语译文", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if !history.isEmpty {
                Section {
                    ForEach(history) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.russianText).font(.subheadline)
                            Text(item.chineseText).font(.footnote).foregroundStyle(.secondary)
                            HStack(spacing: 12) {
                                Button {
                                    UIPasteboard.general.string = item.chineseText
                                } label: {
                                    Label(ru ? "Копировать" : "复制", systemImage: "doc.on.doc").font(.caption2)
                                }
                                .buttonStyle(.borderless)
                                Button {
                                    _ = speech.speakRussian(item.russianText, lineID: item.id, ru: ru)
                                } label: {
                                    Label(ru ? "Озвучить" : "朗读俄语", systemImage: "speaker.wave.2").font(.caption2)
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .onDelete { offsets in
                        for idx in offsets where history.indices.contains(idx) {
                            history = VoiceConversationHistoryStore.delete(id: history[idx].id)
                        }
                    }
                } header: {
                    HStack {
                        Text(ru ? "История сеанса (\(history.count))" : "本次对译记录（\(history.count) 条）")
                        Spacer()
                        Button(ru ? "Очистить" : "清空") { VoiceConversationHistoryStore.clear(); history.removeAll() }
                            .font(.caption)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Голосовой перевод" : "语音对译")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.interpret")
        .onAppear {
            history = VoiceConversationHistoryStore.load()
        }
        .onDisappear {
            activeTask?.cancel()
            recognizer.stop()
            speech.stop()
        }
    }

    private func runConfirmedTranslation() {
        let clean = draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        activeTask?.cancel()
        isTranslating = true
        diagnostic = nil
        let target = sourceLanguage.opposite
        let service = TranslationService(api: api)

        // 单次显式触发，不设置任何超时自动重试循环
        activeTask = Task {
            defer { isTranslating = false }
            do {
                let result = try await service.translateDetailed(clean, from: sourceLanguage)
                guard !Task.isCancelled else { return }
                switch result {
                case .success(let output):
                    translatedText = output.translation
                    let ruLine = sourceLanguage == .russian ? clean : output.translation
                    let zhLine = sourceLanguage == .russian ? output.translation : clean
                    history = VoiceConversationHistoryStore.record(russianText: ruLine, chineseText: zhLine)
                case .failure(let diag):
                    diagnostic = diag
                }
            } catch is CancellationError {
                return
            } catch {
                diagnostic = TranslationDiagnostic(category: .unknown, serviceError: .unavailable)
            }
        }
    }
}

// MARK: - 4. simultaneous (同声传译：连续本机听写与双语字幕草稿，每段手动确认翻译)

struct SimultaneousRehearsalView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: SpeakingSession

    @StateObject private var speech = BilingualSpeechEngine()
    @StateObject private var recognizer = OnDeviceSpeechRecognizer()

    @State private var sourceLanguage: Language = .russian
    @State private var pendingSentence: String = ""
    @State private var draftSegments: [DraftSegment] = []
    @State private var isTranslating = false
    @State private var diagnostic: TranslationDiagnostic?
    @State private var activeTask: Task<Void, Never>?

    private struct DraftSegment: Identifiable {
        let id = UUID()
        let text: String
        let language: Language
    }

    private var recognizerLocale: String {
        sourceLanguage == .russian ? "ru-RU" : "zh-Hans-CN"
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Непрерывная локальная диктовка и черновики двуязычных субтитров (аудио не загружается). Перевод каждого сегмента требует ручного подтверждения." : "连续本机听写与双语字幕草稿（音频不上传）：可连续听写切分草稿段落，每一段翻译均须手动点击确认，失败不自动重发。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "captions.bubble.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .accessibilityIdentifier("simultaneous.rehearsalNotice")

                Picker(ru ? "Направление" : "排练方向", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)
                .onChange(of: sourceLanguage) { _, _ in
                    recognizer.stop()
                    diagnostic = nil
                }
            }

            Section(ru ? "Локальная диктовка в черновик" : "本机连续听写与字幕草稿") {
                Button {
                    if recognizer.isRecording {
                        recognizer.stop()
                        let clean = recognizer.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !clean.isEmpty {
                            pendingSentence = clean
                        }
                    } else {
                        speech.stop()
                        diagnostic = nil
                        recognizer.start(localeIdentifier: recognizerLocale, ru: ru)
                    }
                } label: {
                    HStack {
                        Image(systemName: recognizer.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                        Text(recognizer.isRecording ? (ru ? "Остановить диктовку" : "暂停本机听写") : (ru ? "Начать локальную диктовку" : "开始本机连续听写"))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(recognizer.isRecording ? .red : Color("PangyiAccent"))
                .accessibilityIdentifier("simultaneous.record")

                if let err = recognizer.statusError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }

                TextField(
                    ru ? "Черновик фразы (можно исправить)…" : "当前听写草稿（可手动微调）…",
                    text: $pendingSentence,
                    axis: .vertical
                )
                .lineLimit(2...4)
                .onChange(of: recognizer.transcript) { _, newValue in
                    if !newValue.isEmpty {
                        pendingSentence = newValue
                    }
                }

                HStack {
                    Button {
                        let clean = pendingSentence.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { return }
                        draftSegments.append(DraftSegment(text: clean, language: sourceLanguage))
                        pendingSentence = ""
                    } label: {
                        Label(ru ? "В черновик" : "加入草稿队列", systemImage: "text.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(pendingSentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    Button {
                        confirmSentence(pendingSentence, lang: sourceLanguage, clearPending: true, draftID: nil)
                    } label: {
                        if isTranslating {
                            ProgressView()
                        } else {
                            Label(ru ? "Подтвердить перевод" : "手动确认翻译", systemImage: "checkmark.circle.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isTranslating || recognizer.isRecording || pendingSentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("simultaneous.confirm")

                    if isTranslating {
                        Button(ru ? "Отмена" : "取消", role: .cancel) {
                            activeTask?.cancel()
                            activeTask = nil
                            isTranslating = false
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if let diagnostic {
                    Label(diagnostic.label(ru: ru), systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }

            if !draftSegments.isEmpty {
                Section(ru ? "Черновики субтитров (требуется подтверждение)" : "待确认字幕草稿（\(draftSegments.count) 段）") {
                    ForEach(draftSegments) { seg in
                        HStack(alignment: .center, spacing: 10) {
                            Text(seg.text)
                                .font(.subheadline)
                            Spacer()
                            Button(ru ? "Перевести" : "确认翻译") {
                                confirmSentence(seg.text, lang: seg.language, clearPending: false, draftID: seg.id)
                            }
                            .buttonStyle(.borderedProminent)
                            .font(.caption)
                            .disabled(isTranslating)
                        }
                    }
                    .onDelete { offsets in
                        draftSegments.remove(atOffsets: offsets)
                    }
                }
            }

            Section {
                if session.rehearsalEntries.isEmpty {
                    Text(ru ? "Подтверждённые двуязычные субтитры появятся здесь." : "手动确认草稿段落后，中俄双语字幕将同步显示在此处。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(session.rehearsalEntries) { entry in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .top) {
                                Text(entry.russianText)
                                    .font(.headline)
                                Spacer()
                                Button {
                                    _ = speech.speakRussian(entry.russianText, lineID: entry.id.uuidString, ru: ru)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.borderless)
                            }
                            Text(entry.chineseText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            } header: {
                HStack {
                    Text(ru ? "Двуязычные субтитры" : "双语同步字幕")
                    Spacer()
                    if !session.rehearsalEntries.isEmpty {
                        Button(ru ? "Очистить" : "清空记录") {
                            SimultaneousHistoryStore.clear()
                            session.rehearsalEntries.removeAll()
                        }
                        .font(.caption)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Пофразовая репетиция" : "同声传译（逐句排练）")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.simultaneous")
        .onAppear {
            session.rehearsalEntries = SimultaneousHistoryStore.load()
        }
        .onDisappear {
            activeTask?.cancel()
            recognizer.stop()
            speech.stop()
        }
    }

    private func confirmSentence(_ rawText: String, lang: Language, clearPending: Bool, draftID: UUID?) {
        let clean = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        activeTask?.cancel()
        isTranslating = true
        diagnostic = nil
        let service = TranslationService(api: api)

        activeTask = Task {
            defer { isTranslating = false }
            do {
                let result = try await service.translateDetailed(clean, from: lang)
                guard !Task.isCancelled else { return }
                switch result {
                case .success(let output):
                    let entry = RehearsalSubtitleEntry(
                        sourceText: clean,
                        translatedText: output.translation,
                        sourceLanguage: lang
                    )
                    session.rehearsalEntries = SimultaneousHistoryStore.record(entry)
                    if clearPending {
                        pendingSentence = ""
                    }
                    if let draftID {
                        draftSegments.removeAll { $0.id == draftID }
                    }
                case .failure(let diag):
                    diagnostic = diag
                }
            } catch is CancellationError {
                return
            } catch {
                diagnostic = TranslationDiagnostic(category: .unknown, serviceError: .unavailable)
            }
        }
    }
}


// MARK: - 🎙️ 离线俄语情景口语跟读与角色扮演闯关（6 大真实场景）

struct OfflineSpeakingRoleplayHubView: View {
    let ru: Bool
    var store: StudyRepository? = nil

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                heroCard
                ForEach(SpeakingRoleplayLibrary.allScenarios) { scenario in
                    NavigationLink {
                        OfflineSpeakingRoleplayDetailView(scenario: scenario, ru: ru, store: store)
                    } label: {
                        scenarioRowCard(scenario)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(ru ? "Ролевые диалоги" : "情景口语跟读闯关")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(ru ? "Погружение в живой русский (100% офлайн)" : "真实场景开口实战 · 离线跟读自评")
                .font(.headline.bold())
                .foregroundStyle(.white)
            Text(ru ? "Слушайте реплику собеседника, повторяйте свою фразу вслух и оценивайте произношение." : "先听对方俄语原声，再切换到「角色扮演模式」隐藏提示开口跟读，每句附发音技巧并可一键收词书。")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.9))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            LinearGradient(colors: [.teal, Color("PangyiAccent")], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
    }

    private func scenarioRowCard(_ scenario: SpeakingRoleplayScenario) -> some View {
        HStack(spacing: 12) {
            Image(systemName: scenario.icon)
                .font(.title3.bold())
                .foregroundStyle(.teal)
                .frame(width: 44, height: 44)
                .background(Color.teal.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(scenario.title(ru: ru))
                        .font(.subheadline.bold())
                        .foregroundStyle(.primary)
                    Text(scenario.levelBadge)
                        .font(.caption2.bold())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                        .foregroundStyle(Color("PangyiAccent"))
                }
                Text(scenario.summaryZh)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.bold())
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

struct OfflineSpeakingRoleplayDetailView: View {
    let scenario: SpeakingRoleplayScenario
    let ru: Bool
    var store: StudyRepository? = nil

    @StateObject private var speech = BilingualSpeechEngine()
    @StateObject private var recognizer = OnDeviceSpeechRecognizer()
    @State private var roleplayHideMyLines: Bool = false
    @State private var revealedTurnIDs: Set<String> = []
    @State private var turnRatings: [String: Int] = [:]
    @State private var turnScores: [String: RussianSpeechScoreResult] = [:]
    @State private var activeRecordingTurnID: String? = nil
    @State private var slowSpeed: Bool = false
    @State private var savedBanner: String? = nil
    @State private var isAutoPlayingDialogue: Bool = false
    @State private var activeAutoPlayTurnID: String? = nil
    @State private var autoPlayTask: Task<Void, Never>? = nil

    private var rate: Float {
        let base = AVSpeechUtteranceDefaultSpeechRate
        return slowSpeed ? max(0.32, base * 0.72) : base
    }

    private var slowWordRate: Float {
        max(0.30, AVSpeechUtteranceDefaultSpeechRate * 0.70)
    }

    private var userTurns: [RoleplayDialogueTurn] {
        scenario.turns.filter(\.isUserTurn)
    }

    private var averageScoreText: String {
        let vals = userTurns.compactMap { turnRatings[$0.id] }
        guard !vals.isEmpty else { return "—" }
        let avg = Double(vals.reduce(0, +)) / Double(vals.count)
        return String(format: "%.1f / 5.0", avg)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                controlHeaderCard
                if let savedBanner {
                    Text("✓ " + (ru ? "Сохранено: " : "已加入生词本：") + savedBanner)
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.green.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                ForEach(scenario.turns) { turn in
                    dialogueTurnCard(turn)
                }
                summaryFooterCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(scenario.title(ru: ru))
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            stopAutoPlayDialogue()
            speech.stop()
            recognizer.stop()
        }
    }

    private var controlHeaderCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(scenario.summaryZh)
                .font(.caption)
                .foregroundStyle(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    Button {
                        triggerLightHaptic()
                        if isAutoPlayingDialogue {
                            stopAutoPlayDialogue()
                            speech.stop()
                        } else {
                            startAutoPlayDialogue()
                        }
                    } label: {
                        Label(
                            isAutoPlayingDialogue
                                ? (ru ? "Стоп диалог" : "停止连播")
                                : (ru ? "Слушать диалог" : "全文连播对话"),
                            systemImage: isAutoPlayingDialogue ? "stop.fill" : "play.fill"
                        )
                        .font(.caption.bold())
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(Color("PangyiAccent"), in: Capsule())
                        .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)

                    Toggle(isOn: $roleplayHideMyLines) {
                        Label(ru ? "Скрыть мои реплики" : "盲说模式", systemImage: "eye.slash")
                            .font(.caption.bold())
                    }
                    .toggleStyle(.button)
                    .tint(.teal)
                    .controlSize(.small)

                    Toggle(isOn: $slowSpeed) {
                        Label(ru ? "0.7× медленно" : "0.7× 慢速", systemImage: "tortoise.fill")
                            .font(.caption.bold())
                    }
                    .toggleStyle(.button)
                    .tint(.orange)
                    .controlSize(.small)
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func dialogueTurnCard(_ turn: RoleplayDialogueTurn) -> some View {
        let hidden = turn.isUserTurn && roleplayHideMyLines && !revealedTurnIDs.contains(turn.id)
        let isHighlighted = activeAutoPlayTurnID == turn.id
        let cardTint: Color = isHighlighted
            ? Color("PangyiAccent").opacity(0.14)
            : (turn.isUserTurn ? Color("PangyiAccent").opacity(0.08) : Color(uiColor: .secondarySystemGroupedBackground))
        return VStack(alignment: .leading, spacing: 8) {
            turnHeaderRow(turn: turn)
            if hidden {
                Button {
                    revealedTurnIDs.insert(turn.id)
                    triggerLightHaptic()
                } label: {
                    Text(ru ? "Попробуйте сказать вслух, затем нажмите для проверки" : "先看着中文尝试开口说俄语，点击核对标准台词与重音")
                        .font(.caption.bold())
                        .foregroundStyle(Color("PangyiAccent"))
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color("PangyiAccent").opacity(0.10), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                StressedRussianText(turn.russianStressed)
                    .font(.body.weight(.semibold))
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(turn.chinese)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text("🎯 " + turn.pronTipZh)
                .font(.caption)
                .foregroundStyle(.teal)

            if turn.isUserTurn {
                liveSpeechScoringPanel(turn: turn)
                turnSelfScoreRow(turn: turn)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardTint, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(isHighlighted ? Color("PangyiAccent").opacity(0.55) : .clear, lineWidth: 1.5)
        )
    }

    private func turnHeaderRow(turn: RoleplayDialogueTurn) -> some View {
        HStack(spacing: 6) {
            Text(ru ? turn.speakerRu : turn.speakerZh)
                .font(.caption.bold())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background((turn.isUserTurn ? Color("PangyiAccent") : Color.secondary).opacity(0.15), in: Capsule())
                .foregroundStyle(turn.isUserTurn ? Color("PangyiAccent") : .secondary)
            Spacer()
            Button {
                stopAutoPlayDialogue()
                _ = speech.speakRussian(turn.russianStressed, lineID: turn.id, rate: rate, ru: ru)
                triggerLightHaptic()
            } label: {
                Label(ru ? "Слушать" : "示范发音", systemImage: "speaker.wave.2.fill")
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                    .foregroundStyle(Color("PangyiAccent"))
            }
            .buttonStyle(.plain)

            if store != nil {
                Button {
                    saveSentence(turn)
                } label: {
                    Image(systemName: "bookmark.fill")
                        .font(.caption)
                        .padding(6)
                        .background(Color.secondary.opacity(0.12), in: Circle())
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func liveSpeechScoringPanel(turn: RoleplayDialogueTurn) -> some View {
        let isRecordingThis = recognizer.isRecording && activeRecordingTurnID == turn.id
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    toggleSpeechScoring(for: turn)
                } label: {
                    Label(
                        isRecordingThis
                            ? (ru ? "Стоп и оценить" : "停止并打分")
                            : (ru ? "Оценить речь (ru-RU)" : "语音跟读实时打分"),
                        systemImage: isRecordingThis ? "stop.circle.fill" : "mic.fill"
                    )
                    .font(.caption.bold())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        (isRecordingThis ? Color.red : Color.teal).opacity(0.16),
                        in: Capsule()
                    )
                    .foregroundStyle(isRecordingThis ? .red : .teal)
                }
                .buttonStyle(.plain)

                if isRecordingThis {
                    Text(ru ? "Слушаю…" : "正在离线识别俄语…")
                        .font(.caption2.bold())
                        .foregroundStyle(.red)
                }
                Spacer()
            }

            if isRecordingThis && !recognizer.transcript.isEmpty {
                Text("🎙️ " + recognizer.transcript)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if let err = recognizer.statusError, activeRecordingTurnID == turn.id {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(.orange)
            }

            if let result = turnScores[turn.id] {
                speechScoreResultCard(result)
            }
        }
        .padding(.top, 4)
    }

    private func speechScoreResultCard(_ result: RussianSpeechScoreResult) -> some View {
        let scoreTint: Color = result.scorePercent >= 80 ? .green : (result.scorePercent >= 60 ? .orange : .red)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ru ? "\(result.scorePercent) б. · \(result.tierTitle(ru: ru))" : "\(result.scorePercent) 分 · \(result.tierTitle(ru: ru))")
                    .font(.caption.bold())
                    .foregroundStyle(scoreTint)
                Spacer()
                Text(ru ? "Совпадений: \(result.matchedWordCount)/\(result.totalWordCount)" : "\(result.matchedWordCount)/\(result.totalWordCount) 词命中")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(result.wordEvaluations) { w in
                        let wTint: Color = w.status == .exact ? .green : (w.status == .close ? .orange : .red)
                        Button {
                            stopAutoPlayDialogue()
                            _ = speech.speakRussian(w.targetDisplay, rate: slowWordRate, ru: ru)
                            triggerLightHaptic()
                        } label: {
                            HStack(spacing: 3) {
                                Text(w.targetDisplay)
                                Image(systemName: "speaker.wave.1.fill")
                                    .font(.system(size: 8))
                            }
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(wTint.opacity(0.16), in: Capsule())
                            .foregroundStyle(wTint)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Text(ru ? "Нажмите на любое слово, чтобы услышать его медленно (0.7×)" : "轻点任意红/橙色单词可单独 0.7× 慢速纠音 · " + result.coachingTipZh)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(scoreTint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func toggleSpeechScoring(for turn: RoleplayDialogueTurn) {
        stopAutoPlayDialogue()
        if recognizer.isRecording && activeRecordingTurnID == turn.id {
            let captured = recognizer.transcript
            recognizer.stop()
            let evaluated = RussianSpeechScoringEngine.evaluate(
                targetStressed: turn.russianStressed,
                spokenTranscript: captured
            )
            withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                turnScores[turn.id] = evaluated
                turnRatings[turn.id] = evaluated.starRating
            }
            if AppPreferencesStore.load().hapticsEnabled {
                let feedback = UINotificationFeedbackGenerator()
                feedback.notificationOccurred(evaluated.scorePercent >= 75 ? .success : .warning)
            }
        } else {
            speech.stop()
            activeRecordingTurnID = turn.id
            if AppPreferencesStore.load().hapticsEnabled {
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            }
            recognizer.start(localeIdentifier: "ru-RU", ru: ru)
        }
    }

    private func startAutoPlayDialogue() {
        stopAutoPlayDialogue()
        isAutoPlayingDialogue = true
        autoPlayTask = Task { @MainActor in
            for turn in scenario.turns {
                guard !Task.isCancelled && isAutoPlayingDialogue else { break }
                activeAutoPlayTurnID = turn.id
                _ = speech.speakRussian(turn.russianStressed, lineID: turn.id, rate: rate, ru: ru)
                let estSeconds = max(2.2, Double(turn.russianStressed.count) * (slowSpeed ? 0.115 : 0.085))
                try? await Task.sleep(nanoseconds: UInt64(estSeconds * 1_000_000_000))
            }
            isAutoPlayingDialogue = false
            activeAutoPlayTurnID = nil
        }
    }

    private func stopAutoPlayDialogue() {
        isAutoPlayingDialogue = false
        activeAutoPlayTurnID = nil
        autoPlayTask?.cancel()
        autoPlayTask = nil
    }

    private func turnSelfScoreRow(turn: RoleplayDialogueTurn) -> some View {
        let current = turnRatings[turn.id] ?? 0
        return HStack(spacing: 6) {
            Text(ru ? "Самооценка:" : "跟读自评：")
                .font(.caption2)
                .foregroundStyle(.secondary)
            ForEach(1...5, id: \.self) { star in
                Button {
                    turnRatings[turn.id] = star
                    triggerLightHaptic()
                } label: {
                    Image(systemName: star <= current ? "star.fill" : "star")
                        .font(.caption)
                        .foregroundStyle(star <= current ? .orange : .secondary)
                }
                .buttonStyle(.plain)
            }
            Spacer()
            if current >= 4 {
                Text(ru ? "Отлично!" : "通关 ✓")
                    .font(.caption2.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(.top, 2)
    }

    private var summaryFooterCard: some View {
        let ratedCount = userTurns.filter { turnRatings[$0.id] != nil }.count
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(ru ? "Прогресс диалога" : "本场景跟读通关进度")
                    .font(.caption.bold())
                Text(ru ? "Оценено реплик: \(ratedCount)/\(userTurns.count) · Средний балл: \(averageScoreText)" : "已自评 \(ratedCount)/\(userTurns.count) 句 · 平均分 \(averageScoreText)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if ratedCount == userTurns.count && !userTurns.isEmpty {
                Label(ru ? "Пройдено" : "场景已通关", systemImage: "checkmark.seal.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.green)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func saveSentence(_ turn: RoleplayDialogueTurn) {
        guard let store else { return }
        let plain = RussianTextProcessor.stripAcuteAccents(from: turn.russianStressed)
        let item = StudyItem(
            kind: .sentence,
            russianText: plain,
            stressedText: turn.russianStressed,
            lemma: nil,
            chineseMeaning: turn.chinese,
            contextSentence: scenario.titleZh,
            sourceArticleID: scenario.id,
            sourceArticleTitle: scenario.titleZh
        )
        _ = store.toggleFavorite(item)
        savedBanner = turn.chinese
        triggerLightHaptic()
    }

    private func triggerLightHaptic() {
        if AppPreferencesStore.load().hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}
