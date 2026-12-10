import SwiftUI
import PangyiCore

public struct WordLookupSheet: View {
    public let token: RussianTextToken
    public let contextSentence: String
    public let api: APIClient
    public let studyRepository: StudyRepository
    public let onSpeak: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var entries: [Lexeme] = []
    @State private var selectedEntryIndex = 0
    @State private var isLoading = false
    @State private var errorKey: LocalizedStringKey?
    @State private var speechError = false
    @State private var isFavorited = false
    @State private var lookupAttempt: LookupAttempt?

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
        onSpeak: @escaping (String) -> Bool
    ) {
        self.token = token
        self.contextSentence = contextSentence
        self.api = api
        self.studyRepository = studyRepository
        self.onSpeak = onSpeak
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
                                Text(entries[idx].lemma).tag(idx)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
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

                        if !contextSentence.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("study.context")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(contextSentence)
                                    .font(.subheadline)
                            }
                        }

                        if let forms = entry.forms, !forms.isEmpty {
                            DisclosureGroup("dictionary.forms") {
                                ForEach(forms.indices, id: \.self) { idx in
                                    LabeledContent(forms[idx].label, value: forms[idx].surface)
                                }
                            }
                        }

                        if let examples = entry.examples, !examples.isEmpty {
                            DisclosureGroup("dictionary.examples") {
                                ForEach(examples.indices, id: \.self) { idx in
                                    Text(examples[idx])
                                        .font(.subheadline)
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
        }
        .task(id: lookupAttempt) {
            if let lookupAttempt { await loadWord(lookupAttempt) }
        }
    }

    @ViewBuilder
    private var lookupConsent: some View {
        let context = contextSentence.trimmingCharacters(in: .whitespacesAndNewlines)
        Text(context.isEmpty ? "privacy.explanation" : "privacy.lookup.context")
            .foregroundStyle(.secondary)
        Button("dictionary.submit") {
            lookupAttempt = LookupAttempt(query: token.normalized, context: context.isEmpty ? nil : context)
        }
    }

    private var activeEntry: Lexeme? {
        guard entries.indices.contains(selectedEntryIndex) else { return nil }
        return entries[selectedEntryIndex]
    }

    private func buildCandidateItem() -> StudyItem {
        StudyItem(
            kind: .word,
            russianText: token.normalized,
            stressedText: activeEntry?.stress,
            lemma: activeEntry?.lemma,
            chineseMeaning: activeEntry?.gloss ?? "",
            contextSentence: contextSentence
        )
    }

    private func syncFavoriteState() {
        isFavorited = studyRepository.contains(id: buildCandidateItem().id)
    }

    private func toggleWordFavorite() {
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
            syncFavoriteState()
        } catch is CancellationError {
        } catch {
            if !Task.isCancelled { errorKey = error.messageKey }
        }
    }
}
