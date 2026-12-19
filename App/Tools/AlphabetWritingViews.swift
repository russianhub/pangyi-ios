import SwiftUI
import UIKit
import PangyiCore

// MARK: - 1. phonics (书写与拼读)

struct PhonicsPracticeView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var strokes: [[CGPoint]] = []
    @State private var currentStroke: [CGPoint] = []
    @State private var traceIndex = 0
    @State private var pairQuizIndex = 0
    @State private var pairQuizPickedLeft: Bool? = nil
    @State private var lastSyllable: String? = PhonicsLastSyllableStore.load()
    @State private var showingSoftSignQuiz = false
    @State private var useCursiveTemplate = true

    private let traceLetters = ["А а", "Б б", "В в", "Г г", "Д д", "Ё ё", "Ж ж", "З з", "Й й", "Л л", "П п", "Ф ф", "Ц ц", "Ш ш", "Щ щ", "Я я"]
    private let syllables = ["ма", "мя", "ба", "па", "да", "та", "жа", "ша", "за", "са", "но", "нё"]

    var body: some View {
        List {
            Section(ru ? "Пропись на экране" : "字母描写练习（手指临摹）") {
                HStack {
                    Text(traceLetters[traceIndex]).font(.title2.bold())
                    Button {
                        let first = String(traceLetters[traceIndex].prefix(1))
                        _ = speech.speakRussian(first, lineID: "trace-\(traceIndex)", ru: ru)
                    } label: {
                        Image(systemName: "speaker.wave.2")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(ru ? "Озвучить букву" : "朗读字母")
                    Spacer()
                    Button(ru ? "Следующая" : "换一字母") {
                        traceIndex = (traceIndex + 1) % traceLetters.count
                        WritingPhonicsProgressStore.saveLastLetterID(traceLetters[traceIndex])
                        strokes.removeAll()
                    }
                    .buttonStyle(.bordered)
                    Button {
                        if !strokes.isEmpty {
                            strokes.removeLast()
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        }
                    } label: {
                        Image(systemName: "arrow.uturn.backward")
                    }
                    .buttonStyle(.bordered)
                    .disabled(strokes.isEmpty)
                    .accessibilityLabel(ru ? "Отменить штрих" : "撤销上一笔")

                    Button(ru ? "Очистить" : "清空") {
                        strokes.removeAll()
                        currentStroke.removeAll()
                    }
                    .buttonStyle(.bordered)
                }

                Picker(ru ? "Стиль трафарета" : "描红底纹", selection: $useCursiveTemplate) {
                    Text(ru ? "Курсив (рукоп.)" : "手写斜体底纹").tag(true)
                    Text(ru ? "Печатный" : "标准印刷底纹").tag(false)
                }
                .pickerStyle(.segmented)

                ZStack {
                    Text(traceLetters[traceIndex])
                        .font(
                            useCursiveTemplate
                                ? .system(size: 84, weight: .light, design: .serif).italic()
                                : .system(size: 84, weight: .light, design: .rounded)
                        )
                        .foregroundStyle(Color.secondary.opacity(0.20))
                    Canvas { ctx, _ in
                        for stroke in strokes + [currentStroke] where stroke.count > 1 {
                            var path = Path()
                            path.addLines(stroke)
                            ctx.stroke(path, with: .color(Color("PangyiAccent")), lineWidth: 4)
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in currentStroke.append(value.location) }
                            .onEnded { _ in
                                if !currentStroke.isEmpty {
                                    strokes.append(currentStroke)
                                    currentStroke = []
                                }
                            }
                    )
                }
                .frame(height: 170)
                .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
            }

            Section(ru ? "Чтение по слогам (нажмите для озвучки)" : "音节拼读（点击听系统朗读）") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 8) {
                    ForEach(syllables, id: \.self) { syl in
                        let isLast = lastSyllable == syl
                        Button {
                            lastSyllable = syl
                            PhonicsLastSyllableStore.save(syl)
                            _ = speech.speakRussian(syl, ru: ru)
                        } label: {
                            Text(isLast ? "\(syl) · " + (ru ? "прошл." : "上次") : syl)
                        }
                        .buttonStyle(.bordered)
                        .tint(isLast ? Color("PangyiAccent") : .secondary)
                    }
                }
            }

            Section(ru ? "Мягкий и твёрдый знак (ь / ъ)" : "软音符号与硬音符号听辨（6 题）") {
                Button {
                    showingSoftSignQuiz = true
                } label: {
                    Label(ru ? "Пройти тест ь / ъ (6 вопросов)" : "开始 ь / ъ 听辨小测（6 题 · 错题可重练）", systemImage: "ear.badge.checkmark")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("phonics.softSignQuiz")
            }

            Section(ru ? "Аудирование: выберите слог (локальная озвучка)" : "听音二选一（仅本机朗读）") {
                let pq = RussianToolsEngine.phonicsListeningPairs[pairQuizIndex % RussianToolsEngine.phonicsListeningPairs.count]
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(ru ? "Пара \(pairQuizIndex + 1)/\(RussianToolsEngine.phonicsListeningPairs.count)" : "第 \(pairQuizIndex + 1)/\(RussianToolsEngine.phonicsListeningPairs.count) 组")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                _ = speech.speakRussian(pq.target, lineID: pq.id, rate: 0.34, ru: ru)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                            } label: {
                                Text("0.7×")
                                    .font(.caption.bold().monospacedDigit())
                                    .foregroundStyle(.orange)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(Color.orange.opacity(0.14), in: Capsule())
                            }
                            .buttonStyle(.plain)

                            Button {
                                _ = speech.speakRussian(pq.target, lineID: pq.id, rate: 0.44, ru: ru)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                            } label: {
                                Label(ru ? "Слушать" : "听发音", systemImage: "speaker.wave.2.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }

                    HStack(spacing: 12) {
                        Button(pq.left) { pairQuizPickedLeft = true }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.bordered)
                            .tint(pairQuizPickedLeft == nil ? .primary : (pq.correctIsLeft ? .green : (pairQuizPickedLeft == true ? .red : .secondary)))
                        Button(pq.right) { pairQuizPickedLeft = false }
                            .frame(maxWidth: .infinity)
                            .buttonStyle(.bordered)
                            .tint(pairQuizPickedLeft == nil ? .primary : (!pq.correctIsLeft ? .green : (pairQuizPickedLeft == false ? .red : .secondary)))
                    }

                    if let pickedLeft = pairQuizPickedLeft {
                        let ok = pickedLeft == pq.correctIsLeft
                        Text((ok ? (ru ? "Верно! " : "辨音正确！") : (ru ? "Ответ: \(pq.target). " : "正确答案：\(pq.target)。")) + pq.noteZh)
                            .font(.caption)
                            .foregroundStyle(ok ? .green : .orange)
                        Button(ru ? "Следующая пара" : "下一组辨音") {
                            pairQuizPickedLeft = nil
                            pairQuizIndex = (pairQuizIndex + 1) % RussianToolsEngine.phonicsListeningPairs.count
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Звонкие и глухие согласные" : "清浊辅音成对辨音") {
                ForEach(RussianToolsEngine.voicedVoicelessPairs, id: \.voiced) { pair in
                    HStack {
                        Text("\(pair.voiced.uppercased()) / \(pair.voiceless.uppercased())")
                            .font(.headline.monospaced())
                            .frame(width: 56, alignment: .leading)
                        VStack(alignment: .leading) {
                            Text(pair.exampleRu).font(.body)
                            Text(pair.exampleZh).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            _ = speech.speakRussian(pair.exampleRu, ru: ru)
                        } label: {
                            Image(systemName: "speaker.wave.2")
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Письмо и чтение" : "书写与拼读")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.phonics")
        .sheet(isPresented: $showingSoftSignQuiz) {
            SoftSignQuizSheet(ru: ru)
        }
        .onAppear {
            if let saved = WritingPhonicsProgressStore.loadLastLetterID(),
               let idx = traceLetters.firstIndex(of: saved) {
                traceIndex = idx
            }
        }
        .onDisappear { speech.stop() }
    }
}

// MARK: - 2. typing (俄语打字)

struct RussianTypingView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var selectedStageIndex: Int = 0
    @State private var promptIndex: Int = 0
    @State private var typed: String = ""
    @State private var completedCount: Int = 0
    @State private var comboCount: Int = 0
    @State private var totalCharsCompleted: Int = 0
    @State private var startedAt: Date? = nil
    @State private var bestCPM: Int = RussianToolsEngine.loadBestTypingCPM()
    @State private var recentSpeeds: [TypingSpeedRecord] = TypingRecentSpeedsStore.load()
    @State private var showFingerZones: Bool = true
    @State private var autoAdvanceOnMatch: Bool = true

    // 60s speed sprint challenge timer
    @State private var sprintActive: Bool = false
    @State private var sprintRemaining: Int = 60
    @State private var sprintFinishedBanner: Bool = false
    private let sprintTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var stages: [RussianTypingStage] { RussianTypingCurriculum.stages }

    private var currentStage: RussianTypingStage {
        stages[selectedStageIndex % max(stages.count, 1)]
    }

    private var currentPrompt: RussianTypingPrompt {
        let list = currentStage.prompts
        return list[promptIndex % max(list.count, 1)]
    }

    private var charsPerMinute: Int {
        guard let startedAt, totalCharsCompleted > 0 else { return 0 }
        return RussianToolsEngine.computeCharactersPerMinute(
            charCount: totalCharsCompleted,
            elapsedSeconds: Date().timeIntervalSince(startedAt)
        )
    }

    private var wpm: Int {
        RussianTypingCurriculum.tier(forCPM: charsPerMinute).wpm
    }

    var body: some View {
        let target = currentPrompt
        let eval = RussianToolsEngine.evaluateTyping(target: target.russian, typed: typed)
        let nextKey = RussianTypingCurriculum.nextExpectedKey(target: target.russian, typed: typed)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                stagePickerStrip
                hudMetricsCard(eval: eval)
                if sprintFinishedBanner {
                    sprintSummaryBanner
                }
                promptPracticeCard(target: target, eval: eval)
                fingerGuideKeyboardCard(nextKey: nextKey)
                recentHistoryCard
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle(ru ? "Набор текста · ЙЦУКЕН" : "俄语打字闯关 · ЙЦУКЕН")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.typing")
        .onAppear {
            bestCPM = RussianToolsEngine.loadBestTypingCPM()
            recentSpeeds = TypingRecentSpeedsStore.load()
        }
        .onReceive(sprintTimer) { _ in
            guard sprintActive else { return }
            if sprintRemaining > 1 {
                sprintRemaining -= 1
            } else {
                sprintRemaining = 0
                sprintActive = false
                sprintFinishedBanner = true
                recordCurrentSpeedIfPossible()
            }
        }
    }

    // MARK: - Subviews

    private var stagePickerStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(stages.enumerated()), id: \.element.id) { idx, stage in
                    let active = idx == selectedStageIndex
                    Button {
                        selectedStageIndex = idx
                        promptIndex = 0
                        typed = ""
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(stage.title(ru: ru))
                                .font(.caption.weight(.bold))
                            Text(stage.badge(ru: ru))
                                .font(.caption2)
                                .opacity(0.85)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            active ? Color("PangyiAccent") : Color(uiColor: .secondarySystemGroupedBackground),
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous)
                        )
                        .foregroundStyle(active ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func hudMetricsCard(eval: TypingEvaluation) -> some View {
        let tier = RussianTypingCurriculum.tier(forCPM: max(charsPerMinute, bestCPM))
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                metricTile(
                    title: ru ? "Скорость" : "实时字/分",
                    value: "\(charsPerMinute)",
                    sub: "\(wpm) WPM",
                    tint: Color("PangyiAccent")
                )
                metricTile(
                    title: ru ? "Точность" : "准确率",
                    value: "\(typed.isEmpty ? 100 : eval.accuracyPercent)%",
                    sub: ru ? "Серия \(comboCount)" : "🔥 连击 \(comboCount)",
                    tint: eval.accuracyPercent >= 85 || typed.isEmpty ? .green : .orange
                )
                metricTile(
                    title: ru ? "Рекорд" : "本机最佳",
                    value: "\(bestCPM)",
                    sub: tier.title(ru: ru),
                    tint: .purple
                )
            }

            HStack(spacing: 10) {
                Button {
                    if sprintActive {
                        sprintActive = false
                    } else {
                        sprintRemaining = 60
                        sprintActive = true
                        sprintFinishedBanner = false
                        totalCharsCompleted = 0
                        completedCount = 0
                        comboCount = 0
                        startedAt = Date()
                        typed = ""
                    }
                } label: {
                    Label(
                        sprintActive
                            ? (ru ? "Спринт: \(sprintRemaining)с (стоп)" : "60秒冲刺中 · 剩余 \(sprintRemaining)s")
                            : (ru ? "60с спринт" : "开启 60 秒极速冲刺"),
                        systemImage: sprintActive ? "timer" : "bolt.fill"
                    )
                    .font(.caption.weight(.bold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        (sprintActive ? Color.red : Color.orange).opacity(0.14),
                        in: Capsule()
                    )
                    .foregroundStyle(sprintActive ? .red : .orange)
                }
                .buttonStyle(.plain)

                Spacer()

                Toggle(isOn: $showFingerZones) {
                    Text(ru ? "Пальцы" : "指法色区")
                        .font(.caption.weight(.semibold))
                }
                .toggleStyle(.button)
                .tint(Color("PangyiAccent"))
                .controlSize(.mini)
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func metricTile(title: String, value: String, sub: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title3.bold().monospacedDigit())
                .foregroundStyle(tint)
            Text(sub)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var sprintSummaryBanner: some View {
        let tier = RussianTypingCurriculum.tier(forCPM: charsPerMinute)
        return HStack(spacing: 12) {
            Image(systemName: tier.symbol)
                .font(.title2)
                .foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 2) {
                Text(ru ? "60с спринт завершён!" : "60 秒极速冲刺完成！")
                    .font(.subheadline.bold())
                Text(ru ? "Итог: \(charsPerMinute) зн/мин (\(tier.wpm) WPM) · \(completedCount) слов" : "本次成绩：\(charsPerMinute) 字/分（\(tier.wpm) WPM）· 完成 \(completedCount) 题 · \(tier.title(ru: false))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(12)
        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func promptPracticeCard(target: RussianTypingPrompt, eval: TypingEvaluation) -> some View {
        let safeIdx = promptIndex % max(currentStage.prompts.count, 1)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(ru ? "Задание \(safeIdx + 1)/\(currentStage.prompts.count)" : "第 \(safeIdx + 1)/\(currentStage.prompts.count) 题 · \(currentStage.badge(ru: false))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button {
                    _ = speech.speakRussian(target.russian, ru: ru)
                } label: {
                    Label(ru ? "Озвучить" : "朗读", systemImage: "speaker.wave.2.fill")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .buttonStyle(.plain)
            }

            // Live character-by-character visual diff
            highlightedTargetText(target: target.russian, typed: typed)
                .font(.system(size: target.russian.count > 24 ? 20 : 28, weight: .bold, design: .rounded))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Text(target.stressed)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color("PangyiAccent"))
                Text("·")
                    .foregroundStyle(.secondary)
                Text(target.chinese)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let hint = target.hint {
                Text("💡 " + hint)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            TextField(ru ? "Введите текст (клавиатура ЙЦУКЕН)" : "可用系统俄语键盘或点击下方键位输入", text: $typed)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onChange(of: typed) { _, newValue in
                    if startedAt == nil && !newValue.isEmpty {
                        startedAt = Date()
                    }
                    let check = RussianToolsEngine.evaluateTyping(target: target.russian, typed: newValue)
                    if check.isComplete && autoAdvanceOnMatch {
                        advanceAfterCompletion(target: target)
                    }
                }

            HStack {
                if eval.isComplete {
                    Label(ru ? "Совпало! 100%" : "完全正确！", systemImage: "checkmark.circle.fill")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                } else if !typed.isEmpty {
                    Text(ru ? "Совпадение: \(eval.matchedPrefixCount)/\(eval.totalTargetCount)" : "已匹配 \(eval.matchedPrefixCount)/\(eval.totalTargetCount) 字符")
                        .font(.caption)
                        .foregroundStyle(eval.accuracyPercent >= 80 ? .blue : .orange)
                } else {
                    Text(currentStage.subtitle(ru: ru))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button(ru ? "Дальше" : "下一题") {
                    if eval.isComplete {
                        advanceAfterCompletion(target: target)
                    } else {
                        comboCount = 0
                        typed = ""
                        promptIndex = (safeIdx + 1) % currentStage.prompts.count
                    }
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
        }
        .padding(14)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func highlightedTargetText(target: String, typed: String) -> Text {
        let tChars = Array(target)
        let uChars = Array(typed)
        var result = Text("")
        for i in 0..<tChars.count {
            let ch = String(tChars[i])
            if i < uChars.count {
                let matched = String(uChars[i]).lowercased() == ch.lowercased()
                result = result + Text(ch)
                    .foregroundColor(matched ? .green : .red)
                    .underline(!matched, color: .red)
            } else if i == uChars.count {
                result = result + Text(ch)
                    .foregroundColor(Color("PangyiAccent"))
                    .underline(true, color: Color("PangyiAccent"))
            } else {
                result = result + Text(ch).foregroundColor(.primary)
            }
        }
        return result
    }

    private func fingerGuideKeyboardCard(nextKey: String?) -> some View {
        let nextFinger = nextKey.map { RussianTypingCurriculum.finger(for: $0) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                if let nextKey, let nextFinger {
                    let displayKey = nextKey == " " ? (ru ? "ПРОБЕЛ" : "空格") : nextKey.uppercased()
                    Label(
                        ru ? "Следующая: «\(displayKey)» · \(nextFinger.label(ru: true))" : "下一个键：「\(displayKey)」· \(nextFinger.label(ru: false))",
                        systemImage: "hand.point.up.left.fill"
                    )
                    .font(.caption.weight(.bold))
                    .foregroundStyle(fingerColor(nextFinger))
                } else {
                    Label(ru ? "Раскладка ЙЦУКЕН" : "标准俄语 ЙЦУКЕН 虚拟键盘（支持指法高亮）", systemImage: "keyboard")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            VStack(spacing: 5) {
                ForEach(RussianTypingCurriculum.keyboardRows, id: \.self) { row in
                    HStack(spacing: 3) {
                        ForEach(row, id: \.self) { key in
                            keyButton(key: key, isNext: nextKey == key)
                        }
                    }
                }
                HStack(spacing: 8) {
                    let isSpaceNext = nextKey == " "
                    Button {
                        typed.append(" ")
                    } label: {
                        Text(ru ? "Пробел" : "空格 (Space)")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(
                                isSpaceNext ? Color("PangyiAccent") : Color.secondary.opacity(0.14),
                                in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                            )
                            .foregroundStyle(isSpaceNext ? .white : .primary)
                    }
                    .buttonStyle(.plain)

                    Button {
                        if !typed.isEmpty { typed.removeLast() }
                    } label: {
                        Label(ru ? "Удалить" : "退格", systemImage: "delete.left")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 14)
                            .frame(minHeight: 34)
                            .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func keyButton(key: String, isNext: Bool) -> some View {
        let finger = RussianTypingCurriculum.finger(for: key)
        let bg: Color = {
            if isNext { return Color("PangyiAccent") }
            if showFingerZones { return fingerColor(finger).opacity(0.15) }
            return Color.secondary.opacity(0.12)
        }()
        return Button {
            if AppPreferencesStore.load().hapticsEnabled {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
            typed.append(key)
        } label: {
            Text(key)
                .font(.system(size: 13, weight: isNext ? .bold : .medium, design: .monospaced))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(bg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(isNext ? Color("PangyiAccent") : Color.clear, lineWidth: 1.5)
                )
                .foregroundStyle(isNext ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    private func fingerColor(_ finger: RussianKeyFinger) -> Color {
        switch finger {
        case .leftPinky, .rightPinky: return .pink
        case .leftRing, .rightRing: return .orange
        case .leftMiddle, .rightMiddle: return .teal
        case .leftIndex: return .blue
        case .rightIndex: return .indigo
        case .thumb: return Color("PangyiAccent")
        }
    }

    private var recentHistoryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(ru ? "Последние замеры (зн/мин)" : "最近打字记录（字/分 · 仅本机）")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if bestCPM > 0 {
                    Text(ru ? "Рекорд: \(bestCPM)" : "最佳 \(bestCPM) 字/分")
                        .font(.caption.bold().monospacedDigit())
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }
            if recentSpeeds.isEmpty {
                Text(ru ? "Записей набора пока нет." : "完成任意一题后，速度记录会自动保存在本机。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(recentSpeeds.prefix(10).enumerated()), id: \.element.id) { idx, rec in
                            VStack(spacing: 2) {
                                Text("#\(idx + 1)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text("\(rec.cpm)")
                                    .font(.subheadline.bold().monospacedDigit())
                                    .foregroundStyle(.primary)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func advanceAfterCompletion(target: RussianTypingPrompt) {
        if AppPreferencesStore.load().hapticsEnabled {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
        completedCount += 1
        comboCount += 1
        totalCharsCompleted += target.russian.count
        _ = speech.speakRussian(target.russian, ru: ru)
        recordCurrentSpeedIfPossible()
        typed = ""
        promptIndex = (promptIndex + 1) % max(currentStage.prompts.count, 1)
    }

    private func recordCurrentSpeedIfPossible() {
        guard let startedAt, totalCharsCompleted > 0 else { return }
        let cpm = RussianToolsEngine.computeCharactersPerMinute(
            charCount: totalCharsCompleted,
            elapsedSeconds: Date().timeIntervalSince(startedAt)
        )
        bestCPM = RussianToolsEngine.updateBestTypingCPM(cpm)
        recentSpeeds = TypingRecentSpeedsStore.record(cpm: cpm)
    }
}

// MARK: - 3. cursive (手写体预览：仅用系统字体，不内置外部字体文件)

struct CursivePreviewView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var sampleText = HandwritingDraftStore.load() ?? "Привет, мир! Шиншилла и лилия."
    @State private var fontSize: Double = 32
    @State private var previewImage: UIImage?
    private let cursivePresets = ["шиншилла", "лилия", "дым и дом", "привет, мир!", "Москва"]

    var body: some View {
        List {
            Section {
                Text(ru ? "Предпросмотр курсивного начертания с системным шрифтом iOS (без сторонних файлов шрифтов)." : "使用 iOS 系统衬线斜体模拟俄语手写体倾斜风格，不内置第三方字体文件。重点留意 т/г/д/и/ш 的手写形态差异。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section(ru ? "Введите русский текст" : "输入俄语文本") {
                TextField(ru ? "Русский текст…" : "输入任意俄语单词或句子…", text: $sampleText, axis: .vertical)
                    .lineLimit(2...4)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(cursivePresets, id: \.self) { preset in
                            Button(preset) {
                                sampleText = preset
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                            }
                            .font(.caption.weight(.medium))
                            .buttonStyle(.bordered)
                        }
                    }
                }
                HStack {
                    Text(ru ? "Размер" : "字号").font(.caption)
                    Slider(value: $fontSize, in: 22...48, step: 2)
                    Text("\(Int(fontSize))pt").font(.caption.monospacedDigit())
                    Button {
                        _ = speech.speakRussian(sampleText, ru: ru)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                    } label: {
                        Image(systemName: "speaker.wave.2.fill")
                            .font(.caption.bold())
                            .foregroundStyle(Color("PangyiAccent"))
                            .padding(7)
                            .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .disabled(sampleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section(ru ? "Печатный и курсивный вид" : "印刷体与手写斜体对照") {
                if sampleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ru ? "Сначала введите русский текст, чтобы увидеть курсив." : "先输入俄语，再预览手写体")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 12) {
                    Text(ru ? "Печатный:" : "印刷体：").font(.caption).foregroundStyle(.secondary)
                    Text(sampleText).font(.system(size: max(18, fontSize - 8)))
                    Divider()
                    Text(ru ? "Курсив (системный шрифт):" : "手写斜体预览（系统字体）：").font(.caption).foregroundStyle(.secondary)
                    Text(sampleText)
                        .font(.system(size: fontSize, weight: .regular, design: .serif).italic())
                        .foregroundStyle(Color("PangyiAccent"))

                    Button {
                        let card = VStack(alignment: .leading, spacing: 8) {
                            Text(sampleText)
                                .font(.system(size: fontSize, weight: .regular, design: .serif).italic())
                                .foregroundStyle(Color("PangyiAccent"))
                            Text(ru ? "Локальный предпросмотр Pangyi" : "旁译本机手写预览（未上传）")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(16)
                        .background(Color(.systemBackground))
                        let renderer = ImageRenderer(content: card)
                        renderer.scale = 2.0
                        previewImage = renderer.uiImage
                    } label: {
                        Label(ru ? "Сформировать картинку текущей строки" : "生成当前行图片预览（仅本机）", systemImage: "photo.on.rectangle")
                            .font(.caption)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(sampleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let previewImage {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ru ? "Изображение готово (только в приложении, не загружается):" : "已生成本机预览图（仅保存在当前页面，不上传、不申请联网权限）：")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            Image(uiImage: previewImage)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            Section(ru ? "Частые путаницы в прописи" : "高频易混手写体对照（重点避坑）") {
                ForEach(RussianToolsEngine.cursiveConfusions) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.printLetter).font(.headline)
                            Text("→").foregroundStyle(.secondary)
                            Text(item.printLetter)
                                .font(.system(size: 22, weight: .regular, design: .serif).italic())
                                .foregroundStyle(Color("PangyiAccent"))
                            Spacer()
                            Text(item.cursiveLookalike)
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                        Text(ru ? item.noteRu : item.noteZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Пропись" : "手写体预览")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.cursive")
        .onChange(of: sampleText) { _, newValue in
            if newValue.count > HandwritingDraftStore.maxLength {
                sampleText = String(newValue.prefix(HandwritingDraftStore.maxLength))
            }
            HandwritingDraftStore.save(sampleText)
        }
    }
}

// MARK: - 4. names (姓名音译)

struct NameTransliterationView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var pinyinInput = "Li Ming"
    @State private var recentNames: [String] = NameTransliterationHistoryStore.load()
    @State private var copiedRussianName = false

    private let presets = ["Li Ming", "Wang Fang", "Zhang Wei", "Chen Jing", "Lin Xiao"]

    var body: some View {
        let russianName = RussianToolsEngine.transliteratePinyinName(pinyinInput)
        List {
            Section(ru ? "Введите имя пиньинь (через пробел)" : "输入中文姓名拼音（以空格分隔音节）") {
                HStack {
                    TextField("Li Ming", text: $pinyinInput)
                        .textInputAutocapitalization(.words)
                        .autocorrectionDisabled()
                        .onSubmit {
                            recentNames = NameTransliterationHistoryStore.record(pinyinInput)
                        }
                    Button(ru ? "Сохранить" : "记录") {
                        recentNames = NameTransliterationHistoryStore.record(pinyinInput)
                    }
                    .buttonStyle(.bordered)
                    .font(.caption)
                    .disabled(pinyinInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if !recentNames.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text(ru ? "Недавние:" : "最近查询：")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            ForEach(recentNames, id: \.self) { item in
                                HStack(spacing: 4) {
                                    Button(item) {
                                        pinyinInput = item
                                        recentNames = NameTransliterationHistoryStore.record(item)
                                    }
                                    .font(.caption)
                                    Button {
                                        recentNames = NameTransliterationHistoryStore.remove(item)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Color.secondary.opacity(0.12), in: Capsule())
                            }
                        }
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { p in
                            Button(p) { pinyinInput = p }.buttonStyle(.bordered).font(.caption)
                        }
                    }
                }
            }

            Section(ru ? "Транскрипция по системе Палладия" : "帕拉季标准俄文音译 & 专属俄语名片") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(russianName.isEmpty ? "—" : russianName)
                                .font(.title2.bold())
                                .textSelection(.enabled)
                            if !russianName.isEmpty {
                                Text(russianName)
                                    .font(.system(size: 26, weight: .regular, design: .serif).italic())
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                        }
                        Spacer()
                        if !russianName.isEmpty {
                            Button {
                                UIPasteboard.general.string = russianName
                                copiedRussianName = true
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                            } label: {
                                Image(systemName: copiedRussianName ? "checkmark" : "doc.on.doc")
                                    .foregroundStyle(copiedRussianName ? .green : .primary)
                            }
                            .buttonStyle(.bordered)
                            .accessibilityLabel(ru ? "Копировать" : "复制")

                            Button {
                                recentNames = NameTransliterationHistoryStore.record(pinyinInput)
                                _ = speech.speakRussian(russianName, ru: ru)
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                            } label: {
                                Label(ru ? "Озвучить" : "试听", systemImage: "speaker.wave.2.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }

                    if !russianName.isEmpty {
                        Button {
                            let intro = "Меня зовут \(russianName)."
                            _ = speech.speakRussian(intro, ru: ru)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "person.wave.2.fill")
                                    .foregroundStyle(Color("PangyiAccent"))
                                Text(ru ? "Меня зовут \(russianName)." : "俄语自我介绍：Меня зовут \(russianName).")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text(ru ? "Слушать" : "试听整句")
                                    .font(.caption2.bold())
                                    .foregroundStyle(Color("PangyiAccent"))
                            }
                            .padding(10)
                            .background(Color("PangyiAccent").opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Частые китайские фамилии" : "常见中文姓氏标准俄文速查（点击填入）") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110))], spacing: 8) {
                    ForEach(RussianToolsEngine.commonChineseSurnames) { s in
                        Button {
                            pinyinInput = s.pinyin
                            recentNames = NameTransliterationHistoryStore.record(s.hanzi)
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(s.hanzi) · \(s.russian)").font(.subheadline.weight(.semibold))
                                Text(s.pinyin).font(.caption2).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }

            Section(ru ? "Двусложные имена и составные фамилии (8 примеров)" : "双字名与复姓原创示例（8 组）") {
                ForEach(RussianToolsEngine.compoundAndGivenNameExamples) { ex in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("\(ex.chinese) → \(ex.russian)")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Button {
                                _ = speech.speakRussian(ex.russian, lineID: ex.id, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                            .buttonStyle(.borderless)
                        }
                        Text(ex.noteZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Транскрипция имён" : "姓名音译")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.names")
        .onDisappear { speech.stop() }
    }
}

// MARK: - 5. dialects (方言地图：只对比读音说明，不提供虚假地区录音库)

struct DialectsMapView: View {
    let ru: Bool
    var store: StudyRepository? = nil
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var savedDialectIDs: Set<String> = []

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Учебная иллюстрация (текст + локальный синтез речи устройства), а не полевые записи региональных говоров." : "说明：本页为教学示意（文字对照 + 本机系统朗读），不是实地录音，也不提供虚假的地区录音库。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "map.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }
            }

            Section(ru ? "Сравнение \(RussianToolsEngine.dialectWordComparisons.count) слов по говорам" : "\(RussianToolsEngine.dialectWordComparisons.count) 个常用词的地区读法对照") {
                ForEach(RussianToolsEngine.dialectWordComparisons) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.wordRu).font(.headline)
                            Text(item.meaningZh).font(.subheadline).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                _ = speech.speakRussian(RussianTextProcessor.stripAcuteAccents(from: item.wordRu), lineID: item.id, rate: 0.44, ru: ru)
                            } label: {
                                Label(ru ? "Слушать" : "本机朗读", systemImage: "speaker.wave.2.fill")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                        Text("\(ru ? "Литературная норма:" : "标准读法：") \(item.standardReadZh)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text("\(ru ? "Региональная черта:" : "地区特点（\(item.regionTagZh)）：") \(item.regionalReadZh)")
                        if let store {
                            let favID = "dialect:\(item.id)"
                            let isSaved = savedDialectIDs.contains(favID) || store.contains(id: favID)
                            Button {
                                store.upsertFavorite(StudyItem(
                                    id: favID,
                                    kind: .sentence,
                                    russianText: RussianTextProcessor.stripAcuteAccents(from: item.wordRu),
                                    stressedText: item.wordRu,
                                    chineseMeaning: "\(item.meaningZh)（\(item.regionTagZh)：\(item.regionalReadZh)）"
                                ))
                                savedDialectIDs.insert(favID)
                            } label: {
                                Label(isSaved ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏为句子"), systemImage: isSaved ? "star.fill" : "star")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            ForEach(RussianToolsEngine.dialectNotes) { note in
                Section(ru ? note.regionRu : note.regionZh) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(ru ? note.featureRu : note.featureZh).font(.headline)
                        Text("\(ru ? "Пример:" : "对照例词：") \(note.sampleWord)")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color("PangyiAccent"))
                        Text(note.standardNoteZh).font(.footnote).foregroundStyle(.secondary)
                        Text(note.dialectNoteZh).font(.footnote)
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle(ru ? "Карта говоров" : "方言地图")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.dialects")
        .onDisappear { speech.stop() }
    }
}

// MARK: - 6. transcription (音标与音节)

struct TranscriptionSyllablesView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var wordInput = "молоко\u{0301}"

    var body: some View {
        let syllables = RussianToolsEngine.splitSyllables(wordInput)
        let ipa = RussianToolsEngine.roughIPA(wordInput)

        List {
            Section(ru ? "Введите русское слово (можно с ударением)" : "输入俄语单词（可带 U+0301 重音）") {
                TextField("молоко\u{0301}", text: $wordInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack(spacing: 8) {
                    ForEach(["молоко\u{0301}", "университе\u{0301}т", "спаси\u{0301}бо", "ёлка"], id: \.self) { w in
                        Button(w) { wordInput = w }.buttonStyle(.bordered).font(.caption)
                    }
                }
            }

            Section(ru ? "Слоги и транскрипция (нажмите слог для озвучки)" : "音节切分与近似 IPA 音标（点击单个音节可朗读）") {
                if syllables.isEmpty {
                    HStack {
                        Text(ru ? "Слоги:" : "音节：").foregroundStyle(.secondary)
                        Text("—").font(.headline)
                    }
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            Text(ru ? "Слоги:" : "音节：").foregroundStyle(.secondary)
                            ForEach(Array(syllables.enumerated()), id: \.offset) { idx, syl in
                                Button {
                                    _ = speech.speakRussian(syl, lineID: "syl-\(idx)-\(syl)", rate: 0.42, ru: ru)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(syl).font(.headline)
                                        Image(systemName: "speaker.wave.2").font(.caption2)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                    .foregroundStyle(.primary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                HStack {
                    Text("IPA:").foregroundStyle(.secondary)
                    Text(ipa.isEmpty ? "—" : ipa)
                        .font(.headline.monospaced())
                        .foregroundStyle(Color("PangyiAccent"))
                    Spacer()
                    if !wordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            _ = speech.speakRussian(wordInput, ru: ru)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
            Section(ru ? "Правила редукции и оглушения" : "元音弱化与辅音清浊化高频规律") {
                ForEach(RussianToolsEngine.phoneticReductionExamples) { ex in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(ex.word).font(.headline)
                            Text(ex.ipa).font(.subheadline.monospaced()).foregroundStyle(Color("PangyiAccent"))
                            Spacer()
                            Button {
                                wordInput = ex.word
                                _ = speech.speakRussian(ex.word, lineID: ex.id, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                            .buttonStyle(.borderless)
                        }
                        Text(ru ? ex.ruleRu : ex.ruleZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Транскрипция и слоги" : "音标与音节")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.transcription")
        .onDisappear { speech.stop() }
    }
}


private struct SoftSignQuizSheet: View {
    let ru: Bool
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var questions: [SoftSignQuizQuestion] = []
    @State private var index = 0
    @State private var picked: Int? = nil
    @State private var score = 0
    @State private var finished = false
    @State private var wrongOnly = false
    @State private var savedWrongIDs: [String] = SoftSignWrongStore.load()

    var body: some View {
        NavigationStack {
            List {
                if !savedWrongIDs.isEmpty && !finished {
                    Section {
                        Toggle(ru ? "Только прошлые ошибки (\(savedWrongIDs.count))" : "只练错题（\(savedWrongIDs.count) 题）", isOn: $wrongOnly)
                            .onChange(of: wrongOnly) { _, _ in reloadQuestions() }
                    }
                }
                if finished {
                    Section {
                        Text(ru ? "Итог: \(score)/\(questions.count)" : "软音符号听辨完成：答对 \(score) / \(questions.count) 题")
                            .font(.headline)
                        Button(ru ? "Начать заново" : "重新开始") { reloadQuestions() }
                            .buttonStyle(.borderedProminent)
                    }
                } else if questions.indices.contains(index) {
                    let q = questions[index]
                    Section(ru ? "Вопрос \(index + 1)/\(questions.count)" : "第 \(index + 1)/\(questions.count) 题") {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(q.maskedWord).font(.title2.bold()).foregroundStyle(.primary)
                                Text(q.meaningZh).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                _ = speech.speakRussian(q.fullWord, lineID: q.id, rate: 0.42, ru: ru)
                            } label: {
                                Label(ru ? "Слушать" : "听读", systemImage: "speaker.wave.2.fill").font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                        ForEach(Array(q.options.enumerated()), id: \.offset) { optIdx, opt in
                            let answered = picked != nil
                            let isRight = optIdx == q.correctIndex
                            let isPicked = picked == optIdx
                            Button {
                                guard picked == nil else { return }
                                picked = optIdx
                                if isRight {
                                    score += 1
                                    savedWrongIDs = SoftSignWrongStore.remove(questionID: q.id)
                                } else {
                                    savedWrongIDs = SoftSignWrongStore.recordWrong(questionID: q.id)
                                }
                            } label: {
                                HStack {
                                    Image(systemName: !answered ? "circle" : (isRight ? "checkmark.circle.fill" : (isPicked ? "xmark.circle.fill" : "circle")))
                                        .foregroundStyle(!answered ? Color.secondary : (isRight ? Color.green : (isPicked ? Color.red : Color.secondary)))
                                    Text(opt).foregroundStyle(.primary)
                                    Spacer()
                                }
                                .padding(.vertical, 4)
                            }
                            .buttonStyle(.plain)
                        }
                        if picked != nil {
                            Text(q.explanationZh).font(.footnote).foregroundStyle(.secondary)
                            Button(index + 1 < questions.count ? (ru ? "Дальше" : "下一题") : (ru ? "Завершить" : "查看结果")) {
                                if index + 1 < questions.count {
                                    index += 1
                                    picked = nil
                                } else {
                                    finished = true
                                }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle(ru ? "Тест ь / ъ" : "软音符号听辨")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(ru ? "Закрыть" : "关闭") { dismiss() }
                }
            }
            .onAppear { reloadQuestions() }
            .onDisappear { speech.stop() }
        }
    }

    private func reloadQuestions() {
        let all = SoftSignQuizBuilder.buildQuestions(limit: 6)
        savedWrongIDs = SoftSignWrongStore.load()
        if wrongOnly && !savedWrongIDs.isEmpty {
            let set = Set(savedWrongIDs)
            let sub = all.filter { set.contains($0.id) }
            questions = sub.isEmpty ? all : sub
        } else {
            questions = all
        }
        index = 0
        picked = nil
        score = 0
        finished = false
    }
}
