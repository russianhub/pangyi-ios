import SwiftUI
#if canImport(UIKit)
import UIKit
#endif
import PangyiCore

public struct WordLookupSheet: View {
    public let token: RussianTextToken
    public let contextSentence: String
    public let api: APIClient
    public let studyRepository: StudyRepository
    public let onSpeak: (String) -> Bool
    public let sourceArticleID: String?
    public let sourceArticleTitle: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @AppStorage("quickLookupAuthorized") private var quickLookupAuthorized = false
    @State private var entries: [Lexeme] = []
    @State private var selectedEntryIndex = 0
    @State private var isLoading = false
    @State private var errorKey: LocalizedStringKey?
    @State private var speechError = false
    @State private var isFavorited = false
    @State private var copiedStressedWord = false
    @State private var lookupAttempt: LookupAttempt?

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private var minimizedContext: String? {
        DictionaryService.minimizeContext(contextSentence, around: token.normalized, maxScalars: 500)
    }

    private struct LookupAttempt: Equatable {
        let id = UUID()
        let query: String
        let context: String?
    }

    public init(
        token: RussianTextToken,
        contextSentence: String,
        api: APIClient,
        studyRepository: StudyRepository,
        onSpeak: @escaping (String) -> Bool,
        sourceArticleID: String? = nil,
        sourceArticleTitle: String? = nil
    ) {
        self.token = token
        self.contextSentence = contextSentence
        self.api = api
        self.studyRepository = studyRepository
        self.onSpeak = onSpeak
        self.sourceArticleID = sourceArticleID
        self.sourceArticleTitle = sourceArticleTitle
    }

    public var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(activeEntry?.stress ?? token.surface)
                                .font(.title2.weight(.semibold))
                            if let activeEntry, activeEntry.lemma != token.normalized {
                                Text(activeEntry.lemma)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Button {
                            let textToCopy = activeEntry?.stress ?? activeEntry?.lemma ?? token.surface
                            #if canImport(UIKit)
                            UIPasteboard.general.string = textToCopy
                            if AppPreferencesStore.load().hapticsEnabled {
                                UINotificationFeedbackGenerator().notificationOccurred(.success)
                            }
                            #endif
                            copiedStressedWord = true
                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                copiedStressedWord = false
                            }
                        } label: {
                            Image(systemName: copiedStressedWord ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.title3)
                                .foregroundStyle(copiedStressedWord ? .green : .secondary)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(ru ? "Копировать слово" : "复制俄语词形")
                        if activeEntry != nil {
                            Button {
                                toggleWordFavorite()
                            } label: {
                                Image(systemName: isFavorited ? "bookmark.fill" : "bookmark")
                                    .font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel("study.favorite")
                        }
                        Button {
                            let targetWord = activeEntry?.lemma ?? token.normalized
                            speechError = !onSpeak(targetWord)
                        } label: {
                            Image(systemName: "speaker.wave.2.fill")
                                .font(.title3)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("speech.play")
                    }
                    .padding(.vertical, 2)

                    if speechError {
                        Text("speech.unavailable")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if entries.count > 1 {
                    Section {
                        Picker("", selection: $selectedEntryIndex) {
                            ForEach(entries.indices, id: \.self) { idx in
                                Text(entries[idx].stress ?? entries[idx].lemma).tag(idx)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .onChange(of: selectedEntryIndex) {
                            copiedStressedWord = false
                            syncFavoriteState()
                        }
                    }
                }

                if !api.isConfigured {
                    Section {
                        Label("service.unconfigured", systemImage: "network.slash")
                            .foregroundStyle(.secondary)
                    }
                } else if lookupAttempt == nil {
                    Section {
                        lookupConsent
                    }
                } else if isLoading {
                    Section {
                        HStack {
                            ProgressView("service.loading")
                            Spacer()
                        }
                    }
                } else if let errorKey {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorKey)
                                .foregroundStyle(.secondary)
                            lookupConsent
                        }
                    }
                } else if let entry = activeEntry {
                    Section {
                        Text(entry.gloss)
                            .font(.body)
                            .textSelection(.enabled)

                        if let context = minimizedContext, !context.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("study.context")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(context)
                                    .font(.subheadline)
                            }
                        }

                        if let forms = entry.forms, !forms.isEmpty {
                            DisclosureGroup("dictionary.forms") {
                                ForEach(forms.indices, id: \.self) { idx in
                                    Button {
                                        speechError = !onSpeak(forms[idx].surface)
                                    } label: {
                                        LabeledContent(forms[idx].label, value: forms[idx].surface)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        if let examples = entry.examples, !examples.isEmpty {
                            DisclosureGroup("dictionary.examples") {
                                ForEach(examples.indices, id: \.self) { idx in
                                    HStack(alignment: .top, spacing: 8) {
                                        Text(examples[idx])
                                            .font(.subheadline)
                                        Spacer(minLength: 4)
                                        Button {
                                            speechError = !onSpeak(examples[idx])
                                        } label: {
                                            Image(systemName: "speaker.wave.1")
                                                .foregroundStyle(Color("PangyiAccent"))
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                }
                            }
                        }

                        if let source = entry.source {
                            HStack(spacing: 16) {
                                if let revision = source.revisionLink {
                                    Link("dictionary.source", destination: revision)
                                        .font(.footnote)
                                }
                                if let license = source.licenseLink {
                                    Link("dictionary.license", destination: license)
                                        .font(.footnote)
                                }
                            }
                        }
                    }
                } else {
                    Section {
                        Text("dictionary.empty")
                            .foregroundStyle(.secondary)
                    }
                }

                if quickLookupAuthorized {
                    Section {
                        Button(role: .destructive) {
                            quickLookupAuthorized = false
                        } label: {
                            Label(
                                ru ? "Отозвать разрешение быстрого поиска" : "撤回快捷查词自动授权",
                                systemImage: "hand.raised"
                            )
                        }
                        .accessibilityIdentifier("lookup.revoke")
                    }
                }
            }
            .navigationTitle(token.normalized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel("dictionary.close")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .onAppear {
            syncFavoriteState()
            if quickLookupAuthorized && api.isConfigured && lookupAttempt == nil {
                lookupAttempt = LookupAttempt(query: token.normalized, context: minimizedContext)
            }
        }
        .task(id: lookupAttempt) {
            if let lookupAttempt { await loadWord(lookupAttempt) }
        }
    }

    @ViewBuilder
    private var lookupConsent: some View {
        let context = minimizedContext ?? ""
        Text(context.isEmpty ? "privacy.explanation" : "privacy.lookup.context")
            .foregroundStyle(.secondary)
        Button("dictionary.submit") {
            lookupAttempt = LookupAttempt(query: token.normalized, context: context.isEmpty ? nil : context)
        }
        .accessibilityIdentifier("lookup.submitOnce")

        if !quickLookupAuthorized {
            Button(ru ? "Разрешить быстрый поиск (можно отозвать)" : "授权快捷查词（可随时撤回）") {
                quickLookupAuthorized = true
                lookupAttempt = LookupAttempt(query: token.normalized, context: context.isEmpty ? nil : context)
            }
            .accessibilityIdentifier("lookup.authorize")
        }
    }

    private var activeEntry: Lexeme? {
        guard entries.indices.contains(selectedEntryIndex) else { return nil }
        return entries[selectedEntryIndex]
    }

    private func buildCandidateItem() -> StudyItem {
        if let activeEntry {
            return StudyItem.fromLexeme(
                activeEntry,
                surface: token.normalized,
                contextSentence: minimizedContext,
                sourceArticleID: sourceArticleID,
                sourceArticleTitle: sourceArticleTitle
            )
        }
        return StudyItem(
            kind: .word,
            russianText: token.normalized,
            stressedText: nil,
            lemma: nil,
            chineseMeaning: "",
            contextSentence: minimizedContext,
            sourceArticleID: sourceArticleID,
            sourceArticleTitle: sourceArticleTitle
        )
    }

    private func syncFavoriteState() {
        isFavorited = studyRepository.contains(id: buildCandidateItem().id)
    }

    private func toggleWordFavorite() {
        #if canImport(UIKit)
        if AppPreferencesStore.load().hapticsEnabled {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
        #endif
        let item = buildCandidateItem()
        isFavorited = studyRepository.toggleFavorite(item)
    }

    @MainActor
    private func loadWord(_ attempt: LookupAttempt) async {
        guard api.isConfigured, token.kind == .russianWord, !Task.isCancelled else { return }
        isLoading = true
        errorKey = nil
        selectedEntryIndex = 0
        defer { isLoading = false }

        do {
            let result = try await DictionaryService(api: api).lookup(attempt.query, context: attempt.context)
            try Task.checkCancellation()
            entries = result
            if let first = result.first {
                LookupHistoryStore.record(lemma: first.lemma, chineseMeaning: first.gloss)
            }
            syncFavoriteState()
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { errorKey = error.messageKey }
        }
    }
}

struct QuickLookupScreen: View {
    let api: APIClient
    let studyRepository: StudyRepository
    let ru: Bool

    @AppStorage("quickLookupAuthorized") private var quickLookupAuthorized = false
    @State private var wordInput = ""
    @State private var contextInput = ""
    @State private var entries: [Lexeme]?
    @State private var errorKey: LocalizedStringKey?
    @State private var request: Task<Void, Never>?
    @State private var activeRequestID: UUID?
    @State private var favoritedIDs: Set<String> = []
    @State private var lookupSession: DictionaryLookupSession?
    @StateObject private var speech = SpeechPlayer()

    var body: some View {
        List {
            Section {
                TextField(
                    ru ? "Введите русское слово или форму" : "输入要查的俄语单词或变格变位词形",
                    text: $wordInput
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .accessibilityIdentifier("lookup.wordInput")

                TextField(
                    ru ? "Необязательно: предложение для контекста" : "可选：粘贴或输入所在句子（仅发送单句语境）",
                    text: $contextInput,
                    axis: .vertical
                )
                .lineLimit(1...3)
                .accessibilityIdentifier("lookup.contextInput")

                Text(
                    ru
                    ? "Буфер обмена не отслеживается. Отправляются только выбранное слово и одна фраза контекста."
                    : "不会监听剪贴板；仅在你点击查询时发送所选单词和最小化后的单句语境。"
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Section {
                Toggle(
                    ru ? "Разрешить быстрый поиск без повторного запроса" : "允许快捷查词（可随时撤回）",
                    isOn: $quickLookupAuthorized
                )
                .accessibilityIdentifier("lookup.consentToggle")

                if request != nil {
                    HStack {
                        ProgressView("service.loading")
                        Spacer()
                        Button(ru ? "Отмена" : "取消") {
                            cancelRequest()
                        }
                    }
                } else {
                    Button(ru ? "Найти сейчас" : "查询释义") {
                        performLookup()
                    }
                    .disabled(!api.isConfigured || !quickLookupAuthorized || trimmedWord.isEmpty)
                    .accessibilityIdentifier("lookup.searchButton")
                }

                if !quickLookupAuthorized {
                    Text(
                        ru
                        ? "Включите разрешение выше, чтобы отправлять запрос в онлайн-словарь."
                        : "首次使用请先开启上方授权开关；关闭后不会发送任何查词请求。"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }

            if !api.isConfigured {
                Section {
                    Label("service.unconfigured", systemImage: "network.slash")
                        .foregroundStyle(.secondary)
                }
            }

            if let errorKey {
                Section {
                    Text(errorKey).foregroundStyle(.secondary)
                }
            }

            if let entries {
                if entries.isEmpty {
                    Section {
                        Text("dictionary.empty").foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(entries) { entry in
                        let candidate = StudyItem.fromLexeme(
                            entry,
                            surface: trimmedWord,
                            contextSentence: DictionaryService.minimizeContext(contextInput, around: trimmedWord)
                        )
                        Section {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(entry.stress ?? entry.lemma).font(.headline)
                                    Text(entry.gloss).font(.subheadline)
                                }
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
                                    if !speech.play(entry.lemma) { errorKey = "speech.unavailable" }
                                } label: {
                                    Image(systemName: "speaker.wave.2")
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("speech.play")
                            }

                            if let source = entry.source {
                                HStack(spacing: 14) {
                                    if let rev = source.revisionLink {
                                        Link("dictionary.source", destination: rev).font(.footnote)
                                    }
                                    if let lic = source.licenseLink {
                                        Link("dictionary.license", destination: lic).font(.footnote)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle(ru ? "Быстрый поиск" : "快捷查词")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if lookupSession == nil {
                lookupSession = DictionaryLookupSession(api: api)
            }
            favoritedIDs = Set(studyRepository.allItems().map(\.id))
        }
        .onDisappear {
            cancelRequest()
            speech.stop()
        }
    }

    private var trimmedWord: String {
        wordInput.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func cancelRequest() {
        activeRequestID = nil
        request?.cancel()
        request = nil
    }

    private func performLookup() {
        guard api.isConfigured, quickLookupAuthorized, !trimmedWord.isEmpty else { return }
        cancelRequest()
        errorKey = nil
        entries = nil
        let session = lookupSession ?? DictionaryLookupSession(api: api)
        lookupSession = session
        let word = trimmedWord
        let ctx = DictionaryService.minimizeContext(contextInput, around: word)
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
                let result = try await session.lookup(word, context: ctx)
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                entries = result
                if let first = result.first {
                    _ = LookupHistoryStore.record(lemma: first.lemma, chineseMeaning: first.gloss)
                }
                favoritedIDs = Set(studyRepository.allItems().map(\.id))
            } catch is CancellationError {
                return
            } catch {
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                self.errorKey = error.messageKey
            }
        }
    }
}
