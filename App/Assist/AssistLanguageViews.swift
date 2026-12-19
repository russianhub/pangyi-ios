import PangyiCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

@MainActor
final class AssistSession: ObservableObject {
    @Published private(set) var dataset: AssistCourseDataset?
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?

    func load(api: APIClient, ru: Bool) async {
        if dataset != nil || isLoading { return }
        isLoading = true
        defer { isLoading = false }
        do {
            dataset = try await api.assist()
            errorMessage = nil
        } catch {
            errorMessage = ru ? "Не удалось загрузить учебные материалы." : "暂时无法加载辅助表达语料。"
        }
    }
}

private struct CloudModelNoticeBanner: View {
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "cpu")
                .foregroundStyle(.secondary)
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct AITranslateAssistView: View {
    let ru: Bool
    let api: APIClient
    var store: StudyRepository? = nil

    @State private var inputText = "Я каждый день изучаю русский язык в библиотеке."
    @State private var savedVariantIDs: Set<String> = []
    @State private var direction: Language = .russian
    @State private var selectedScenarioID: String = AITranslateScenarioStore.loadLastScenarioID() ?? "daily"
    private let scenarios: [(id: String, zh: String, ru: String)] = [
        ("daily", "日常交流", "Повседневное"),
        ("campus", "留学课堂", "Учёба"),
        ("business", "商务邮件", "Деловое"),
        ("travel", "旅游出行", "Путешествия")
    ]
    @State private var confirmedText = ""
    @State private var translatedResult = ""
    @State private var isTranslating = false
    @State private var errorText: String?
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var offlineIndex: OfflineLexiconIndex? = nil
    @State private var showStressed = AppPreferencesStore.load().showStressHighlights
    @State private var copiedResult = false

    private static let fallbackLexicon = OfflineLexiconIndex()

    private var hints: [SyntaxTokenAnalysis] {
        direction == .russian ? RussianSyntaxAnalyzer.analyze(inputText) : []
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CloudModelNoticeBanner(
                    text: ru
                        ? "Новые облачные модели не вызываются. Используется существующий лимит перевода после подтверждения."
                        : "当前不调用新的云端模型。翻译复用现有接口（每日 300 次额度），需确认文本后再发送，失败不自动重发。"
                )

                Picker(ru ? "Сценарий" : "使用场景", selection: $selectedScenarioID) {
                    ForEach(scenarios, id: \.id) { sc in
                        Text(ru ? sc.ru : sc.zh).tag(sc.id)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: selectedScenarioID) { _, newID in
                    AITranslateScenarioStore.saveLastScenarioID(newID)
                }

                Picker(ru ? "Направление" : "翻译方向", selection: $direction) {
                    Text(ru ? "Рус → Кит" : "俄 → 中").tag(Language.russian)
                    Text(ru ? "Кит → Рус" : "中 → 俄").tag(Language.chinese)
                }
                .pickerStyle(.segmented)

                TextEditor(text: $inputText)
                    .frame(minHeight: 96)
                    .padding(8)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(.quaternary))

                Button {
                    confirmedText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task { await runTranslate() }
                } label: {
                    Label(ru ? "Подтвердить текст и перевести" : "确认以上文本并调用翻译", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(isTranslating || inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if isTranslating {
                    ProgressView(ru ? "Перевод..." : "翻译中…")
                }

                if let errorText {
                    Text(errorText).font(.footnote).foregroundStyle(.red)
                }

                if !translatedResult.isEmpty {
                    let baseRu = direction == .russian ? (confirmedText.isEmpty ? inputText : confirmedText) : translatedResult
                    let baseZh = direction == .russian ? translatedResult : (confirmedText.isEmpty ? inputText : confirmedText)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(ru ? "Результат перевода" : "译文结果（直译）")
                                .font(.headline)
                            Spacer()
                            if let store {
                                let favID = "sentence:ai:base:\(RussianTextProcessor.stableIDHash(for: baseRu))"
                                Button {
                                    store.upsertFavorite(StudyItem(
                                        id: favID,
                                        kind: .sentence,
                                        russianText: baseRu,
                                        chineseMeaning: baseZh
                                    ))
                                    savedVariantIDs.insert(favID)
                                } label: {
                                    Label(
                                        savedVariantIDs.contains(favID) ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏为句子"),
                                        systemImage: savedVariantIDs.contains(favID) ? "star.fill" : "star"
                                    )
                                    .font(.caption)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        Group {
                            if direction == .chinese && showStressed {
                                StressedRussianText(RussianStressAnnotator.annotate(translatedResult, using: offlineIndex ?? Self.fallbackLexicon).annotatedText)
                            } else {
                                Text(translatedResult)
                            }
                        }
                        .textSelection(.enabled)

                        HStack(spacing: 8) {
                            Button {
                                _ = speech.speakRussian(baseRu, ru: ru)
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

                            Button {
                                _ = speech.speakRussian(baseRu, rate: 0.34, ru: ru)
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

                            if direction == .chinese {
                                Button {
                                    showStressed.toggle()
                                    #if canImport(UIKit)
                                    if AppPreferencesStore.load().hapticsEnabled {
                                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    }
                                    #endif
                                } label: {
                                    Text(showStressed ? (ru ? "Удар. ✓" : "重音 ✓") : (ru ? "Удар." : "标重音"))
                                        .font(.caption.bold())
                                }
                                .buttonStyle(.bordered)
                                .tint(showStressed ? Color("PangyiAccent") : .secondary)
                            }

                            Spacer()

                            Button {
                                #if canImport(UIKit)
                                let out = (direction == .chinese && showStressed)
                                    ? RussianStressAnnotator.annotate(translatedResult, using: offlineIndex ?? Self.fallbackLexicon).annotatedText
                                    : translatedResult
                                UIPasteboard.general.string = out
                                if AppPreferencesStore.load().hapticsEnabled {
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                }
                                #endif
                                copiedResult = true
                            } label: {
                                Image(systemName: copiedResult ? "checkmark" : "doc.on.doc")
                                    .font(.caption.bold())
                                    .foregroundStyle(copiedResult ? .green : .secondary)
                            }
                            .buttonStyle(.bordered)
                        }
                        if !confirmedText.isEmpty {
                            Text(ru ? "Подтверждённый оригинал: \(confirmedText)" : "已确认原文：\(confirmedText)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    let variants = LocalTranslationAlternativesEngine.buildLocalVariants(
                        sourceText: confirmedText.isEmpty ? inputText : confirmedText,
                        literalTranslation: translatedResult
                    )
                    if !variants.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(ru ? "Локальные варианты стиля (без облачной модели)" : "本地意译与语气对照（本地替换表，不调用云端大模型）")
                                .font(.headline)
                            ForEach(variants) { variant in
                                let vRu = direction == .russian ? baseRu : variant.text
                                let vZh = direction == .russian ? variant.text : baseZh
                                let vFavID = "sentence:ai:\(variant.id):\(RussianTextProcessor.stableIDHash(for: vRu))"
                                VStack(alignment: .leading, spacing: 4) {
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
                                                    id: vFavID,
                                                    kind: .sentence,
                                                    russianText: vRu,
                                                    chineseMeaning: vZh
                                                ))
                                                savedVariantIDs.insert(vFavID)
                                            } label: {
                                                Label(
                                                    savedVariantIDs.contains(vFavID) ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏为句子"),
                                                    systemImage: savedVariantIDs.contains(vFavID) ? "star.fill" : "star"
                                                )
                                                .font(.caption2)
                                            }
                                            .buttonStyle(.bordered)
                                        }
                                    }
                                    Text(variant.text).font(.subheadline)
                                    Text(variant.noteZh).font(.caption2).foregroundStyle(.secondary)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                if !hints.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Локальный разбор структуры" : "本地句法提示（零云端消耗）")
                            .font(.headline)
                        ForEach(hints.prefix(8)) { item in
                            HStack(alignment: .top) {
                                Text(item.token).bold().frame(width: 96, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.roleZh).font(.subheadline.weight(.medium))
                                    Text(item.detailZh).font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding()
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding()
        }
        .navigationTitle(ru ? "Умный перевод" : "辅助翻译")
        .accessibilityIdentifier("screen.aiTranslate")
        .task {
            if offlineIndex == nil {
                offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
            }
        }
        .onDisappear { speech.stop() }
    }

    private func runTranslate() async {
        guard !confirmedText.isEmpty else { return }
        isTranslating = true
        errorText = nil
        defer { isTranslating = false }
        do {
            let service = TranslationService(api: api)
            translatedResult = try await service.translate(confirmedText, from: direction).translation
        } catch {
            errorText = ru ? "Ошибка перевода. Повторная отправка не выполняется автоматически." : "翻译失败，未自动重发，请稍后手动重试。"
        }
    }
}

struct SyntaxAnalysisView: View {
    let ru: Bool
    let api: APIClient

    @State private var inputText = SyntaxAnalyzerDraftStore.load() ?? "Студент пишет письмо другу в библиотеке."
    @State private var translation = ""
    @State private var isTranslating = false
    @State private var errorText: String?

    private var tokens: [SyntaxTokenAnalysis] {
        RussianSyntaxAnalyzer.analyze(inputText)
    }

    var body: some View {
        List {
            Section {
                CloudModelNoticeBanner(
                    text: ru
                        ? "Локальный разбор по правилам. Новые облачные модели не вызываются."
                        : "本页使用本地规则做俄语句法成分提示，当前不调用新的云端模型。"
                )
                TextEditor(text: $inputText)
                    .frame(minHeight: 72)
                Button {
                    Task { await confirmAndTranslate() }
                } label: {
                    Label(ru ? "Подтвердить и перевести фразу" : "确认句子并调用现有翻译", systemImage: "character.book.closed")
                }
                .disabled(isTranslating || inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !translation.isEmpty {
                    Text(translation).font(.subheadline).foregroundStyle(.primary)
                }
                if let errorText {
                    Text(errorText).font(.caption).foregroundStyle(.red)
                }
            }

            Section(ru ? "Разбор по словам" : "逐词本地解析") {
                ForEach(tokens) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.token).font(.headline)
                            Spacer()
                            Text(item.roleZh).font(.caption).foregroundStyle(.secondary)
                        }
                        Text(item.detailZh).font(.footnote).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(ru ? "Разбор предложения" : "句子解析")
        .accessibilityIdentifier("screen.syntax")
        .onChange(of: inputText) { _, newVal in
            SyntaxAnalyzerDraftStore.save(newVal)
        }
    }

    private func confirmAndTranslate() async {
        let clean = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        isTranslating = true
        errorText = nil
        defer { isTranslating = false }
        do {
            let service = TranslationService(api: api)
            translation = try await service.translate(clean, from: .russian).translation
        } catch {
            errorText = ru ? "Не удалось перевести." : "翻译失败，未自动重发。"
        }
    }
}

struct WritingCorrectionView: View {
    let ru: Bool
    let api: APIClient

    @State private var draft = "сегодня я пишу письмо в шкoле и жыву в общежитии"
    @State private var acceptedSuggestionIDs: Set<String> = []
    @State private var isApplyingAcceptedFix = false
    @State private var translation = ""
    @State private var isTranslating = false
    @State private var errorText: String?

    private var issues: [WritingIssue] {
        RussianWritingChecker.check(draft)
    }

    private var fixSuggestions: [WritingFixSuggestion] {
        RussianWritingChecker.suggestFixes(draft)
    }

    var body: some View {
        List {
            Section {
                CloudModelNoticeBanner(
                    text: ru
                        ? "Проверка орфографии и пунктуации работает локально. Новые облачные модели не вызываются."
                        : "写作纠错由本地正字法与标点规则完成，当前不调用新的云端模型。"
                )
                if draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ru ? "Сначала введите предложение на русском, затем проверьте." : "先输入一句俄语，再检查")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                TextEditor(text: $draft)
                    .frame(minHeight: 88)
                Button {
                    Task { await translateDraft() }
                } label: {
                    Label(ru ? "Подтвердить текст и перевести" : "确认草稿并核对译文", systemImage: "checkmark.seal")
                }
                .disabled(isTranslating || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !translation.isEmpty {
                    Text(translation).font(.subheadline)
                }
                if let errorText {
                    Text(errorText).font(.caption).foregroundStyle(.red)
                }
            }

            Section(ru ? "Построчные предложения (принимайте по одному)" : "逐条修改建议（可单独接受）") {
                if fixSuggestions.isEmpty && issues.isEmpty {
                    Label(ru ? "Явных ошибок по локальным правилам не найдено." : "未发现明显的基础拼写或格式问题。", systemImage: "checkmark.circle")
                        .foregroundStyle(.green)
                } else {
                    ForEach(fixSuggestions) { suggestion in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(suggestion.ruleTitleZh)
                                .font(.subheadline.weight(.semibold))
                            HStack(spacing: 6) {
                                Text(suggestion.beforeSnippet)
                                    .font(.caption)
                                    .strikethrough()
                                    .foregroundStyle(.red)
                                Image(systemName: "arrow.right")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(suggestion.afterSnippet)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.green)
                            }
                            let isAccepted = acceptedSuggestionIDs.contains(suggestion.id)
                            Button {
                                isApplyingAcceptedFix = true
                                draft = suggestion.appliedText
                                acceptedSuggestionIDs.insert(suggestion.id)
                                WritingAcceptedSuggestionsStore.save(text: draft, acceptedIDs: acceptedSuggestionIDs)
                                isApplyingAcceptedFix = false
                            } label: {
                                Label(
                                    isAccepted ? (ru ? "Принято" : "已接受此项") : (ru ? "Принять эту правку" : "接受此项修改"),
                                    systemImage: isAccepted ? "checkmark.circle.fill" : "checkmark.circle"
                                )
                                .font(.caption)
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(.vertical, 4)
                    }

                    ForEach(issues) { issue in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(issue.severity)
                                    .font(.caption2.bold())
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(.orange.opacity(0.2), in: Capsule())
                                Text(issue.titleZh).font(.subheadline.weight(.semibold))
                            }
                            Text(issue.suggestionZh).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .navigationTitle(ru ? "Проверка письма" : "写作纠错")
        .accessibilityIdentifier("screen.writing")
        .onAppear {
            acceptedSuggestionIDs = WritingAcceptedSuggestionsStore.load(forText: draft)
        }
        .onChange(of: draft) { _, newDraft in
            if !isApplyingAcceptedFix {
                acceptedSuggestionIDs.removeAll()
                WritingAcceptedSuggestionsStore.clear()
            } else {
                WritingAcceptedSuggestionsStore.save(text: newDraft, acceptedIDs: acceptedSuggestionIDs)
            }
        }
    }

    private func translateDraft() async {
        let clean = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        isTranslating = true
        errorText = nil
        defer { isTranslating = false }
        do {
            let service = TranslationService(api: api)
            translation = try await service.translate(clean, from: .russian).translation
        } catch {
            errorText = ru ? "Не удалось перевести." : "翻译失败，未自动重发。"
        }
    }
}

struct GrammarTutorView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: AssistSession
    var store: StudyRepository? = nil

    @State private var query = ""
    @State private var recentQueries: [TutorQuestionHistoryEntry] = TutorHistoryStore.load()
    @StateObject private var speech = BilingualSpeechEngine()

    private var filteredQA: [TutorQAItem] {
        LocalTutorMatcher.search(query: query, items: session.dataset?.tutorQA ?? [])
    }

    var body: some View {
        List {
            Section {
                CloudModelNoticeBanner(
                    text: session.dataset?.cloudModelNotice ?? "当前不调用新的云端模型，问答内容来自本地规则与内置语法知识。"
                )
            }
            if !recentQueries.isEmpty {
                Section(ru ? "Недавние вопросы (до 20)" : "最近提问（最多 20 条）") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(recentQueries) { entry in
                                Button(entry.query) {
                                    query = entry.query
                                }
                                .font(.caption)
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
            }
            if session.isLoading && session.dataset == nil {
                ProgressView()
            } else if let error = session.errorMessage, session.dataset == nil {
                Text(error).foregroundStyle(.secondary)
            } else {
                Section(ru ? "Частые вопросы (оригинальные примеры)" : "语法问答（旁译原创示例）") {
                    if filteredQA.isEmpty {
                        Text(ru ? "Совпадений нет: ответы основаны на локальных правилах, это не облачный репетитор. Попробуйте: падеж, вид, ударение." : "未匹配到内置词条：当前为本地规则问答，不是云端导师。可尝试搜索：六格、体、重音、运动动词、比较级。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredQA) { item in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(item.questionZh).font(.headline)
                                Text(item.answerZh).font(.subheadline).foregroundStyle(.secondary)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.exampleRu).font(.subheadline.weight(.medium))
                                        Text(item.exampleZh).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Button {
                                        _ = speech.speakRussian(item.exampleRu, lineID: item.id, rate: 0.45, ru: ru)
                                    } label: {
                                        Image(systemName: "speaker.wave.2.fill")
                                    }
                                    .buttonStyle(.borderless)
                                }
                                .padding(.top, 2)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
        }
        .searchable(text: $query, prompt: ru ? "Поиск по грамматике" : "搜索语法问题（如：六格、完成体）")
        .onSubmit(of: .search) {
            recentQueries = TutorHistoryStore.record(query: query)
        }
        .navigationTitle(ru ? "Вопросы и ответы" : "语法问答")
        .accessibilityIdentifier("screen.tutor")
        .onAppear {
            recentQueries = TutorHistoryStore.load()
        }
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }
}

struct DialoguePartnerView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: AssistSession
    var store: StudyRepository? = nil

    @State private var selectedIndex = 0
    @State private var turnIndex = 0
    @State private var userReply = ""
    @State private var showFollowUp = false
    @State private var didRestoreScenario = false
    @State private var savedPartnerIDs: Set<String> = []
    @StateObject private var speech = BilingualSpeechEngine()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                CloudModelNoticeBanner(
                    text: ru
                        ? "Диалог работает по локальным сценариям (4 реплики на тему). Новые облачные модели не вызываются."
                        : "当前不调用新的云端模型，语伴练习由本地情景规则与原创 4 轮范例驱动。"
                )

                if let prompts = session.dataset?.dialoguePrompts, !prompts.isEmpty {
                    let current = prompts[min(selectedIndex, prompts.count - 1)]
                    let turns = current.allTurns
                    let safeTurnIdx = min(turnIndex, max(0, turns.count - 1))
                    let turn = turns[safeTurnIdx]

                    HStack {
                        Picker(ru ? "Тема" : "场景", selection: $selectedIndex) {
                            ForEach(prompts.indices, id: \.self) { idx in
                                Text(prompts[idx].topicZh).tag(idx)
                            }
                        }
                        .pickerStyle(.menu)
                        .onChange(of: selectedIndex) { _, newIdx in
                            turnIndex = 0
                            userReply = ""
                            showFollowUp = false
                            if prompts.indices.contains(newIdx) {
                                DialoguePartnerScenarioStore.saveLastScenarioID(prompts[newIdx].id)
                            }
                        }

                        Spacer()

                        Text(ru ? "Раунд \(safeTurnIdx + 1)/\(turns.count)" : "第 \(safeTurnIdx + 1) / \(turns.count) 轮")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(ru ? "Собеседник" : "对方说").font(.caption.bold()).foregroundStyle(.secondary)
                            Spacer()
                            Button {
                                _ = speech.speakRussian(turn.partnerRu, lineID: "\(current.id)-t\(safeTurnIdx)", rate: 0.45, ru: ru)
                            } label: {
                                Label(ru ? "Слушать" : "朗读", systemImage: "speaker.wave.2.fill").font(.caption)
                            }
                            if let store {
                                let favID = "dialogue:partner:\(current.id):t\(safeTurnIdx)"
                                let isSaved = savedPartnerIDs.contains(favID) || store.contains(id: favID)
                                Button {
                                    store.upsertFavorite(StudyItem(
                                        id: favID,
                                        kind: .sentence,
                                        russianText: RussianTextProcessor.stripAcuteAccents(from: turn.partnerRu),
                                        stressedText: turn.partnerRu,
                                        chineseMeaning: turn.partnerZh,
                                        contextSentence: current.topicZh
                                    ))
                                    savedPartnerIDs.insert(favID)
                                } label: {
                                    Label(isSaved ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏对方俄语"), systemImage: isSaved ? "star.fill" : "star")
                                        .font(.caption)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        Text(turn.partnerRu).font(.headline)
                        Text(turn.partnerZh).font(.subheadline).foregroundStyle(.secondary)
                        Text(turn.hintZh).font(.caption).foregroundStyle(.teal)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))

                    TextField(ru ? "Введите ваш ответ по-русски" : "输入你的俄语回复", text: $userReply)
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        Button(ru ? "Подставить пример" : "填入参考回复") {
                            userReply = turn.sampleReplyRu
                        }
                        .buttonStyle(.bordered)

                        Button(ru ? "Ответить" : "提交回复") {
                            showFollowUp = true
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(userReply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if showFollowUp {
                        VStack(alignment: .leading, spacing: 8) {
                            if safeTurnIdx == 0 {
                                Text(ru ? "Ответ собеседника" : "情景回应").font(.caption.bold()).foregroundStyle(.secondary)
                                Text(current.followUpRu).font(.headline)
                                Text(current.followUpZh).font(.subheadline).foregroundStyle(.secondary)
                                Divider()
                            }
                            Text(ru ? "Образец: \(turn.sampleReplyRu)" : "参考表达：\(turn.sampleReplyRu)")
                                .font(.footnote)
                            Text(turn.sampleReplyZh).font(.caption).foregroundStyle(.secondary)

                            HStack {
                                if safeTurnIdx + 1 < turns.count {
                                    Button(ru ? "Следующий раунд" : "进入第 \(safeTurnIdx + 2) 轮") {
                                        turnIndex = safeTurnIdx + 1
                                        userReply = ""
                                        showFollowUp = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                } else {
                                    Button(ru ? "Повторить сценарий" : "重新练习本场景") {
                                        turnIndex = 0
                                        userReply = ""
                                        showFollowUp = false
                                    }
                                    .buttonStyle(.bordered)
                                }
                            }
                            .padding(.top, 4)
                        }
                        .padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(.green.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    }
                } else if session.isLoading {
                    ProgressView()
                } else if let error = session.errorMessage {
                    Text(error).foregroundStyle(.secondary)
                }
            }
            .padding()
        }
        .navigationTitle(ru ? "Речевой партнёр" : "语伴对话")
        .accessibilityIdentifier("screen.dialogue")
        .task {
            await session.load(api: api, ru: ru)
            if !didRestoreScenario,
               let prompts = session.dataset?.dialoguePrompts,
               let savedID = DialoguePartnerScenarioStore.loadLastScenarioID(),
               let idx = prompts.firstIndex(where: { $0.id == savedID }) {
                didRestoreScenario = true
                selectedIndex = idx
            }
        }
        .onDisappear { speech.stop() }
    }
}

struct SlavicComparisonView: View {
    let ru: Bool
    let api: APIClient
    @ObservedObject var session: AssistSession
    var store: StudyRepository? = nil
    @State private var savedSlavicIDs: Set<String> = []
    @StateObject private var speech = BilingualSpeechEngine()
    @State private var selectedCategory = "ALL"
    @State private var searchText = ""

    private var categories: [String] {
        var seen = Set<String>()
        var res = ["ALL"]
        for p in session.dataset?.slavicPhrases ?? [] where seen.insert(p.category).inserted {
            res.append(p.category)
        }
        return res
    }

    private var filteredPhrases: [SlavicComparisonPhrase] {
        let all = session.dataset?.slavicPhrases ?? []
        let byCat = selectedCategory == "ALL" ? all : all.filter { $0.category == selectedCategory }
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return byCat }
        return byCat.filter {
            $0.zh.lowercased().contains(q)
                || $0.ru.lowercased().contains(q)
                || ($0.uk?.lowercased().contains(q) == true)
                || ($0.be?.lowercased().contains(q) == true)
                || $0.pl.lowercased().contains(q)
                || $0.cs.lowercased().contains(q)
                || $0.category.lowercased().contains(q)
        }
    }

    var body: some View {
        List {
            Section {
                CloudModelNoticeBanner(
                    text: ru
                        ? "Оригинальные примеры Pangyi. Внешние переводчики не подключаются."
                        : "旁译原创示例 · 仅展示内置斯拉夫语对照短句，不接入外部翻译器，不调用新的云端模型。"
                )
                if categories.count > 1 {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(categories, id: \.self) { cat in
                                let active = selectedCategory == cat
                                Button(cat == "ALL" ? (ru ? "Все" : "全部") : cat) {
                                    selectedCategory = cat
                                }
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(active ? Color("PangyiAccent") : Color.secondary.opacity(0.12)))
                                .foregroundStyle(active ? .white : .primary)
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            if session.dataset != nil {
                ForEach(filteredPhrases) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.category)
                                .font(.caption2.bold())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(.blue.opacity(0.15), in: Capsule())
                            Text(item.zh).font(.headline)
                            Spacer()
                            Button {
                                _ = speech.speakRussian(item.ru, lineID: item.id, rate: 0.45, ru: ru)
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                            }
                            .buttonStyle(.borderless)
                        }
                        slavicRow("俄语 (RU)", item.ru)
                        if let uk = item.uk, !uk.isEmpty {
                            slavicRow("乌克兰语 (UK)", uk)
                        }
                        if let be = item.be, !be.isEmpty {
                            slavicRow("白俄罗斯语 (BE)", be)
                        }
                        slavicRow("波兰语 (PL)", item.pl)
                        slavicRow("捷克语 (CS)", item.cs)
                        slavicRow("塞尔维亚语 (SR)", item.sr)
                        slavicRow("保加利亚语 (BG)", item.bg)
                        Text(item.noteZh).font(.caption).foregroundStyle(.secondary)
                                if let store {
                                    let favID = "slavic:\(item.id)"
                                    let isSaved = savedSlavicIDs.contains(favID) || store.contains(id: favID)
                                    Button {
                                        store.upsertFavorite(StudyItem(
                                            id: favID,
                                            kind: .sentence,
                                            russianText: RussianTextProcessor.stripAcuteAccents(from: item.ru),
                                            stressedText: item.ru,
                                            chineseMeaning: "\(item.zh)（\(item.noteZh)）"
                                        ))
                                        savedSlavicIDs.insert(favID)
                                    } label: {
                                        Label(isSaved ? (ru ? "Сохранено" : "已收藏") : (ru ? "В избранное" : "收藏为句子"), systemImage: isSaved ? "star.fill" : "star")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                }
                    }
                    .padding(.vertical, 4)
                }
            } else if session.isLoading {
                ProgressView()
            } else if let error = session.errorMessage {
                Text(error).foregroundStyle(.secondary)
            }
        }
        .searchable(text: $searchText, prompt: ru ? "Поиск фразы" : "搜中文、俄语或分类")
        .navigationTitle(ru ? "Славянские языки" : "斯拉夫语对照")
        .accessibilityIdentifier("screen.slavic")
        .task { await session.load(api: api, ru: ru) }
        .onDisappear { speech.stop() }
    }

    private func slavicRow(_ lang: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(lang).font(.caption).foregroundStyle(.secondary).frame(width: 90, alignment: .leading)
            Text(text).font(.subheadline)
        }
    }
}
