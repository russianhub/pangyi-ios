import SwiftUI
import PangyiCore

// MARK: - 1. phonics (书写与拼读)

struct PhonicsPracticeView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var strokes: [[CGPoint]] = []
    @State private var currentStroke: [CGPoint] = []
    @State private var traceIndex = 0

    private let traceLetters = ["А а", "Б б", "Д д", "Ж ж", "Й й", "Ф ф", "Щ щ", "Я я"]
    private let syllables = ["ма", "мя", "ба", "па", "да", "та", "жа", "ша", "за", "са", "но", "нё"]

    var body: some View {
        List {
            Section(ru ? "Пропись на экране" : "字母描写练习（手指临摹）") {
                HStack {
                    Text(traceLetters[traceIndex]).font(.title2.bold())
                    Spacer()
                    Button(ru ? "Следующая" : "换一字母") {
                        traceIndex = (traceIndex + 1) % traceLetters.count
                        strokes.removeAll()
                    }
                    .buttonStyle(.bordered)
                    Button(ru ? "Очистить" : "清空画板") {
                        strokes.removeAll()
                        currentStroke.removeAll()
                    }
                    .buttonStyle(.bordered)
                }

                ZStack {
                    Text(traceLetters[traceIndex])
                        .font(.system(size: 84, weight: .light, design: .serif))
                        .foregroundStyle(Color.secondary.opacity(0.18))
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
                        Button(syl) {
                            _ = speech.speakRussian(syl, ru: ru)
                        }
                        .buttonStyle(.bordered)
                    }
                }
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
        .onDisappear { speech.stop() }
    }
}

// MARK: - 2. typing (俄语打字)

struct RussianTypingView: View {
    let ru: Bool
    @State private var index = 0
    @State private var typed = ""
    @State private var completedCount = 0

    private let prompts: [(ru: String, zh: String)] = [
        ("привет", "你好"),
        ("спасибо", "谢谢"),
        ("хорошо", "好的"),
        ("университет", "大学"),
        ("доброе утро", "早上好"),
        ("как дела", "近来如何")
    ]

    private let keyboardRows = [
        ["й", "ц", "у", "к", "е", "н", "г", "ш", "щ", "з", "х"],
        ["ф", "ы", "в", "а", "п", "р", "о", "л", "д", "ж", "э"],
        ["я", "ч", "с", "м", "и", "т", "ь", "б", "ю"]
    ]

    var body: some View {
        let target = prompts[index]
        let matched = RussianTextProcessor.normalizeRussianWord(typed) == RussianTextProcessor.normalizeRussianWord(target.ru)

        List {
            Section(ru ? "Задание \(index + 1)/\(prompts.count) · Выполнено: \(completedCount)" : "第 \(index + 1)/\(prompts.count) 词 · 已完成：\(completedCount)") {
                Text(target.ru).font(.title.bold())
                Text(target.zh).font(.subheadline).foregroundStyle(.secondary)

                TextField(ru ? "Наберите слово (клавиатура ЙЦУКЕН)" : "使用俄语键盘或下方键位输入", text: $typed)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                HStack {
                    if matched {
                        Label(ru ? "Совпало!" : "输入正确！", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Spacer()
                    Button(ru ? "Следующее" : "下一词") {
                        if matched { completedCount += 1 }
                        typed = ""
                        index = (index + 1) % prompts.count
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Section(ru ? "Раскладка ЙЦУКЕН (можно нажимать)" : "标准俄语 ЙЦУКЕН 键位参考（可点击输入）") {
                VStack(spacing: 6) {
                    ForEach(keyboardRows, id: \.self) { row in
                        HStack(spacing: 4) {
                            ForEach(row, id: \.self) { key in
                                Button(key) { typed.append(key) }
                                    .font(.caption.monospaced())
                                    .frame(maxWidth: .infinity, minHeight: 32)
                                    .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 6))
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    HStack {
                        Button(ru ? "Пробел" : "空格") { typed.append(" ") }.buttonStyle(.bordered)
                        Button(ru ? "Удалить" : "退格") { if !typed.isEmpty { typed.removeLast() } }.buttonStyle(.bordered)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle(ru ? "Набор текста" : "俄语打字")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.typing")
    }
}

// MARK: - 3. cursive (手写体预览：仅用系统字体，不内置外部字体文件)

struct CursivePreviewView: View {
    let ru: Bool
    @State private var sampleText = "Привет, мир! Шиншилла и лилия."
    @State private var fontSize: Double = 32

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
                HStack {
                    Text(ru ? "Размер" : "字号").font(.caption)
                    Slider(value: $fontSize, in: 22...48, step: 2)
                    Text("\(Int(fontSize))pt").font(.caption.monospacedDigit())
                }
            }

            Section(ru ? "Печатный и курсивный вид" : "印刷体与手写斜体对照") {
                VStack(alignment: .leading, spacing: 12) {
                    Text(ru ? "Печатный:" : "印刷体：").font(.caption).foregroundStyle(.secondary)
                    Text(sampleText).font(.system(size: max(18, fontSize - 8)))
                    Divider()
                    Text(ru ? "Курсив (системный шрифт):" : "手写斜体预览（系统字体）：").font(.caption).foregroundStyle(.secondary)
                    Text(sampleText)
                        .font(.system(size: fontSize, weight: .regular, design: .serif).italic())
                        .foregroundStyle(Color("PangyiAccent"))
                }
                .padding(.vertical, 6)
            }
        }
        .navigationTitle(ru ? "Пропись" : "手写体预览")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.cursive")
    }
}

// MARK: - 4. names (姓名音译)

struct NameTransliterationView: View {
    let ru: Bool
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var pinyinInput = "Li Ming"

    private let presets = ["Li Ming", "Wang Fang", "Zhang Wei", "Chen Jing", "Lin Xiao"]

    var body: some View {
        let russianName = RussianToolsEngine.transliteratePinyinName(pinyinInput)
        List {
            Section(ru ? "Введите имя пиньинь (через пробел)" : "输入中文姓名拼音（以空格分隔音节）") {
                TextField("Li Ming", text: $pinyinInput)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { p in
                            Button(p) { pinyinInput = p }.buttonStyle(.bordered).font(.caption)
                        }
                    }
                }
            }

            Section(ru ? "Транскрипция по системе Палладия" : "帕拉季标准俄文音译结果") {
                HStack {
                    Text(russianName.isEmpty ? "—" : russianName)
                        .font(.title2.bold())
                        .textSelection(.enabled)
                    Spacer()
                    if !russianName.isEmpty {
                        Button {
                            _ = speech.speakRussian(russianName, ru: ru)
                        } label: {
                            Label(ru ? "Озвучить" : "试听", systemImage: "speaker.wave.2.fill")
                                .font(.caption)
                        }
                        .buttonStyle(.borderedProminent)
                    }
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

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Текстовое сравнение особенностей русских говоров. Архив региональных записей не встроен — без поддельных аудиодорожек." : "本页仅展示原创编写的俄语主要方言读音规则说明（不提供虚假的地区录音库）。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "map.fill")
                        .foregroundStyle(Color("PangyiAccent"))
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

            Section(ru ? "Слоги и транскрипция" : "音节切分与近似 IPA 音标") {
                HStack {
                    Text(ru ? "Слоги:" : "音节：").foregroundStyle(.secondary)
                    Text(syllables.isEmpty ? "—" : syllables.joined(separator: " · "))
                        .font(.headline)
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
        }
        .navigationTitle(ru ? "Транскрипция и слоги" : "音标与音节")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.transcription")
        .onDisappear { speech.stop() }
    }
}
