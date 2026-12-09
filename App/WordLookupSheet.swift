import SwiftUI
import PangyiCore

/// 句内点词后的底部半屏词解卡片：
/// - 自动使用 token.normalized（已剥离 U+0301 重音符）调用 DictionaryService
/// - 若存在多义/同形歧义（如 "стали" 匹配多个 Lexeme），提供候选切换，不隐瞒次选
public struct WordLookupSheet: View {
    public let token: RussianTextToken
    public let contextSentence: String
    public let api: APIClient
    public let onSpeak: (String) -> Bool

    @Environment(\.dismiss) private var dismiss
    @State private var entries: [Lexeme] = []
    @State private var selectedEntryIndex = 0
    @State private var isLoading = false
    @State private var errorKey: LocalizedStringKey?
    @State private var speechError = false
    @State private var lookupAttempt = 0

    public init(
        token: RussianTextToken,
        contextSentence: String,
        api: APIClient,
        onSpeak: @escaping (String) -> Bool
    ) {
        self.token = token
        self.contextSentence = contextSentence
        self.api = api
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
                } else if lookupAttempt == 0 {
                    Section {
                        Text("privacy.explanation")
                            .foregroundStyle(.secondary)
                        Button("dictionary.submit") { lookupAttempt += 1 }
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
                            Text("privacy.explanation")
                                .foregroundStyle(.secondary)
                            Button("dictionary.submit") { lookupAttempt += 1 }
                        }
                    }
                } else if let entry = activeEntry {
                    Section {
                        Text(entry.gloss)
                            .font(.body)
                            .textSelection(.enabled)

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
        .task(id: lookupAttempt) {
            if lookupAttempt > 0 { await loadWord() }
        }
    }

    private var activeEntry: Lexeme? {
        guard entries.indices.contains(selectedEntryIndex) else { return nil }
        return entries[selectedEntryIndex]
    }

    @MainActor
    private func loadWord() async {
        guard api.isConfigured, token.kind == .russianWord, !Task.isCancelled else { return }
        isLoading = true
        errorKey = nil
        selectedEntryIndex = 0
        defer { isLoading = false }

        do {
            let result = try await DictionaryService(api: api).lookup(token.normalized)
            try Task.checkCancellation()
            entries = result
        } catch is CancellationError {
            // Ignore task cancellation on dismiss/switch
        } catch {
            if !Task.isCancelled { errorKey = error.messageKey }
        }
    }
}
