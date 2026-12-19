import SwiftUI
import PhotosUI
import Vision
import PDFKit
import AVFoundation
import Speech
import UniformTypeIdentifiers
import UIKit
import PangyiCore

// MARK: - 1. camera (拍照翻译：本机 Vision 识别 -> 核对文字确认 -> 现有 /v1/translate)

struct CameraTranslateView: View {
    let ru: Bool
    let api: APIClient
    var store: StudyRepository? = nil
    var listening: ListeningSession? = nil

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var savedResult = false
    @State private var addedDictationSentences: Set<String> = []
    @State private var extractedText = PhotoOCRTextStore.load()
    @State private var sourceLanguage: Language = .russian
    @State private var translatedText: String?
    @State private var isOCRRunning = false
    @State private var isTranslating = false
    @State private var errorText: String?
    @State private var translateTask: Task<Void, Never>?

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Фото обрабатывается только на устройстве (Vision OCR) и не загружается. Проверьте текст и нажмите кнопку для перевода." : "拍照与图片文字提取仅在本机完成（原图绝不上传），请先核对识别出的文字，再点击确认按钮调用现有翻译接口。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "camera.viewfinder")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                PhotosPicker(selection: $selectedPhoto, matching: .images) {
                    Label(ru ? "Выбрать фото с текстом" : "选择图片进行本机识字", systemImage: "photo")
                }
                .onChange(of: selectedPhoto) { _, item in
                    guard let item else { return }
                    extractTextOnDevice(item: item)
                }

                Picker(ru ? "Направление" : "翻译方向", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)
            }

            Section(ru ? "Шаг 1 · Проверьте распознанный текст" : "第一步 · 核对并修改本机识别文字") {
                if isOCRRunning {
                    HStack {
                        ProgressView()
                        Text(ru ? "Распознавание на устройстве…" : "正在本机识别文字…").font(.footnote)
                    }
                }
                if extractedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ru ? "Распознанного текста пока нет: выберите фото или введите текст вручную." : "还没有识别文字，可以选一张图片或直接输入")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField(ru ? "Текст с фото появится здесь…" : "识别结果将显示在此，也可手动编辑…", text: $extractedText, axis: .vertical)
                    .lineLimit(3...6)
                if !extractedText.isEmpty {
                    HStack {
                        Button(ru ? "Убрать переносы" : "整理换行") {
                            extractedText = DocumentTextChunker.cleanupOCRText(extractedText)
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                        Spacer()
                        Button(ru ? "Очистить" : "清空") {
                            extractedText = ""
                            translatedText = nil
                            savedResult = false
                        }
                        .font(.caption)
                        .buttonStyle(.bordered)
                    }
                }

                HStack {
                    Button {
                        confirmTranslate()
                    } label: {
                        if isTranslating {
                            ProgressView()
                        } else {
                            Label(ru ? "Подтвердить и перевести" : "确认文字并翻译", systemImage: "checkmark.circle.fill")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isTranslating || extractedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if isTranslating {
                        Spacer()
                        Button(ru ? "Отмена" : "取消", role: .cancel) {
                            translateTask?.cancel()
                            isTranslating = false
                        }
                    }
                }
                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.orange)
                }
            }

            let ocrSentences = DocumentTextChunker.splitSentences(extractedText)
            if !ocrSentences.isEmpty, let listening {
                Section(ru ? "Отправить в диктант (\(ocrSentences.count))" : "切分句子 · 加入听写列表（\(ocrSentences.count) 句）") {
                    ForEach(Array(ocrSentences.enumerated()), id: \.offset) { idx, sentence in
                        let added = addedDictationSentences.contains(sentence)
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(idx + 1). \(sentence)")
                                .font(.subheadline)
                            Spacer()
                            Button {
                                let itemID = "cam-dic-\(RussianTextProcessor.stableIDHash(for: sentence))"
                                if !listening.customDictationItems.contains(where: { $0.id == itemID }) {
                                    listening.customDictationItems.insert(
                                        DictationItem(
                                            id: itemID,
                                            mode: .sentence,
                                            russianTarget: sentence,
                                            hintZh: translatedText ?? "来自拍照识字",
                                            hintRu: "Фраза с фото"
                                        ),
                                        at: 0
                                    )
                                }
                                addedDictationSentences.insert(sentence)
                            } label: {
                                Label(
                                    added ? (ru ? "Добавлено" : "已加入听写") : (ru ? "В диктант" : "加入听写列表"),
                                    systemImage: added ? "checkmark.circle.fill" : "plus.circle"
                                )
                                .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }

            if let translatedText {
                Section(ru ? "Перевод" : "翻译结果") {
                    Text(translatedText).textSelection(.enabled)
                    HStack {
                        Button {
                            UIPasteboard.general.string = translatedText
                        } label: {
                            Label(ru ? "Копировать" : "复制", systemImage: "doc.on.doc").font(.caption)
                        }
                        .buttonStyle(.bordered)
                        let ruLine = sourceLanguage == .russian ? extractedText : translatedText
                        let zhLine = sourceLanguage == .russian ? translatedText : extractedText
                        Button {
                            _ = speech.speakRussian(ruLine, ru: ru)
                        } label: {
                            Label(ru ? "Озвучить" : "朗读俄语", systemImage: "speaker.wave.2").font(.caption)
                        }
                        .buttonStyle(.bordered)
                        if let store {
                            Spacer()
                            Button {
                                store.upsertFavorite(StudyItem(
                                    id: "sentence:cam:\(RussianTextProcessor.stableIDHash(for: ruLine))",
                                    kind: .sentence,
                                    russianText: ruLine,
                                    chineseMeaning: zhLine
                                ))
                                savedResult = true
                            } label: {
                                Label(savedResult ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏"), systemImage: savedResult ? "star.fill" : "star")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Перевод по фото" : "拍照翻译")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.camera")
        .onChange(of: extractedText) { _, newValue in
            PhotoOCRTextStore.save(newValue)
        }
        .onDisappear { translateTask?.cancel() }
    }

    private func extractTextOnDevice(item: PhotosPickerItem) {
        isOCRRunning = true
        errorText = nil
        Task {
            defer { isOCRRunning = false }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data),
                  let cgImage = uiImage.cgImage else {
                errorText = ru ? "Не удалось открыть фото." : "无法读取所选图片。"
                return
            }
            let text = await Task.detached(priority: .userInitiated) { () -> String? in
                let req = VNRecognizeTextRequest()
                req.recognitionLevel = .accurate
                req.recognitionLanguages = ["ru-RU", "zh-Hans"]
                let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
                try? handler.perform([req])
                return (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
            }.value
            if let text, !text.isEmpty {
                let cleaned = DocumentTextChunker.cleanupOCRText(text)
                extractedText = String(cleaned.prefix(280))
            } else {
                errorText = ru ? "Текст не найден, введите вручную." : "未识别到文字，请手动输入。"
            }
        }
    }

    private func confirmTranslate() {
        let clean = extractedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        translateTask?.cancel()
        isTranslating = true
        errorText = nil
        let service = TranslationService(api: api)
        translateTask = Task {
            defer { isTranslating = false }
            do {
                let res = try await service.translateDetailed(clean, from: sourceLanguage)
                guard !Task.isCancelled else { return }
                switch res {
                case .success(let t): translatedText = t.translation
                case .failure(let diag): errorText = diag.label(ru: ru)
                }
            } catch is CancellationError {
                return
            } catch {
                errorText = ru ? "Ошибка перевода." : "翻译失败，请手动重试。"
            }
        }
    }
}

// MARK: - 2. alternatives (译文对照：直译 + 本地可解释规则意译，不另调模型)

struct TranslationAlternativesView: View {
    let ru: Bool
    let api: APIClient
    var store: StudyRepository? = nil

    @State private var sourceLanguage: Language = .russian
    @State private var savedIDs: Set<String> = []
    @State private var inputText = BilingualCompareDraftStore.load() ?? "Принесите, пожалуйста, тёплый чай."
    @State private var literalText = "请给我来一杯热茶。"
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var copiedIdiomatic = false
    @State private var isTranslating = false
    @State private var errorText: String?
    @State private var translateTask: Task<Void, Never>?

    private var comparison: AlternativeRewrite {
        TranslationAlternativesEngine.generate(
            source: inputText,
            literal: literalText,
            target: sourceLanguage.opposite
        )
    }

    var body: some View {
        List {
            Section {
                Text(ru ? "Сравнение буквального и свободного перевода. Свободный вариант строится локальными объяснимыми правилами без вызова новой облачной модели." : "译文对照：直译可由现有翻译接口确认获取（或手动输入），意译栏由本地可解释规则生成语气与表达改写，不另行调用云端模型。")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Picker(ru ? "Направление" : "方向", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)
            }

            Section(ru ? "Исходный текст" : "原文（确认后再调用翻译）") {
                TextField(ru ? "Введите фразу…" : "输入待对照的句子…", text: $inputText, axis: .vertical)
                    .lineLimit(2...4)
                Button {
                    confirmLiteralTranslation()
                } label: {
                    if isTranslating { ProgressView() }
                    else { Label(ru ? "Подтвердить и получить прямой перевод" : "确认原文并获取直译", systemImage: "arrow.left.arrow.right") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTranslating || inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if let errorText { Text(errorText).font(.footnote).foregroundStyle(.orange) }
            }

            Section(ru ? "Две колонки: прямой и свободный перевод" : "直译 vs 意译对照") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(ru ? "Прямой (буквальный)" : "直译栏")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.secondary)
                            Text(comparison.literal.isEmpty ? "—" : comparison.literal)
                                .font(.body)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))

                        VStack(alignment: .leading, spacing: 4) {
                            Text(ru ? "Свободный (правила)" : "意译栏（本地规则）")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(Color("PangyiAccent"))
                            Text(comparison.idiomatic.isEmpty ? "—" : comparison.idiomatic)
                                .font(.body)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(Color("PangyiAccent").opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                    }

                    HStack(spacing: 8) {
                        let ruLine = sourceLanguage == .russian ? inputText : comparison.idiomatic
                        Button {
                            _ = speech.speakRussian(ruLine, ru: ru)
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                        } label: {
                            Label(ru ? "Озвучить" : "朗读俄语", systemImage: "speaker.wave.2.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.bordered)
                        .disabled(ruLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Button {
                            _ = speech.speakRussian(ruLine, rate: 0.34, ru: ru)
                            #if canImport(UIKit)
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                        } label: {
                            Text("0.7×")
                                .font(.caption.bold().monospacedDigit())
                                .foregroundStyle(.orange)
                        }
                        .buttonStyle(.bordered)
                        .disabled(ruLine.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                        Spacer()

                        Button {
                            #if canImport(UIKit)
                            UIPasteboard.general.string = comparison.idiomatic.isEmpty ? comparison.literal : comparison.idiomatic
                            if AppPreferencesStore.load().hapticsEnabled {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                            #endif
                            copiedIdiomatic = true
                        } label: {
                            Label(
                                copiedIdiomatic ? (ru ? "Скопировано" : "已复制") : (ru ? "Копировать" : "复制意译"),
                                systemImage: copiedIdiomatic ? "checkmark" : "doc.on.doc"
                            )
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(copiedIdiomatic ? .green : Color("PangyiAccent"))
                        }
                        .buttonStyle(.bordered)
                        .disabled(comparison.idiomatic.isEmpty && comparison.literal.isEmpty)
                    }

                    ForEach(comparison.rules(ru: ru), id: \.self) { rule in
                        Label(rule, systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            let toneVariants = LocalTranslationAlternativesEngine.buildLocalVariants(
                sourceText: inputText,
                literalTranslation: literalText
            )
            if !toneVariants.isEmpty {
                Section(ru ? "Стили и оттенки (локальные таблицы)" : "本地语气对照（正式 / 口语 / 课堂 · 不调用云端模型）") {
                    ForEach(toneVariants) { variant in
                        let vRu = sourceLanguage == .russian ? inputText : variant.text
                        let vZh = sourceLanguage == .russian ? variant.text : inputText
                        let favID = "sentence:alt:\(variant.id):\(RussianTextProcessor.stableIDHash(for: vRu))"
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(variant.labelZh)
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                    .foregroundStyle(Color("PangyiAccent"))
                                Spacer()
                                if let store {
                                    Button {
                                        store.upsertFavorite(StudyItem(
                                            id: favID,
                                            kind: .sentence,
                                            russianText: vRu,
                                            chineseMeaning: vZh
                                        ))
                                        savedIDs.insert(favID)
                                    } label: {
                                        Label(
                                            savedIDs.contains(favID) ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏为句子"),
                                            systemImage: savedIDs.contains(favID) ? "star.fill" : "star"
                                        )
                                        .font(.caption2)
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            Text(variant.text).font(.body)
                            Text(variant.noteZh).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Варианты перевода" : "译文对照")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.alternatives")
        .onChange(of: inputText) { _, newValue in
            BilingualCompareDraftStore.save(newValue)
        }
        .onDisappear { translateTask?.cancel() }
    }

    private func confirmLiteralTranslation() {
        let clean = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        translateTask?.cancel()
        isTranslating = true
        errorText = nil
        let service = TranslationService(api: api)
        translateTask = Task {
            defer { isTranslating = false }
            do {
                let res = try await service.translateDetailed(clean, from: sourceLanguage)
                guard !Task.isCancelled else { return }
                switch res {
                case .success(let t): literalText = t.translation
                case .failure(let diag): errorText = diag.label(ru: ru)
                }
            } catch is CancellationError {
                return
            } catch {
                errorText = ru ? "Не удалось перевести." : "翻译失败，请手动重试。"
            }
        }
    }
}

// MARK: - 3. document (文档翻译：仅读用户当场选择的本地 TXT/MD/PDF，原文件不上传)

struct DocumentTranslateView: View {
    let ru: Bool
    let api: APIClient
    var store: StudyRepository? = nil
    var listening: ListeningSession? = nil

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var showingImporter = false
    @State private var savedChunk = false
    @State private var addedChunkDictation = false
    @State private var fileName = ""
    @State private var chunks: [String] = {
        let saved = DocumentDraftTextStore.load()
        return saved.isEmpty ? [] : [saved]
    }()
    @State private var selectedChunkIndex = DocumentConfirmedIndexStore.load() ?? 0
    @State private var lastConfirmedChunkIndex: Int? = DocumentConfirmedIndexStore.load()
    @State private var sourceLanguage: Language = .russian
    @State private var translatedText: String?
    @State private var isTranslating = false
    @State private var errorText: String?
    @State private var translateTask: Task<Void, Never>?

    private var currentChunk: String {
        guard chunks.indices.contains(selectedChunkIndex) else { return "" }
        return chunks[selectedChunkIndex]
    }

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Файл (TXT, MD, PDF) читается только локально и не загружается. Вы выбираете фрагмент, проверяете текст и подтверждаете перевод." : "本机文档读取：支持当场选择本机 TXT、MD 或 PDF，原文件绝不上传；本机抽出文字并分段后，需您核对并点击确认才翻译。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "doc.text.fill")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                Button {
                    showingImporter = true
                } label: {
                    Label(ru ? "Выбрать документ (TXT / MD / PDF)" : "选择本机文档（TXT / MD / PDF）", systemImage: "folder")
                }

                if !fileName.isEmpty {
                    Text("\(ru ? "Файл:" : "当前文件：") \(fileName) · \(chunks.count) \(ru ? "фрагм." : "段")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if chunks.isEmpty {
                    Text(ru ? "Подтверждённого абзаца пока нет: выберите TXT, MD или PDF выше, чтобы локально извлечь текст." : "还没有确认过的文档段落：点击上方选择本机 TXT、MD 或 PDF，抽取文字后即可逐段核对翻译。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Picker(ru ? "Направление" : "翻译方向", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)
            }

            if !chunks.isEmpty {
                Section(ru ? "Фрагмент \(selectedChunkIndex + 1)/\(chunks.count) — проверьте перед переводом" : "第 \(selectedChunkIndex + 1)/\(chunks.count) 段 · 核对文字后确认翻译") {
                    if lastConfirmedChunkIndex == selectedChunkIndex {
                        Text(ru ? "Подтверждено в прошлый раз" : "上次确认段落")
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color("PangyiAccent").opacity(0.16), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    Text(currentChunk).font(.body)
                    HStack {
                        Button {
                            if selectedChunkIndex > 0 { selectedChunkIndex -= 1; translatedText = nil; addedChunkDictation = false; savedChunk = false }
                        } label: { Image(systemName: "chevron.left") }
                        .disabled(selectedChunkIndex == 0)

                        Spacer()

                        Button {
                            confirmTranslateChunk()
                        } label: {
                            if isTranslating { ProgressView() }
                            else { Label(ru ? "Подтвердить и перевести" : "确认本段并翻译", systemImage: "checkmark.circle.fill") }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isTranslating)

                        Spacer()

                        Button {
                            if selectedChunkIndex + 1 < chunks.count { selectedChunkIndex += 1; translatedText = nil; addedChunkDictation = false; savedChunk = false }
                        } label: { Image(systemName: "chevron.right") }
                        .disabled(selectedChunkIndex + 1 >= chunks.count)
                    }

                    if let listening, !currentChunk.isEmpty {
                        Button {
                            let russianSentence = sourceLanguage == .russian ? currentChunk : (translatedText ?? currentChunk)
                            let hintZhText = sourceLanguage == .russian ? (translatedText ?? "来自文档 \(fileName)") : currentChunk
                            let itemID = "doc-dic-\(RussianTextProcessor.stableIDHash(for: russianSentence))"
                            if !listening.customDictationItems.contains(where: { $0.id == itemID }) {
                                listening.customDictationItems.insert(
                                    DictationItem(
                                        id: itemID,
                                        mode: .sentence,
                                        russianTarget: russianSentence,
                                        hintZh: hintZhText,
                                        hintRu: "Из документа \(fileName)"
                                    ),
                                    at: 0
                                )
                            }
                            addedChunkDictation = true
                        } label: {
                            Label(
                                addedChunkDictation ? (ru ? "Добавлено в диктант" : "已加入听写列表") : (ru ? "Добавить в диктант" : "将本段加入听写列表"),
                                systemImage: addedChunkDictation ? "checkmark.circle.fill" : "plus.circle"
                            )
                            .font(.caption)
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            if let errorText {
                Section { Text(errorText).font(.footnote).foregroundStyle(.orange) }
            }

            if let translatedText {
                Section(ru ? "Перевод фрагмента" : "译文结果") {
                    Text(translatedText).textSelection(.enabled)
                    HStack {
                        Button {
                            UIPasteboard.general.string = translatedText
                        } label: {
                            Label(ru ? "Копировать" : "复制", systemImage: "doc.on.doc").font(.caption)
                        }
                        .buttonStyle(.bordered)
                        let ruLine = sourceLanguage == .russian ? currentChunk : translatedText
                        let zhLine = sourceLanguage == .russian ? translatedText : currentChunk
                        Button {
                            _ = speech.speakRussian(ruLine, ru: ru)
                        } label: {
                            Label(ru ? "Озвучить" : "朗读俄语", systemImage: "speaker.wave.2").font(.caption)
                        }
                        .buttonStyle(.bordered)
                        if let store {
                            Spacer()
                            Button {
                                store.upsertFavorite(StudyItem(
                                    id: "sentence:doc:\(RussianTextProcessor.stableIDHash(for: ruLine))",
                                    kind: .sentence,
                                    russianText: ruLine,
                                    chineseMeaning: zhLine
                                ))
                                savedChunk = true
                            } label: {
                                Label(savedChunk ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏本段"), systemImage: savedChunk ? "star.fill" : "star")
                                    .font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Перевод документов" : "文档翻译")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.document")
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.plainText, .pdf],
            allowsMultipleSelection: false
        ) { result in
            handleImportedFile(result)
        }
        .onDisappear { translateTask?.cancel() }
    }

    private func handleImportedFile(_ result: Result<[URL], Error>) {
        errorText = nil
        translatedText = nil
        guard case .success(let urls) = result, let url = urls.first else {
            errorText = ru ? "Не удалось открыть выбранный файл." : "未能打开所选文件。"
            return
        }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }

        DocumentDraftTextStore.clear()
        DocumentConfirmedIndexStore.clear()
        lastConfirmedChunkIndex = nil
        fileName = url.lastPathComponent
        let extracted: String
        if url.pathExtension.lowercased() == "pdf" {
            extracted = PDFDocument(url: url)?.string ?? ""
        } else {
            extracted = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        }
        let split = DocumentTextChunker.splitForConfirmation(extracted)
        if split.isEmpty {
            chunks = []
            errorText = ru ? "В документе не найден извлекаемый текст." : "未能从该文档中提取到可读文本。"
        } else {
            chunks = split
            selectedChunkIndex = 0
        }
    }

    private func confirmTranslateChunk() {
        let clean = currentChunk.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        DocumentDraftTextStore.save(clean)
        DocumentConfirmedIndexStore.save(index: selectedChunkIndex)
        lastConfirmedChunkIndex = selectedChunkIndex
        translateTask?.cancel()
        isTranslating = true
        errorText = nil
        let service = TranslationService(api: api)
        translateTask = Task {
            defer { isTranslating = false }
            do {
                let res = try await service.translateDetailed(clean, from: sourceLanguage)
                guard !Task.isCancelled else { return }
                switch res {
                case .success(let t): translatedText = t.translation
                case .failure(let diag): errorText = diag.label(ru: ru)
                }
            } catch is CancellationError {
                return
            } catch {
                errorText = ru ? "Ошибка перевода." : "翻译失败，请手动重试。"
            }
        }
    }
}

// MARK: - 4. media (音视频转写翻译：用户自选短片段 <= 60s，本机离线转写，禁止网络识别)

struct MediaTranslateView: View {
    let ru: Bool
    let api: APIClient
    var store: StudyRepository? = nil

    @StateObject private var speech = BilingualSpeechEngine()
    @State private var showingImporter = false
    @State private var fileName = ""
    @State private var sourceLanguage: Language = .russian
    @State private var transcript = MediaTranscriptionTextStore.load()
    @State private var translatedText: String?
    @State private var isTranscribing = false
    @State private var isTranslating = false
    @State private var errorText: String?
    @State private var translateTask: Task<Void, Never>?

    var body: some View {
        List {
            Section {
                Label {
                    Text(ru ? "Ограничение: только выбранные вами короткие аудио/видео фрагменты до 60 сек. Распознавание строго на устройстве (requiresOnDeviceRecognition = true), файл не загружается." : "使用限制：仅支持您当场选择的 60 秒以内本机短音视频片段；采用系统本机离线转写（强制 requiresOnDeviceRecognition = true），原文件绝不上传。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "film.stack")
                        .foregroundStyle(Color("PangyiAccent"))
                }

                Picker(ru ? "Язык дорожки" : "音轨语言", selection: $sourceLanguage) {
                    Text(ru ? "Русский → Китайский" : "俄语 → 中文").tag(Language.russian)
                    Text(ru ? "Китайский → Русский" : "中文 → 俄语").tag(Language.chinese)
                }
                .pickerStyle(.segmented)

                Button {
                    showingImporter = true
                } label: {
                    Label(ru ? "Выбрать короткий аудио/видео файл (≤60 с)" : "选择本机短音视频（≤60 秒）", systemImage: "waveform.and.magnifyingglass")
                }

                if !fileName.isEmpty {
                    Text(fileName).font(.caption).foregroundStyle(.secondary)
                }
                if isTranscribing {
                    HStack {
                        ProgressView()
                        Text(ru ? "Локальная расшифровка на устройстве…" : "正在本机离线转写…").font(.footnote)
                    }
                }
                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.orange)
                }
            }

            Section(ru ? "Расшифрованный текст (проверьте перед переводом)" : "转写文本（核对后再确认翻译）") {
                if transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ru ? "Расшифровки пока нет: выберите короткий аудио/видео файл (≤60 с) выше или введите текст вручную." : "还没有音视频转写文字：点击上方选择 60 秒以内的本机短音视频离线转写，或直接输入文本。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextField(ru ? "Текст расшифровки появится здесь…" : "本机转写文字将显示在此…", text: $transcript, axis: .vertical)
                    .lineLimit(3...6)
                Button {
                    confirmTranslateTranscript()
                } label: {
                    if isTranslating { ProgressView() }
                    else { Label(ru ? "Подтвердить и перевести" : "确认转写文字并翻译", systemImage: "checkmark.circle.fill") }
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTranslating || transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if let translatedText {
                Section(ru ? "Перевод" : "翻译结果") {
                    Text(translatedText).textSelection(.enabled)
                    HStack {
                        Button {
                            UIPasteboard.general.string = translatedText
                        } label: {
                            Label(ru ? "Копировать" : "复制", systemImage: "doc.on.doc").font(.caption)
                        }
                        .buttonStyle(.bordered)
                        if let store {
                            let ruLine = sourceLanguage == .russian ? transcript : translatedText
                            let zhLine = sourceLanguage == .russian ? translatedText : transcript
                            Spacer()
                            Button {
                                store.upsertFavorite(StudyItem(
                                    id: "sentence:media:\(RussianTextProcessor.stableIDHash(for: ruLine))",
                                    kind: .sentence,
                                    russianText: ruLine,
                                    chineseMeaning: zhLine
                                ))
                            } label: {
                                Label(ru ? "В избранное" : "收藏译文", systemImage: "star").font(.caption)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
            }

            let splitLines = DocumentTextChunker.splitSentences(transcript)
            if splitLines.count > 1 {
                Section(ru ? "По предложениям (\(splitLines.count))" : "转写逐句切分（\(splitLines.count) 句）") {
                    ForEach(Array(splitLines.enumerated()), id: \.offset) { idx, line in
                        HStack(alignment: .top) {
                            Text("\(idx + 1). \(line)").font(.subheadline)
                            Spacer()
                            if sourceLanguage == .russian {
                                Button {
                                    _ = speech.speakRussian(line, lineID: "med-\(idx)", ru: ru)
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                }
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Аудио и видео перевод" : "音视频转写翻译")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("screen.media")
        .onChange(of: sourceLanguage) { _, newLang in
            MediaTranscriptionLanguageStore.saveRaw(newLang == .chinese ? "zh" : "ru")
        }
        .fileImporter(
            isPresented: $showingImporter,
            allowedContentTypes: [.audio, .movie],
            allowsMultipleSelection: false
        ) { result in
            handleImportedMedia(result)
        }
        .onDisappear { translateTask?.cancel() }
    }

    private func handleImportedMedia(_ result: Result<[URL], Error>) {
        errorText = nil
        translatedText = nil
        guard case .success(let urls) = result, let url = urls.first else {
            errorText = ru ? "Не удалось выбрать медиафайл." : "未能读取所选音视频文件。"
            return
        }
        fileName = url.lastPathComponent
        isTranscribing = true

        Task {
            defer { isTranscribing = false }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }

            let asset = AVURLAsset(url: url)
            let durationCM = (try? await asset.load(.duration)) ?? .zero
            let seconds = CMTimeGetSeconds(durationCM)
            guard MediaDurationPolicy.isAllowed(durationSeconds: seconds) else {
                errorText = ru
                    ? "Файл превышает лимит 60 секунд или длительность не определена."
                    : "该音视频超过 60 秒时长限制（或无法读取时长），请裁剪短片段后重试。"
                return
            }

            let localeID = sourceLanguage == .russian ? "ru-RU" : "zh-Hans-CN"
            guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: localeID)),
                  recognizer.isAvailable,
                  recognizer.supportsOnDeviceRecognition else {
                errorText = ru
                    ? "Локальное распознавание на устройстве недоступно; сетевое распознавание запрещено."
                    : "本机离线语音识别当前不可用，已禁止改走网络识别。"
                return
            }

            let req = SFSpeechURLRecognitionRequest(url: url)
            req.requiresOnDeviceRecognition = true
            req.shouldReportPartialResults = false

            let text: String? = await withCheckedContinuation { cont in
                var resumed = false
                recognizer.recognitionTask(with: req) { res, err in
                    guard !resumed else { return }
                    if let res, res.isFinal {
                        resumed = true
                        cont.resume(returning: res.bestTranscription.formattedString)
                    } else if err != nil {
                        resumed = true
                        cont.resume(returning: nil)
                    }
                }
            }
            if let text, !text.isEmpty {
                transcript = String(text.prefix(280))
            } else {
                errorText = ru ? "Не удалось расшифровать фрагмент локально." : "本机离线转写未能识别到有效语音。"
            }
        }
    }

    private func confirmTranslateTranscript() {
        let clean = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        MediaTranscriptionTextStore.save(clean)
        translateTask?.cancel()
        isTranslating = true
        errorText = nil
        let service = TranslationService(api: api)
        translateTask = Task {
            defer { isTranslating = false }
            do {
                let res = try await service.translateDetailed(clean, from: sourceLanguage)
                guard !Task.isCancelled else { return }
                switch res {
                case .success(let t): translatedText = t.translation
                case .failure(let diag): errorText = diag.label(ru: ru)
                }
            } catch is CancellationError {
                return
            } catch {
                errorText = ru ? "Ошибка перевода." : "翻译失败，请手动重试。"
            }
        }
    }
}
