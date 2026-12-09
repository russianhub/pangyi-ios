import AVFoundation
import SwiftUI
import PangyiCore
import UIKit

struct TranslationScreen: View {
    let api: APIClient
    @State private var text = ""
    @State private var source = Language.chinese
    @State private var result: Translation?
    @State private var error: LocalizedStringKey?
    @State private var request: Task<Void, Never>?
    @State private var confirmsTransmission = false
    @State private var selectedWord: RussianTextToken?
    @StateObject private var speech = SpeechPlayer()

    var body: some View {
        Form {
            Section {
                HStack {
                    Text(source.label)
                    Spacer()
                    Button {
                        source = source.opposite
                        result = nil
                        error = nil
                        speech.stop()
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("translate.swap")
                    Spacer()
                    Text(source.opposite.label)
                }
                .disabled(request != nil)
                TextEditor(text: $text)
                    .frame(minHeight: 116)
                    .accessibilityLabel("translate.input")
                    .disabled(request != nil)
                    .onChange(of: text) {
                        result = nil
                        error = nil
                        speech.stop()
                    }
                Button("translate.submit") { confirmsTransmission = true }
                    .disabled(!canTranslate)
                    .accessibilityIdentifier("translation.submit")
                    .confirmationDialog("privacy.send", isPresented: $confirmsTransmission, titleVisibility: .visible) {
                        Button("translate.submit", action: translate)
                    } message: {
                        Text("privacy.explanation")
                    }
            } header: {
                Text("translate.input")
            }
            if !api.isConfigured {
                Label("service.unconfigured", systemImage: "network.slash")
                    .foregroundStyle(.secondary)
            }
            if request != nil { ProgressView("service.loading") }
            if let error { Text(error).foregroundStyle(.secondary).accessibilityAddTraits(.updatesFrequently) }
            if let result {
                Section("translate.result") {
                    if source.opposite == .russian {
                        RussianInteractiveText(text: result.translation, selectedToken: selectedWord) {
                            speech.stop()
                            selectedWord = $0
                        }
                        .contextMenu {
                            Button("translate.copy", systemImage: "doc.on.doc") {
                                UIPasteboard.general.string = result.translation
                            }
                        }
                        Button("speech.play", systemImage: "speaker.wave.2") {
                            if !speech.play(result.translation) { error = "speech.unavailable" }
                        }
                    } else {
                        Text(result.translation).textSelection(.enabled)
                    }
                }
            }
        }
        .navigationTitle("tab.translate")
        .sheet(isPresented: Binding(
            get: { selectedWord != nil },
            set: { if !$0 { selectedWord = nil } }
        ), onDismiss: { speech.stop() }) {
            if let selectedWord, let result {
                WordLookupSheet(token: selectedWord, contextSentence: result.translation, api: api, onSpeak: speech.play)
            }
        }
        .onDisappear {
            request?.cancel()
            request = nil
            speech.stop()
        }
    }

    private var canTranslate: Bool {
        api.isConfigured && request == nil && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func translate() {
        let input = text
        let direction = source
        error = nil
        result = nil
        speech.stop()
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            do {
                let response = try await TranslationService(api: api).translate(input, from: direction)
                try Task.checkCancellation()
                result = response
            } catch {
                if !Task.isCancelled { self.error = error.messageKey }
            }
        }
    }
}

struct DictionaryScreen: View {
    let api: APIClient
    @State private var query = ""
    @State private var entries: [Lexeme]?
    @State private var error: LocalizedStringKey?
    @State private var request: Task<Void, Never>?
    @State private var confirmsTransmission = false
    @StateObject private var speech = SpeechPlayer()

    var body: some View {
        List {
            Section {
                TextField("dictionary.input", text: $query)
                    .textInputAutocapitalization(.never)
                    .disabled(request != nil)
                    .onChange(of: query) {
                        entries = nil
                        error = nil
                        speech.stop()
                    }
                Button("dictionary.submit") { confirmsTransmission = true }
                    .disabled(!api.isConfigured || request != nil
                              || query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .confirmationDialog("privacy.send", isPresented: $confirmsTransmission, titleVisibility: .visible) {
                        Button("dictionary.submit", action: lookup)
                    } message: {
                        Text("privacy.explanation")
                    }
            }
            if !api.isConfigured {
                Label("service.unconfigured", systemImage: "network.slash")
                    .foregroundStyle(.secondary)
            }
            if request != nil { ProgressView("service.loading") }
            if let error { Text(error).foregroundStyle(.secondary) }
            if let entries {
                if entries.isEmpty { Text("dictionary.empty").foregroundStyle(.secondary) }
                ForEach(entries) { entry in
                    Section {
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.stress ?? entry.lemma).font(.headline)
                            Spacer()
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
                                    LabeledContent(forms[index].label, value: forms[index].surface)
                                }
                            }
                        }
                        if let examples = entry.examples, !examples.isEmpty {
                            DisclosureGroup("dictionary.examples") {
                                ForEach(examples.indices, id: \.self) { index in
                                    Text(examples[index])
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("tab.dictionary")
        .onDisappear {
            request?.cancel()
            request = nil
            speech.stop()
        }
    }

    private func lookup() {
        let input = query
        error = nil
        entries = nil
        speech.stop()
        request = Task {
            defer { if !Task.isCancelled { request = nil } }
            do {
                let response = try await DictionaryService(api: api).lookup(input)
                try Task.checkCancellation()
                entries = response
            } catch {
                if !Task.isCancelled { self.error = error.messageKey }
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
