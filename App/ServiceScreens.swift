import AVFoundation
import SwiftUI
import UIKit
import PangyiCore

private struct SelectedWordSheetItem: Identifiable {
    let id = UUID()
    let token: RussianTextToken
    let contextSentence: String
}

struct TranslationScreen: View {
    let api: APIClient
    let studyRepository: StudyRepository

    @Environment(\.locale) private var locale
    @State private var text = ""
    @State private var lastClearedText: String?
    @State private var source = Language.chinese
    @State private var result: Translation?
    @State private var error: LocalizedStringKey?
    @State private var diagnostic: TranslationDiagnostic?
    @State private var request: Task<Void, Never>?
    @State private var activeRequestID: UUID?
    @FocusState private var editing: Bool
    @State private var canRetry = false
    @State private var selectedWord: SelectedWordSheetItem?
    @State private var copiedResult = false
    @State private var isSentenceFavorited = false
    @State private var sessionHistory: [SessionHistoryEntry] = []
    @StateObject private var speech = SpeechPlayer()

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    init(api: APIClient, studyRepository: StudyRepository) {
        self.api = api
        self.studyRepository = studyRepository
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                composer
                if !api.isConfigured {
                    Label("service.unconfigured", systemImage: "network.slash")
                        .foregroundStyle(.secondary)
                }
                if let error {
                    VStack(alignment: .leading, spacing: 4) {
                        Label { Text(error) } icon: {
                            Image(systemName: "exclamationmark.circle").foregroundStyle(Color("PangyiAccent"))
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("translation.error")
                        .accessibilityAddTraits(.updatesFrequently)

                        if let diagnostic {
                            Text(diagnostic.label(ru: ru))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("translation.diagnostic")
                        }
                    }
                }
                if let result {
                    resultCard(result)
                }
                if source == .russian, !trimmedInput.isEmpty, !editing {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("translate.tapWord").font(.subheadline).foregroundStyle(.secondary)
                        RussianInteractiveText(text: trimmedInput, selectedToken: selectedWord?.token) { token in
                            selectedWord = SelectedWordSheetItem(token: token, contextSentence: trimmedInput)
                        }
                        Button("speech.play", systemImage: "speaker.wave.2") {
                            if !speech.play(trimmedInput) { error = "speech.unavailable" }
                        }
                    }
                    .translationCard()
                }
                if !sessionHistory.isEmpty, !editing {
                    history
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("tab.translate")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedWord, onDismiss: { speech.stop() }) { item in
            WordLookupSheet(
                token: item.token,
                contextSentence: item.contextSentence,
                api: api,
                studyRepository: studyRepository,
                onSpeak: { speech.play($0) }
            )
        }
        .onAppear {
            sessionHistory = studyRepository.recentSessionHistory()
            if let result {
                isSentenceFavorited = studyRepository.contains(id: buildSentenceFavorite(translatedText: result.translation).id)
            }
        }
        .onDisappear {
            cancelActiveRequest()
            speech.stop()
        }
    }

    private var composer: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                Text(source.label).frame(maxWidth: .infinity)
                Button {
                    source = source.opposite
                    resetOutput()
                } label: {
                    Image(systemName: "arrow.left.arrow.right")
                        .frame(width: 44, height: 44)
                        .background(Color("PangyiAccent").opacity(0.12), in: Circle())
                }
                .accessibilityLabel("translate.swap")
                .accessibilityIdentifier("translation.swap")
                Text(source.opposite.label).frame(maxWidth: .infinity)
            }
            .font(.headline)
            .multilineTextAlignment(.center)
            .disabled(request != nil)

            TextField(LocalizedStringKey(source == .chinese ? "translate.hint.zh" : "translate.hint.ru"),
                      text: $text, axis: .vertical)
                .font(.title3)
                .lineLimit(3...8)
                .focused($editing)
                .accessibilityLabel("translate.input")
                .accessibilityIdentifier("translation.input")
                .disabled(request != nil)
                .onChange(of: text) { resetOutput() }

            HStack {
                if editing {
                    Button { editing = false } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("translate.hideKeyboard")
                } else if text.isEmpty {
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { text = first }
                    }
                    .buttonStyle(.borderless)
                }
                Spacer()
                Text("\(scalarCount)/300")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(scalarCount > 300 ? Color.red : Color.secondary)
                if !text.isEmpty {
                    Button {
                        lastClearedText = text
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("translate.clear.input")
                    .disabled(request != nil)
                } else if let cleared = lastClearedText, !cleared.isEmpty {
                    Button {
                        text = cleared
                        lastClearedText = nil
                    } label: {
                        Label(ru ? "Вернуть" : "撤回清空", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("translation.undoClear")
                    .disabled(request != nil)
                }
            }.frame(minHeight: 44)
            if request != nil {
                HStack {
                    ProgressView("translate.loading")
                    Spacer()
                    Button("translate.cancel") {
                        cancelActiveRequest()
                    }
                    .accessibilityIdentifier("translation.cancel")
                }.frame(minHeight: 50)
            } else {
                Button(action: translate) {
                    Label {
                        Text(LocalizedStringKey(canRetry ? "translate.retry" : "translate.submit"))
                    } icon: {
                        Image(systemName: canRetry ? "arrow.clockwise" : "arrow.right")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.plain)
                .foregroundStyle(canTranslate ? Color(uiColor: .systemBackground) : Color.secondary)
                .background(canTranslate ? Color("PangyiAccent") : Color(uiColor: .tertiarySystemFill),
                            in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .disabled(!canTranslate)
                .accessibilityLabel(LocalizedStringKey(canRetry ? "translate.retry" : "translate.submit"))
                .accessibilityIdentifier("translation.submit")
                .accessibilityHint("translate.notice")
            }
            if case .tooLong(let count, let limit) = TranslationInputCheck.evaluate(text) {
                Label(
                    ru
                        ? "Слишком длинный текст (\(count)/\(limit)). Сократите фрагмент или используйте перевод документов — мы не обрезаем текст автоматически."
                        : "当前输入超出单次上限（\(count)/\(limit) 字符）。为避免静默截断，请缩短选段或前往「文档翻译」分段处理。",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.caption)
                .foregroundStyle(Color.orange)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("translation.tooLong")
            }
            Text("translate.notice")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }.translationCard()
    }

    private func resultCard(_ result: Translation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("translate.result").font(.subheadline.weight(.medium)).foregroundStyle(Color("PangyiAccent"))
            if source.opposite == .russian {
                RussianInteractiveText(
                    text: result.translation,
                    selectedToken: selectedWord?.token
                ) { token in
                    selectedWord = SelectedWordSheetItem(token: token, contextSentence: result.translation)
                }
            } else {
                Text(result.translation).textSelection(.enabled)
            }

            HStack(spacing: 16) {
                if source.opposite == .russian {
                    Button("speech.play", systemImage: "speaker.wave.2") {
                        if !speech.play(result.translation) { error = "speech.unavailable" }
                    }
                }
                Spacer()
                Button {
                    toggleSentenceFavorite(translatedText: result.translation)
                } label: {
                    Image(systemName: isSentenceFavorited ? "bookmark.fill" : "bookmark")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("study.favorite")

                Button {
                    UIPasteboard.general.string = result.translation
                    copiedResult = true
                } label: {
                    Image(systemName: copiedResult ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("translate.copy")
            }
        }.translationCard()
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("history.session", systemImage: "clock").font(.subheadline.weight(.medium))
                Spacer()
                Button(role: .destructive) {
                    studyRepository.clearSessionHistory()
                    sessionHistory = []
                } label: {
                    Image(systemName: "trash").frame(width: 44, height: 44)
                }.accessibilityLabel("history.clear")
            }
            ForEach(sessionHistory) { item in
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.sourceText).font(.subheadline)
                    Text(item.translatedText).font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }.translationCard()
    }

    private func cancelActiveRequest() {
        activeRequestID = nil
        request?.cancel()
        request = nil
    }

    private func resetOutput() {
        cancelActiveRequest()
        error = nil
        diagnostic = nil
        result = nil
        copiedResult = false
        canRetry = false
        isSentenceFavorited = false
        speech.stop()
    }

    private var trimmedInput: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var scalarCount: Int {
        trimmedInput.unicodeScalars.count
    }

    private var canTranslate: Bool {
        api.isConfigured && request == nil && !trimmedInput.isEmpty && scalarCount <= 300
    }

    private func buildSentenceFavorite(translatedText: String) -> StudyItem {
        let russian = source == .russian ? trimmedInput : translatedText
        let chinese = source == .chinese ? trimmedInput : translatedText
        return StudyItem(
            kind: .sentence,
            russianText: russian,
            chineseMeaning: chinese
        )
    }

    private func toggleSentenceFavorite(translatedText: String) {
        let item = buildSentenceFavorite(translatedText: translatedText)
        isSentenceFavorited = studyRepository.toggleFavorite(item)
    }

    private func translate() {
        guard canTranslate else { return }
        editing = false
        let input = trimmedInput
        let direction = source
        resetOutput()

        let requestID = UUID()
        activeRequestID = requestID
        request = Task {
            defer {
                if activeRequestID == requestID {
                    activeRequestID = nil
                    request = nil
                }
            }
            do {
                let outcome = try await TranslationService(api: api).translateDetailed(input, from: direction)
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                switch outcome {
                case .success(let response):
                    error = nil
                    diagnostic = nil
                    canRetry = false
                    result = response
                    isSentenceFavorited = studyRepository.contains(id: buildSentenceFavorite(translatedText: response.translation).id)
                    studyRepository.appendSessionHistory(
                        SessionHistoryEntry(
                            sourceText: input,
                            translatedText: response.translation,
                            sourceLanguage: direction
                        )
                    )
                    sessionHistory = studyRepository.recentSessionHistory()
                case .failure(let failure):
                    self.error = failure.serviceError.messageKey
                    self.diagnostic = failure
                    self.canRetry = failure.isRetryable
                }
            } catch is CancellationError {
                return
            } catch {
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                self.error = error.messageKey
                if let failure = error as? ServiceError {
                    canRetry = [.timeout, .offline, .unavailable].contains(failure)
                }
            }
        }
    }
}

private extension View {
    func translationCard() -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(Color(uiColor: .secondarySystemGroupedBackground),
                        in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct DictionaryScreen: View {
    let api: APIClient
    let studyRepository: StudyRepository

    @Environment(\.locale) private var locale
    @State private var query = ""
    @State private var entries: [Lexeme]?
    @State private var error: LocalizedStringKey?
    @State private var request: Task<Void, Never>?
    @State private var activeRequestID: UUID?
    @State private var confirmsTransmission = false
    @State private var favoritedIDs: Set<String> = []
    @State private var lookupSession: DictionaryLookupSession?
    @State private var offlineIndex: OfflineLexiconIndex?
    @State private var lookupHistory: [LookupHistoryEntry] = []
    @State private var historyLookupSelection: SelectedWordSheetItem?
    @StateObject private var speech = SpeechPlayer()

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("dictionary.input", text: $query)
                        .textInputAutocapitalization(.never)
                        .disabled(request != nil)
                        .accessibilityIdentifier("dictionary.input")
                        .onChange(of: query) {
                            cancelLookup()
                            error = nil
                            speech.stop()
                            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                            if trimmed.isEmpty {
                                entries = nil
                            } else {
                                let idx = offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()
                                offlineIndex = idx
                                let local = idx.search(trimmed)
                                entries = local.isEmpty ? nil : local
                            }
                        }
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("dictionary.clear.input")
                        .disabled(request != nil)
                    }
                }
                if request != nil {
                    HStack {
                        ProgressView("service.loading")
                        Spacer()
                        Button(ru ? "Отмена" : "取消") {
                            cancelLookup()
                        }
                    }
                } else {
                    Button("dictionary.submit") { confirmsTransmission = true }
                        .disabled(!api.isConfigured || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .accessibilityIdentifier("dictionary.submit")
                        .confirmationDialog("privacy.send", isPresented: $confirmsTransmission, titleVisibility: .visible) {
                            Button("dictionary.submit", action: lookup)
                        } message: {
                            Text("privacy.explanation")
                        }
                }
            }
            if !api.isConfigured {
                Label("service.unconfigured", systemImage: "network.slash")
                    .foregroundStyle(.secondary)
            }
            if let error { Text(error).foregroundStyle(.secondary) }
            if let entries {
                if entries.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("dictionary.empty").font(.subheadline.weight(.medium))
                        Text(
                            ru
                            ? "Проверьте орфографию, попробуйте начальную форму без ударения. Онлайн-словарь сейчас содержит проверенный базовый набор статей."
                            : "请检查拼写，或尝试输入不带重音的词条原形。当前在线词典为已核验核心词条子集，暂非全量词库。"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                ForEach(entries) { entry in
                    let candidate = StudyItem.fromLexeme(entry)
                    Section {
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.stress ?? entry.lemma).font(.headline)
                            Spacer()
                            Button {
                                if studyRepository.toggleFavorite(candidate) {
                                    favoritedIDs.insert(candidate.id)
                                } else {
                                    favoritedIDs.remove(candidate.id)
                                }
                            } label: {
                                Image(systemName: favoritedIDs.contains(candidate.id) ? "bookmark.fill" : "bookmark")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("study.favorite")
                            Button {
                                if !speech.play(entry.lemma) { error = "speech.unavailable" }
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("speech.play")
                        }
                        Text(entry.gloss).textSelection(.enabled)
                        if let source = entry.source {
                            if let revision = source.revisionLink {
                                Link("dictionary.source", destination: revision).font(.footnote)
                            }
                            if let license = source.licenseLink {
                                Link("dictionary.license", destination: license).font(.footnote)
                            }
                        }
                        if let forms = entry.forms, !forms.isEmpty {
                            DisclosureGroup("dictionary.forms") {
                                ForEach(forms.indices, id: \.self) { index in
                                    Button {
                                        if !speech.play(forms[index].surface) { error = "speech.unavailable" }
                                    } label: {
                                        LabeledContent(forms[index].label, value: forms[index].surface)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        if let examples = entry.examples, !examples.isEmpty {
                            DisclosureGroup("dictionary.examples") {
                                ForEach(examples.indices, id: \.self) { index in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(examples[index])
                                        Spacer(minLength: 4)
                                        Button {
                                            if !speech.play(examples[index]) { error = "speech.unavailable" }
                                        } label: {
                                            Image(systemName: "speaker.wave.1")
                                                .foregroundStyle(Color("PangyiAccent"))
                                        }
                                        .buttonStyle(.borderless)
                                        .accessibilityLabel("speech.play")
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if !lookupHistory.isEmpty {
                Section(ru ? "История поиска (до 40, локально)" : "查词历史（本机最多 40 条）") {
                    ForEach(lookupHistory) { item in
                        Button {
                            if let tok = RussianTextProcessor.tokenize(item.lemma).first(where: { $0.kind == .russianWord }) {
                                historyLookupSelection = SelectedWordSheetItem(token: tok, contextSentence: tok.surface)
                            } else {
                                query = item.lemma
                            }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.lemma).font(.headline).foregroundStyle(.primary)
                                    Text(item.chineseMeaning).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text(item.lookedUpAt, style: .date)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("tab.dictionary")
        .sheet(item: $historyLookupSelection, onDismiss: {
            speech.stop()
            lookupHistory = LookupHistoryStore.load()
            syncFavorites()
        }) { selection in
            WordLookupSheet(
                token: selection.token,
                contextSentence: selection.contextSentence,
                api: api,
                studyRepository: studyRepository,
                onSpeak: { speech.play($0) }
            )
        }
        .onAppear {
            if lookupSession == nil {
                lookupSession = DictionaryLookupSession(api: api)
            }
            if offlineIndex == nil {
                offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
            }
            lookupHistory = LookupHistoryStore.load()
            syncFavorites()
        }
        .onDisappear {
            cancelLookup()
            speech.stop()
        }
    }

    private func cancelLookup() {
        activeRequestID = nil
        request?.cancel()
        request = nil
    }

    private func syncFavorites() {
        favoritedIDs = Set(studyRepository.allItems().map(\.id))
    }

    private func lookup() {
        let input = query.trimmingCharacters(in: .whitespacesAndNewlines)
        cancelLookup()
        error = nil
        speech.stop()

        let idx = offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()
        offlineIndex = idx
        let localHits = idx.search(input)
        entries = localHits

        guard api.isConfigured else { return }

        let session = lookupSession ?? DictionaryLookupSession(api: api)
        lookupSession = session
        let requestID = UUID()
        activeRequestID = requestID
        request = Task {
            defer {
                if activeRequestID == requestID {
                    activeRequestID = nil
                    request = nil
                }
            }
            do {
                let remoteHits = try await session.lookup(input)
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                let merged = OfflineLexiconIndex.mergeAndDeduplicate(local: localHits, remote: remoteHits, query: input)
                entries = merged
                if let first = merged.first {
                    lookupHistory = LookupHistoryStore.record(lemma: first.lemma, chineseMeaning: first.gloss)
                }
                syncFavorites()
            } catch is CancellationError {
                return
            } catch {
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                // Preserve local offline hits when online lookup fails
                if localHits.isEmpty {
                    self.error = error.messageKey
                }
            }
        }
    }
}

@MainActor
final class SpeechPlayer: ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()

    func play(_ russian: String) -> Bool {
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else { return false }
        stop()
        let utterance = AVSpeechUtterance(string: russian)
        utterance.voice = voice
        synthesizer.speak(utterance)
        return true
    }

    func stop() { synthesizer.stopSpeaking(at: .immediate) }
}

private extension Language {
    var label: LocalizedStringKey { self == .chinese ? "language.chinese" : "language.russian" }
}

extension Error {
    var messageKey: LocalizedStringKey {
        switch self as? ServiceError {
        case .unconfigured: "service.unconfigured"
        case .offline: "service.offline"
        case .timeout: "service.timeout"
        case .quota: "service.quota"
        case .invalidInput: "service.input"
        case .authorization: "service.authorization"
        case .invalidResponse: "service.response"
        default: "service.unavailable"
        }
    }
}
