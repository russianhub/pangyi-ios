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
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var proManager: ProMembershipManager
    @EnvironmentObject private var accountSession: AccountSessionObservable
    @State private var text = ""
    @State private var lastClearedText: String?
    @State private var source = Language.chinese
    @State private var swapDegrees: Double = 0
    @State private var result: Translation?
    @State private var error: LocalizedStringKey?
    @State private var diagnostic: TranslationDiagnostic?
    @State private var request: Task<Void, Never>?
    @State private var activeRequestID: UUID?
    @FocusState private var editing: Bool
    @State private var canRetry = false
    @State private var selectedWord: SelectedWordSheetItem?
    @State private var showingStressAnnotator = false
    @State private var showingProPaywall = false
    @State private var latestQuota: TranslationQuotaInfo? = nil
    @State private var copiedResult = false
    @State private var showStressedTranslation = false
    @State private var cachedStressIndex: OfflineLexiconIndex? = nil
    @State private var isSentenceFavorited = false
    @State private var sessionHistory: [SessionHistoryEntry] = []
    @StateObject private var speech = SpeechPlayer()

    private var ru: Bool { locale.language.languageCode?.identifier == "ru" }

    private var starterPhrases: [String] {
        if source == .chinese {
            return ["你好，请问地铁站在哪里？", "我在大学学习俄语。", "非常感谢你的帮助！"]
        } else {
            return ["Привет! Как твои дела?", "Я учусь в университете.", "Большое спасибо за помощь!"]
        }
    }

    private var brandGradient: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.14, green: 0.36, blue: 0.88), Color(red: 0.02, green: 0.58, blue: 0.64)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    init(api: APIClient, studyRepository: StudyRepository) {
        self.api = api
        self.studyRepository = studyRepository
    }

    private var translateQuotaBar: some View {
        let isPro = proManager.isPro
        let remaining = latestQuota?.remaining ?? proManager.entitlement.quota.translateRemaining
        let limit = latestQuota?.limit ?? (isPro ? 100 : 10)
        return Button {
            showingProPaywall = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: isPro ? "crown.fill" : "sparkles")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(isPro ? Color.orange : Color("PangyiAccent"))
                Text(
                    isPro
                        ? (ru ? "Pro · Осталось \(remaining)/\(limit) переводов сегодня" : "Pro 会员 · 今日剩余 \(remaining)/\(limit) 次在线翻译")
                        : (ru ? "Бесплатно · \(remaining)/\(limit) в день · Pro → 100/день" : "今日免费额度 \(remaining)/\(limit) · 升级 Pro 享 100 次/天")
                )
                .font(.caption.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                (isPro ? Color.orange : Color("PangyiAccent")).opacity(colorScheme == .dark ? 0.16 : 0.08),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("translation.quotaBar")
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                languageSwitchPill
                translateQuotaBar
                composer
                if !api.isConfigured {
                    Label("service.unconfigured", systemImage: "network.slash")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                if let error {
                    VStack(alignment: .leading, spacing: 8) {
                        Label { Text(error) } icon: {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        }
                        .font(.subheadline.weight(.medium))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("translation.error")
                        .accessibilityAddTraits(.updatesFrequently)

                        if let diagnostic {
                            Text(diagnostic.label(ru: ru))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .accessibilityIdentifier("translation.diagnostic")

                            if diagnostic.isUserQuotaExceeded && !proManager.isPro {
                                Button {
                                    showingProPaywall = true
                                } label: {
                                    Label(
                                        ru ? "Открыть Pro · 100 переводов в день" : "升级旁译 Pro · 立即解锁每日 100 次翻译",
                                        systemImage: "crown.fill"
                                    )
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(brandGradient, in: Capsule())
                                }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("translation.upgradePro")
                            }
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(colorScheme == .dark ? 0.16 : 0.09), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                if let result {
                    resultCard(result)
                }
                if source == .russian, !trimmedInput.isEmpty, !editing {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(ru ? "Разбор по словам" : "原文逐词点查", systemImage: "hand.tap.fill")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.teal)
                            Spacer()
                            Button {
                                if !speech.play(trimmedInput) { error = "speech.unavailable" }
                            } label: {
                                Label("speech.play", systemImage: "speaker.wave.2.fill")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color.teal.opacity(0.14), in: Capsule())
                                    .foregroundStyle(.teal)
                            }
                            .buttonStyle(.plain)
                        }
                        RussianInteractiveText(text: trimmedInput, selectedToken: selectedWord?.token) { token in
                            selectedWord = SelectedWordSheetItem(token: token, contextSentence: trimmedInput)
                        }
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.045), lineWidth: 1)
                    )
                }
                if !sessionHistory.isEmpty, !editing {
                    history
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("tab.translate")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showingStressAnnotator = true
                } label: {
                    Label(ru ? "Ударения" : "全文注音", systemImage: "sparkles")
                        .font(.caption.weight(.bold))
                }
            }
        }
        .sheet(isPresented: $showingStressAnnotator) {
            RussianStressAnnotatorSheet(
                ru: ru,
                initialText: source == .russian ? trimmedInput : (result?.translation ?? "")
            )
        }
        .sheet(isPresented: $showingProPaywall) {
            PangyiProPaywallView(ru: ru)
                .environmentObject(proManager)
                .environmentObject(accountSession)
        }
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

    private var languageSwitchPill: some View {
        HStack(spacing: 8) {
            Text(source.label)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.20 : 0.10), in: Capsule())
                .foregroundStyle(Color("PangyiAccent"))

            Button {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.78)) {
                    swapDegrees += 180
                    source = source.opposite
                    resetOutput()
                }
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.subheadline.weight(.bold))
                    .rotationEffect(.degrees(swapDegrees))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(brandGradient, in: Circle())
                    .shadow(color: Color("PangyiAccent").opacity(0.28), radius: 6, y: 2)
            }
            .accessibilityLabel("translate.swap")
            .accessibilityIdentifier("translation.swap")

            Text(source.opposite.label)
                .font(.subheadline.weight(.bold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), in: Capsule())
                .foregroundStyle(.primary)
        }
        .padding(8)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        .overlay(Capsule().stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 1))
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.16 : 0.03), radius: 6, y: 2)
        .disabled(request != nil)
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 14) {
            TextField(LocalizedStringKey(source == .chinese ? "translate.hint.zh" : "translate.hint.ru"),
                      text: $text, axis: .vertical)
                .font(.title3)
                .lineLimit(3...8)
                .focused($editing)
                .accessibilityLabel("translate.input")
                .accessibilityIdentifier("translation.input")
                .disabled(request != nil)
                .onChange(of: text) { resetOutput() }

            if text.isEmpty && !editing {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(starterPhrases, id: \.self) { sample in
                            Button {
                                text = sample
                            } label: {
                                Text(sample)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 6)
                                    .background(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), in: Capsule())
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Divider()

            HStack(spacing: 10) {
                if editing {
                    Button { editing = false } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 36, height: 36)
                            .background(Color.primary.opacity(0.06), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("translate.hideKeyboard")
                } else if text.isEmpty {
                    PasteButton(payloadType: String.self) { strings in
                        if let first = strings.first { text = first }
                    }
                    .buttonStyle(.borderless)
                }

                Spacer()

                Text("\(scalarCount)/300")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background((scalarCount > 300 ? Color.red : Color.secondary).opacity(0.12), in: Capsule())
                    .foregroundStyle(scalarCount > 300 ? Color.red : Color.secondary)

                if !text.isEmpty {
                    Button {
                        lastClearedText = text
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("translate.clear.input")
                    .disabled(request != nil)
                } else if let cleared = lastClearedText, !cleared.isEmpty {
                    Button {
                        text = cleared
                        lastClearedText = nil
                    } label: {
                        Label(ru ? "Вернуть" : "撤回", systemImage: "arrow.uturn.backward")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("translation.undoClear")
                    .disabled(request != nil)
                }
            }

            if request != nil {
                HStack {
                    ProgressView("translate.loading")
                    Spacer()
                    Button("translate.cancel") {
                        cancelActiveRequest()
                    }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("translation.cancel")
                }
                .frame(minHeight: 48)
            } else {
                Button(action: translate) {
                    Label {
                        Text(LocalizedStringKey(canRetry ? "translate.retry" : "translate.submit"))
                    } icon: {
                        Image(systemName: canRetry ? "arrow.clockwise" : "sparkles")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.plain)
                .foregroundStyle(canTranslate ? Color.white : Color.secondary)
                .background {
                    if canTranslate {
                        brandGradient
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    } else {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color(uiColor: .tertiarySystemFill))
                    }
                }
                .shadow(color: canTranslate ? Color("PangyiAccent").opacity(0.24) : .clear, radius: 8, y: 3)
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
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .padding(18)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.05), lineWidth: 1)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.18 : 0.04), radius: 10, y: 4)
    }

    private func resultCard(_ result: Translation) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            let annotatedTranslation: String = {
                guard source.opposite == .russian, showStressedTranslation else { return result.translation }
                let idx = cachedStressIndex ?? OfflineLexiconIndex.loadFromMainBundle()
                return RussianStressAnnotator.annotate(result.translation, using: idx).annotatedText
            }()

            HStack {
                Label("translate.result", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color("PangyiAccent"))
                Spacer()
                if source.opposite == .russian {
                    Button {
                        #if canImport(UIKit)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UISelectionFeedbackGenerator().selectionChanged()
                        }
                        #endif
                        if cachedStressIndex == nil {
                            cachedStressIndex = OfflineLexiconIndex.loadFromMainBundle()
                        }
                        withAnimation(.snappy(duration: 0.2)) {
                            showStressedTranslation.toggle()
                        }
                    } label: {
                        Label(
                            showStressedTranslation ? (ru ? "Ударения вкл" : "重音已标") : (ru ? "Ударения" : "标重音"),
                            systemImage: "textformat.abc"
                        )
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            (showStressedTranslation ? Color.red : Color.primary).opacity(showStressedTranslation ? 0.16 : 0.08),
                            in: Capsule()
                        )
                        .foregroundStyle(showStressedTranslation ? .red : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            if source.opposite == .russian {
                if showStressedTranslation {
                    StressedRussianText(annotatedTranslation)
                        .font(.title3.weight(.medium))
                        .lineSpacing(4)
                        .textSelection(.enabled)
                } else {
                    RussianInteractiveText(
                        text: result.translation,
                        selectedToken: selectedWord?.token
                    ) { token in
                        selectedWord = SelectedWordSheetItem(token: token, contextSentence: result.translation)
                    }
                }
            } else {
                Text(result.translation)
                    .font(.title3.weight(.medium))
                    .lineSpacing(4)
                    .textSelection(.enabled)
            }

            HStack(spacing: 8) {
                if source.opposite == .russian {
                    Button {
                        #if canImport(UIKit)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        #endif
                        if !speech.play(result.translation) { error = "speech.unavailable" }
                    } label: {
                        Label("speech.play", systemImage: "speaker.wave.2.fill")
                            .font(.caption.weight(.semibold))
                            .padding(.horizontal, 11)
                            .padding(.vertical, 8)
                            .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)

                    Button {
                        #if canImport(UIKit)
                        if AppPreferencesStore.load().hapticsEnabled {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        }
                        #endif
                        if !speech.play(result.translation, rateMultiplier: 0.70) { error = "speech.unavailable" }
                    } label: {
                        Text("0.7×")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(Color("PangyiAccent").opacity(0.10), in: Capsule())
                            .foregroundStyle(Color("PangyiAccent"))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ru ? "Медленно" : "慢速朗读")
                }

                Spacer()

                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    #endif
                    toggleSentenceFavorite(translatedText: result.translation)
                } label: {
                    Label(
                        isSentenceFavorited ? (ru ? "Сохранено" : "已收藏") : (ru ? "Сохранить" : "收藏"),
                        systemImage: isSentenceFavorited ? "bookmark.fill" : "bookmark"
                    )
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 8)
                    .background((isSentenceFavorited ? Color.orange : Color.primary).opacity(0.10), in: Capsule())
                    .foregroundStyle(isSentenceFavorited ? .orange : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("study.favorite")

                Button {
                    #if canImport(UIKit)
                    if AppPreferencesStore.load().hapticsEnabled {
                        UINotificationFeedbackGenerator().notificationOccurred(.success)
                    }
                    #endif
                    UIPasteboard.general.string = showStressedTranslation ? annotatedTranslation : result.translation
                    copiedResult = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { copiedResult = false }
                } label: {
                    Label(copiedResult ? (ru ? "Скопировано" : "已复制") : (ru ? "Копия" : "复制"),
                          systemImage: copiedResult ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background((copiedResult ? Color.green : Color.primary).opacity(0.10), in: Capsule())
                        .foregroundStyle(copiedResult ? .green : .primary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("translate.copy")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: colorScheme == .dark
                    ? [Color(red: 0.13, green: 0.19, blue: 0.29), Color(uiColor: .secondarySystemGroupedBackground)]
                    : [Color(red: 0.94, green: 0.97, blue: 1.0), Color.white],
                startPoint: .topLeading, endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color("PangyiAccent").opacity(colorScheme == .dark ? 0.30 : 0.18), lineWidth: 1.2)
        )
        .shadow(color: .black.opacity(colorScheme == .dark ? 0.20 : 0.05), radius: 10, y: 4)
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("history.session", systemImage: "clock.arrow.circlepath")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.secondary)
                Spacer()
                Button(role: .destructive) {
                    studyRepository.clearSessionHistory()
                    sessionHistory = []
                } label: {
                    Image(systemName: "trash")
                        .font(.subheadline)
                        .frame(width: 34, height: 34)
                }
                .accessibilityLabel("history.clear")
            }
            ForEach(sessionHistory) { item in
                Divider()
                Button {
                    text = item.sourceText
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.sourceText).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                        Text(item.translatedText).font(.subheadline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.045), lineWidth: 1)
        )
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
                let bearer = accountSession.session?.token
                let outcome = try await TranslationService(api: api).translateDetailed(
                    input,
                    from: direction,
                    bearerToken: bearer
                )
                guard activeRequestID == requestID, !Task.isCancelled else { return }
                switch outcome {
                case .success(let response):
                    error = nil
                    diagnostic = nil
                    canRetry = false
                    result = response
                    if let quota = response.quota {
                        latestQuota = quota
                    }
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

    func play(_ russian: String, rateMultiplier: Float? = nil) -> Bool {
        let plain = RussianTextProcessor.stripAcuteAccents(from: russian)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !plain.isEmpty else { return false }
        guard let voice = AVSpeechSynthesisVoice(language: "ru-RU") else { return false }
        stop()
        let utterance = AVSpeechUtterance(string: plain)
        utterance.voice = voice
        let prefRate = rateMultiplier ?? Float(AppPreferencesStore.load().speechRate)
        let rawRate = AVSpeechUtteranceDefaultSpeechRate * prefRate
        utterance.rate = min(max(rawRate, AVSpeechUtteranceMinimumSpeechRate), AVSpeechUtteranceMaximumSpeechRate)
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


// MARK: - ✨ 离线俄语全文重音标注与词形分析器（毫秒级离线注音 + 逐词词形释义）

struct RussianStressAnnotatorSheet: View {
    let ru: Bool
    let initialText: String

    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = BilingualSpeechEngine()

    @State private var inputText: String
    @State private var result: RussianStressAnnotationResult?
    @State private var selectedToken: AnnotatedRussianToken?
    @State private var copiedBanner = false
    @State private var offlineIndex: OfflineLexiconIndex?

    private let sampleTexts: [(label: String, text: String)] = [
        ("日常问候", "Привет! Как дела? Сегодня хорошая погода, я иду в университет учиться русскому языку."),
        ("贝加尔湖", "Озеро Байкал находится в Сибири. Это самое глубокое озеро на планете и чудо природы."),
        ("莫斯科", "Москва — столица России. В центре города находится Красная площадь и старинный Кремль.")
    ]

    init(ru: Bool, initialText: String) {
        self.ru = ru
        self.initialText = initialText
        let seed = initialText.trimmingCharacters(in: .whitespacesAndNewlines)
        _inputText = State(initialValue: seed.isEmpty ? "Привет! Я изучаю русский язык каждый день." : seed)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 示例快捷填充条
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(sampleTexts, id: \.label) { sample in
                                Button {
                                    inputText = sample.text
                                    runAnnotation()
                                } label: {
                                    Text(sample.label)
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 6)
                                        .background(Color("PangyiAccent").opacity(0.12), in: Capsule())
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // 文本输入区
                    VStack(alignment: .leading, spacing: 8) {
                        Text(ru ? "Вставьте русский текст" : "粘贴或输入任意俄语段落（离线毫秒级标重音）")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextEditor(text: $inputText)
                            .frame(minHeight: 96)
                            .padding(8)
                            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                        Button {
                            runAnnotation()
                        } label: {
                            Label(ru ? "Расставить ударения офлайн" : "一键离线标注全篇重音与词形", systemImage: "wand.and.stars")
                                .font(.subheadline.weight(.bold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(
                                    LinearGradient(
                                        colors: [Color(red: 0.13, green: 0.42, blue: 0.88), Color(red: 0.05, green: 0.60, blue: 0.62)],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    in: RoundedRectangle(cornerRadius: 14, style: .continuous)
                                )
                                .foregroundStyle(.white)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(14)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                    // 标注结果展示卡
                    if let res = result {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Label(
                                    ru ? "Ударения: \(res.annotatedWordCount)/\(res.totalRussianWords)" : "已识别词形 \(res.matchedWordCount)/\(res.totalRussianWords) 词（\(res.coveragePercent)%）",
                                    systemImage: "checkmark.seal.fill"
                                )
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.teal)
                                Spacer()
                                Button {
                                    _ = speech.speakRussian(res.annotatedText, lineID: "annotator-full", ru: ru)
                                } label: {
                                    Image(systemName: "speaker.wave.2.fill")
                                        .font(.caption)
                                        .padding(7)
                                        .background(Color("PangyiAccent").opacity(0.14), in: Circle())
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    UIPasteboard.general.string = res.annotatedText
                                    withAnimation(.snappy) { copiedBanner = true }
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        withAnimation(.snappy) { copiedBanner = false }
                                    }
                                } label: {
                                    Label(copiedBanner ? (ru ? "Скопировано" : "已复制") : (ru ? "Копировать" : "复制"), systemImage: "doc.on.doc")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Color("PangyiAccent").opacity(0.14), in: Capsule())
                                        .foregroundStyle(Color("PangyiAccent"))
                                }
                                .buttonStyle(.plain)
                            }

                            StressedRussianText(res.annotatedText)
                                .font(.title3.weight(.medium))
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color("PangyiAccent").opacity(0.24), lineWidth: 1.2)
                        )

                        // 逐词词形解析胶囊流
                        let wordTokens = res.tokens.filter(\.isRussianWord)
                        if !wordTokens.isEmpty {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(ru ? "Разбор слов (нажмите для перевода)" : "逐词词形与释义（点击任意词查看详情）")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.secondary)

                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 8)], spacing: 8) {
                                    ForEach(wordTokens) { tok in
                                        let isPicked = selectedToken?.id == tok.id
                                        Button {
                                            withAnimation(.snappy) { selectedToken = tok }
                                            _ = speech.speakRussian(tok.annotated, lineID: tok.id, ru: ru)
                                        } label: {
                                            VStack(spacing: 2) {
                                                StressedRussianText(tok.annotated)
                                                    .font(.subheadline.weight(.bold))
                                                    .lineLimit(1)
                                                Text(tok.matchedLexeme?.gloss ?? (ru ? "—" : "未收录"))
                                                    .font(.caption2)
                                                    .foregroundStyle(.secondary)
                                                    .lineLimit(1)
                                            }
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 7)
                                            .frame(maxWidth: .infinity)
                                            .background(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .fill(isPicked ? Color("PangyiAccent").opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground))
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(isPicked ? Color("PangyiAccent") : Color.primary.opacity(0.06), lineWidth: 1)
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if let picked = selectedToken, let lex = picked.matchedLexeme {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    StressedRussianText(lex.stress ?? lex.lemma)
                                        .font(.headline.weight(.bold))
                                    Spacer()
                                    Text(ru ? "Лемма: \(lex.lemma)" : "原形：\(lex.lemma)")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }
                                Text(lex.gloss)
                                    .font(.subheadline)
                            }
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color("PangyiAccent").opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                .padding(16)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(ru ? "Ударения и морфология" : "俄语全文注音与词形分析")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(ru ? "Готово" : "完成") {
                        speech.stop()
                        dismiss()
                    }
                }
            }
            .onAppear {
                if offlineIndex == nil {
                    offlineIndex = OfflineLexiconIndex.loadFromMainBundle()
                }
                runAnnotation()
            }
            .onDisappear { speech.stop() }
        }
    }

    private func runAnnotation() {
        let idx = offlineIndex ?? OfflineLexiconIndex.loadFromMainBundle()
        offlineIndex = idx
        result = RussianStressAnnotator.annotate(inputText, using: idx)
        selectedToken = nil
    }
}
