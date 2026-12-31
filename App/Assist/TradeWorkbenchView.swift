import AVFoundation
import PangyiCore
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Stage 45 Offline Models

struct TradeWorkbenchDataset: Codable {
    struct Category: Codable, Identifiable {
        let id: String
        let titleZh: String
    }

    struct Term: Codable, Identifiable {
        let id: String
        let category: String
        let ru: String
        let zh: String
        let exampleRu: String
        let tipZh: String
    }

    struct Template: Codable, Identifiable {
        let id: String
        let category: String
        let titleZh: String
        let placeholders: [String]
        let ru: String
        let zh: String
    }

    struct RiskRule: Codable, Identifiable {
        let id: String
        let severity: String
        let labelZh: String
        let pattern: String
        let sampleRu: String
        let tipZh: String
    }

    let version: Int
    let module: String
    let sourceLabel: String
    let privacyNotice: String
    let legalNotice: String
    let categories: [Category]
    let templateCategories: [Category]
    let terms: [Term]
    let templates: [Template]
    let riskRules: [RiskRule]

    static func loadBundled(bundle: Bundle = .main) -> TradeWorkbenchDataset? {
        let candidates: [URL?] = [
            bundle.url(forResource: "trade-workbench", withExtension: "json", subdirectory: "OfflineData"),
            bundle.url(forResource: "trade-workbench", withExtension: "json")
        ]
        for case let url? in candidates {
            if let data = try? Data(contentsOf: url),
               let decoded = try? JSONDecoder().decode(TradeWorkbenchDataset.self, from: data) {
                return decoded
            }
        }
        return nil
    }
}

// MARK: - Offline Helper Engine

private enum TradeWorkbenchEngine {
    static func render(_ text: String, values: [String: String]) -> String {
        var out = text
        for (key, value) in values {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                out = out.replacingOccurrences(of: "{{\(key)}}", with: trimmed)
            }
        }
        return out
    }

    static func detectRisks(in text: String, rules: [TradeWorkbenchDataset.RiskRule]) -> [TradeWorkbenchDataset.RiskRule] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let fullRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        return rules.filter { rule in
            guard let regex = try? NSRegularExpression(pattern: rule.pattern, options: [.caseInsensitive]) else {
                return false
            }
            return regex.firstMatch(in: trimmed, options: [], range: fullRange) != nil
        }
    }

    static func stripStressMarks(_ text: String) -> String {
        text.replacingOccurrences(of: "\u{0301}", with: "")
    }
}

@MainActor
private final class TradeSpeechHelper: ObservableObject {
    private let synthesizer = AVSpeechSynthesizer()

    func speakRussian(_ text: String, slow: Bool = false) {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let clean = TradeWorkbenchEngine.stripStressMarks(text)
        let utterance = AVSpeechUtterance(string: clean)
        utterance.voice = AVSpeechSynthesisVoice(language: "ru-RU")
        utterance.rate = slow ? 0.36 : 0.48
        synthesizer.speak(utterance)
    }
}

// MARK: - Stage 45 Main View

struct TradeWorkbenchView: View {
    let ru: Bool
    var onLookupWord: ((String) -> Void)? = nil
    var onSendToPrivateTranslate: ((String) -> Void)? = nil

    private enum Tab: String, CaseIterable, Identifiable {
        case terms
        case templates
        case riskCheck
        var id: String { rawValue }
    }

    @State private var dataset: TradeWorkbenchDataset? = {
        if ProcessInfo.processInfo.environment["PANGYI_UI_TEST_TRADE_FAIL_ONCE"] == "1" {
            return nil
        }
        return TradeWorkbenchDataset.loadBundled()
    }()
    @State private var selectedTab: Tab = .terms
    @State private var searchQuery = ""
    @State private var selectedTermCategory = "all"
    @State private var selectedTemplateCategory = "all"
    @State private var selectedTemplateID: String?
    @State private var placeholderValues: [String: String] = [:]
    @State private var clauseInput = ""
    @State private var copiedHint: String?
    @State private var pendingPrivateTranslateText: String?
    @StateObject private var speech = TradeSpeechHelper()

    var body: some View {
        Group {
            if let data = dataset {
                VStack(spacing: 0) {
                    privacyBanner(text: data.privacyNotice)
                    tabPicker
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    Divider()
                    content(for: data)
                }
            } else {
                ContentUnavailableView {
                    Label(ru ? "Офлайн-пакет не найден" : "未找到离线外贸数据包", systemImage: "briefcase")
                } description: {
                    Text(ru ? "Добавьте OfflineData/trade-workbench.json в сборку." : "请确认 App/OfflineData/trade-workbench.json 已加入构建资源。")
                } actions: {
                    Button(ru ? "Повторить загрузку" : "重试加载") {
                        dataset = TradeWorkbenchDataset.loadBundled()
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("trade.retryButton")
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("screen.tradeWorkbench")
        .navigationTitle(ru ? "Бизнес-помощник" : "外贸商务助手")
        .alert(
            ru ? "Отправить на приватный перевод?" : "发送至加密翻译（不落缓存）？",
            isPresented: Binding(
                get: { pendingPrivateTranslateText != nil },
                set: { if !$0 { pendingPrivateTranslateText = nil } }
            )
        ) {
            Button(ru ? "Отмена" : "取消", role: .cancel) {
                pendingPrivateTranslateText = nil
            }
            Button(ru ? "Подтвердить" : "确认发送") {
                if let text = pendingPrivateTranslateText {
                    pendingPrivateTranslateText = nil
                    onSendToPrivateTranslate?(text)
                }
            }
        } message: {
            Text(ru ? "Текст будет передан без серверного кэширования (BYPASS-PRIVATE)." : "文本将以隐私模式发送至翻译页，服务端默认关闭缓存（BYPASS-PRIVATE）。")
        }
        .overlay(alignment: .bottom) {
            if let hint = copiedHint {
                Text(hint)
                    .font(.caption.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.thinMaterial, in: Capsule())
                    .padding(.bottom, 16)
                    .transition(.opacity)
                    .accessibilityIdentifier("trade.copiedHint")
            }
        }
    }

    private func privacyBanner(text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "lock.shield")
                .foregroundStyle(.green)
            Text(text)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.quaternary.opacity(0.45), in: RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("trade.privacyBanner")
    }

    private var tabPicker: some View {
        Picker("", selection: $selectedTab) {
            Text(ru ? "Термины" : "术语速查").tag(Tab.terms)
            Text(ru ? "Шаблоны" : "模板填空").tag(Tab.templates)
            Text(ru ? "Риски" : "风险核对").tag(Tab.riskCheck)
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("trade.tabPicker")
    }

    @ViewBuilder
    private func content(for data: TradeWorkbenchDataset) -> some View {
        switch selectedTab {
        case .terms:
            termsSection(data)
        case .templates:
            templatesSection(data)
        case .riskCheck:
            riskCheckSection(data)
        }
    }

    // MARK: Tab 1 — Terms

    private func termsSection(_ data: TradeWorkbenchDataset) -> some View {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered = data.terms.filter { term in
            let catOk = selectedTermCategory == "all" || term.category == selectedTermCategory
            guard catOk else { return false }
            if query.isEmpty { return true }
            return term.ru.lowercased().contains(query)
                || TradeWorkbenchEngine.stripStressMarks(term.ru).lowercased().contains(query)
                || term.zh.lowercased().contains(query)
                || term.tipZh.lowercased().contains(query)
        }

        return List {
            Section {
                TextField(ru ? "Поиск термина (RU/ZH)" : "搜索俄语/中文术语或缩略语", text: $searchQuery)
                    .textInputAutocapitalization(.never)
                    .accessibilityIdentifier("trade.searchField")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(id: "all", title: ru ? "Все" : "全部", selection: $selectedTermCategory, idPrefix: "trade.termCategory")
                        ForEach(data.categories) { cat in
                            categoryChip(id: cat.id, title: cat.titleZh, selection: $selectedTermCategory, idPrefix: "trade.termCategory")
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            Section(header: Text(ru ? "Найдено: \(filtered.count)" : "共 \(filtered.count) 条").accessibilityIdentifier("trade.termCount")) {
                ForEach(filtered) { term in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(term.ru)
                                .font(.headline)
                            Spacer()
                            Button {
                                speech.speakRussian(term.ru, slow: false)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(ru ? "Озвучить" : "朗读")
                            .accessibilityIdentifier("trade.term.speak.\(term.id)")
                        }
                        Text(term.zh)
                            .font(.subheadline.weight(.medium))
                        Text(term.exampleRu)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(term.tipZh)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                        HStack(spacing: 12) {
                            Button {
                                copyText("\(term.ru)\n\(term.zh)\n\(term.exampleRu)")
                            } label: {
                                Label(ru ? "Копировать" : "复制", systemImage: "doc.on.doc")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("trade.term.copy.\(term.id)")

                            if let onLookupWord {
                                Button {
                                    onLookupWord(TradeWorkbenchEngine.stripStressMarks(term.ru))
                                } label: {
                                    Label(ru ? "В словарь" : "查词库", systemImage: "book")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityIdentifier("trade.term.lookup.\(term.id)")
                            }
                        }
                        .padding(.top, 2)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("trade.term.\(term.id)")
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    // MARK: Tab 2 — Parameterized Templates

    private func templatesSection(_ data: TradeWorkbenchDataset) -> some View {
        let filtered = data.templates.filter {
            selectedTemplateCategory == "all" || $0.category == selectedTemplateCategory
        }
        let activeTemplate = filtered.first(where: { $0.id == selectedTemplateID }) ?? filtered.first

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        categoryChip(id: "all", title: ru ? "Все" : "全部", selection: $selectedTemplateCategory, idPrefix: "trade.templateCategory")
                        ForEach(data.templateCategories) { cat in
                            categoryChip(id: cat.id, title: cat.titleZh, selection: $selectedTemplateCategory, idPrefix: "trade.templateCategory")
                        }
                    }
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(filtered) { tpl in
                            Button {
                                selectedTemplateID = tpl.id
                            } label: {
                                Text(tpl.titleZh)
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(activeTemplate?.id == tpl.id ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                                    .foregroundStyle(activeTemplate?.id == tpl.id ? Color.white : Color.primary)
                            }
                            .accessibilityIdentifier("trade.template.\(tpl.id)")
                        }
                    }
                }

                if let tpl = activeTemplate {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(tpl.titleZh)
                            .font(.headline)

                        ForEach(tpl.placeholders, id: \.self) { key in
                            HStack {
                                Text(key)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 96, alignment: .leading)
                                TextField(ru ? "Введите значение" : "填写 \(key)", text: Binding(
                                    get: { placeholderValues[key] ?? "" },
                                    set: { placeholderValues[key] = $0 }
                                ))
                                .textFieldStyle(.roundedBorder)
                                .accessibilityIdentifier("trade.placeholder.\(key)")
                            }
                        }

                        let renderedRu = TradeWorkbenchEngine.render(tpl.ru, values: placeholderValues)
                        let renderedZh = TradeWorkbenchEngine.render(tpl.zh, values: placeholderValues)

                        GroupBox(ru ? "Предпросмотр (офлайн)" : "本地预览（零网络上传）") {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(renderedRu)
                                    .font(.body)
                                    .textSelection(.enabled)
                                    .accessibilityIdentifier("trade.preview.ru")
                                Divider()
                                Text(renderedZh)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                                    .accessibilityIdentifier("trade.preview.zh")
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        HStack(spacing: 10) {
                            Button {
                                speech.speakRussian(renderedRu, slow: false)
                            } label: {
                                Label(ru ? "Озвучить" : "朗读", systemImage: "speaker.wave.2")
                            }
                            .buttonStyle(.bordered)
                            .accessibilityIdentifier("trade.template.speak")

                            Button {
                                copyText("\(renderedRu)\n\n\(renderedZh)")
                            } label: {
                                Label(ru ? "Копировать" : "复制双语", systemImage: "doc.on.doc")
                            }
                            .buttonStyle(.borderedProminent)
                            .accessibilityIdentifier("trade.template.copy")

                            if onSendToPrivateTranslate != nil {
                                Button {
                                    pendingPrivateTranslateText = TradeWorkbenchEngine.stripStressMarks(renderedRu)
                                } label: {
                                    Image(systemName: "arrow.left.arrow.right")
                                }
                                .buttonStyle(.bordered)
                                .accessibilityLabel(ru ? "Перевести" : "隐私翻译")
                                .accessibilityIdentifier("trade.template.privateTranslate")
                            }
                        }
                    }
                    .padding()
                    .background(.quaternary.opacity(0.25), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding()
        }
    }

    // MARK: Tab 3 — Offline Risk Clause Check

    private func riskCheckSection(_ data: TradeWorkbenchDataset) -> some View {
        let hits = TradeWorkbenchEngine.detectRisks(in: clauseInput, rules: data.riskRules)

        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text(data.legalNotice)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))

                TextEditor(text: $clauseInput)
                    .frame(minHeight: 130)
                    .padding(6)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.secondary.opacity(0.3)))
                    .accessibilityIdentifier("trade.risk.input")

                HStack {
                    Text(ru ? "Локальных совпадений: \(hits.count)" : "本地命中风险提示：\(hits.count) 项")
                        .font(.subheadline.weight(.medium))
                        .accessibilityIdentifier("trade.risk.count")
                    Spacer()
                    if onSendToPrivateTranslate != nil, !clauseInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button {
                            pendingPrivateTranslateText = clauseInput
                        } label: {
                            Label(ru ? "Перевод (без кэша)" : "加密翻译（不落缓存）", systemImage: "lock")
                                .font(.caption)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("trade.risk.privateTranslate")
                    }
                }

                if hits.isEmpty && !clauseInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(ru ? "Ключевые риск-слова из базового списка не найдены." : "未命中基础高风险关键词，仍建议人工核对完整条款。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ForEach(hits) { rule in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(rule.severity.uppercased())
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(severityColor(rule.severity).opacity(0.18), in: Capsule())
                                .foregroundStyle(severityColor(rule.severity))
                            Text(rule.labelZh)
                                .font(.subheadline.weight(.semibold))
                        }
                        Text(rule.tipZh)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.3), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("trade.risk.hit.\(rule.id)")
                }
            }
            .padding()
        }
    }

    private func categoryChip(id: String, title: String, selection: Binding<String>, idPrefix: String) -> some View {
        let active = selection.wrappedValue == id
        return Button {
            selection.wrappedValue = id
        } label: {
            Text(title)
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? Color.accentColor : Color.secondary.opacity(0.15), in: Capsule())
                .foregroundStyle(active ? Color.white : Color.primary)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("\(idPrefix).\(id)")
    }

    private func severityColor(_ severity: String) -> Color {
        switch severity {
        case "high": return .red
        case "medium": return .orange
        default: return .blue
        }
    }

    private func copyText(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #endif
        withAnimation {
            copiedHint = ru ? "Скопировано" : "已复制"
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            withAnimation { copiedHint = nil }
        }
    }
}
