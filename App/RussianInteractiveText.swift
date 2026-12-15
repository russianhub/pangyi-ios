import SwiftUI
import PangyiCore

/// 句内俄语可点词流式文本视图：
/// - 基于 PangyiCore.RussianTextProcessor 无损切分中俄混合文本
/// - 自动将末尾标点吸附在词尾，避免标点单独折行
/// - 适配俄语重音符号（U+0301）行距、Dynamic Type 大字体、自定义字号与 VoiceOver
public struct RussianInteractiveText: View {
    public let text: String
    public let selectedToken: RussianTextToken?
    public let font: Font
    public let onSelectWord: (RussianTextToken) -> Void

    private let items: [DisplayItem]

    public init(
        text: String,
        selectedToken: RussianTextToken? = nil,
        font: Font = .body,
        onSelectWord: @escaping (RussianTextToken) -> Void
    ) {
        self.text = text
        self.selectedToken = selectedToken
        self.font = font
        self.onSelectWord = onSelectWord
        self.items = Self.buildDisplayItems(from: RussianTextProcessor.tokenize(text))
    }

    public var body: some View {
        FlowWordLayout(lineSpacing: 6) {
            ForEach(items) { item in
                itemView(for: item)
                    .layoutValue(key: IsWhitespaceLayoutKey.self, value: item.isLeadingCollapsibleSpace)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func itemView(for item: DisplayItem) -> some View {
        switch item.content {
        case .russianWord(let token, let trailingPunctuation):
            let isSelected = (selectedToken == token)
            HStack(spacing: 0) {
                Button {
                    onSelectWord(token)
                } label: {
                    Text(token.surface)
                        .font(font)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(isSelected ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(token.surface)
                .accessibilityAddTraits(isSelected ? .isSelected : [])

                if !trailingPunctuation.isEmpty {
                    Text(trailingPunctuation)
                        .font(font)
                        .foregroundStyle(.primary)
                }
            }

        case .plain(let value):
            Text(value)
                .font(font)
                .foregroundStyle(.primary)
        }
    }

    // MARK: - Token Grouping

    private struct DisplayItem: Identifiable {
        enum Content {
            case russianWord(token: RussianTextToken, trailingPunctuation: String)
            case plain(String)
        }

        let id: Int
        let content: Content
        let isLeadingCollapsibleSpace: Bool
    }

    private static func buildDisplayItems(from tokens: [RussianTextToken]) -> [DisplayItem] {
        var result: [DisplayItem] = []
        var index = 0
        var nextID = 0

        while index < tokens.count {
            let current = tokens[index]
            if current.kind == .russianWord {
                var trailingPunct = ""
                if index + 1 < tokens.count, tokens[index + 1].kind == .separator {
                    let sep = tokens[index + 1].surface
                    let leadingPunct = String(sep.prefix { !$0.isWhitespace })
                    let remainingSpace = String(sep.dropFirst(leadingPunct.count))
                    trailingPunct = leadingPunct
                    result.append(
                        DisplayItem(
                            id: nextID,
                            content: .russianWord(token: current, trailingPunctuation: trailingPunct),
                            isLeadingCollapsibleSpace: false
                        )
                    )
                    nextID += 1
                    if !remainingSpace.isEmpty {
                        result.append(
                            DisplayItem(
                                id: nextID,
                                content: .plain(remainingSpace),
                                isLeadingCollapsibleSpace: remainingSpace.allSatisfy(\.isWhitespace)
                            )
                        )
                        nextID += 1
                    }
                    index += 2
                    continue
                }

                result.append(
                    DisplayItem(
                        id: nextID,
                        content: .russianWord(token: current, trailingPunctuation: ""),
                        isLeadingCollapsibleSpace: false
                    )
                )
                nextID += 1
                index += 1
            } else {
                let isSpace = current.kind == .separator && current.surface.allSatisfy(\.isWhitespace)
                result.append(
                    DisplayItem(
                        id: nextID,
                        content: .plain(current.surface),
                        isLeadingCollapsibleSpace: isSpace
                    )
                )
                nextID += 1
                index += 1
            }
        }

        return result
    }
}

private struct IsWhitespaceLayoutKey: LayoutValueKey {
    static let defaultValue: Bool = false
}

private struct FlowWordLayout: Layout {
    var lineSpacing: CGFloat = 6

    struct CacheData {
        var isWhitespace: [Bool] = []
    }

    func makeCache(subviews: Subviews) -> CacheData {
        CacheData(isWhitespace: subviews.map { $0[IsWhitespaceLayoutKey.self] })
    }

    func updateCache(_ cache: inout CacheData, subviews: Subviews) {
        cache.isWhitespace = subviews.map { $0[IsWhitespaceLayoutKey.self] }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout CacheData) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        let itemProposal = maxWidth.isFinite ? ProposedViewSize(width: maxWidth, height: nil) : .unspecified
        var currentX: CGFloat = 0
        var totalHeight: CGFloat = 0
        var rowHeight: CGFloat = 0

        for index in subviews.indices {
            let isSpace = cache.isWhitespace[index]
            if currentX == 0 && isSpace { continue }

            let size = subviews[index].sizeThatFits(itemProposal)
            if currentX > 0 && currentX + size.width > maxWidth {
                totalHeight += rowHeight + lineSpacing
                currentX = 0
                rowHeight = 0
                if isSpace { continue }
            }

            currentX += size.width
            rowHeight = max(rowHeight, size.height)
        }

        totalHeight += rowHeight
        return CGSize(width: maxWidth.isFinite ? maxWidth : currentX, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout CacheData) {
        let maxWidth = bounds.width
        let itemProposal = maxWidth > 0 ? ProposedViewSize(width: maxWidth, height: nil) : .unspecified
        var currentX = bounds.minX
        var currentY = bounds.minY
        var rowHeight: CGFloat = 0

        for index in subviews.indices {
            let isSpace = cache.isWhitespace[index]
            if currentX == bounds.minX && isSpace {
                subviews[index].place(at: CGPoint(x: currentX, y: currentY), anchor: .topLeading, proposal: .zero)
                continue
            }

            let size = subviews[index].sizeThatFits(itemProposal)
            if currentX > bounds.minX && (currentX - bounds.minX) + size.width > maxWidth {
                currentY += rowHeight + lineSpacing
                currentX = bounds.minX
                rowHeight = 0
                if isSpace {
                    subviews[index].place(at: CGPoint(x: currentX, y: currentY), anchor: .topLeading, proposal: .zero)
                    continue
                }
            }

            subviews[index].place(
                at: CGPoint(x: currentX, y: currentY),
                anchor: .topLeading,
                proposal: ProposedViewSize(width: size.width, height: size.height)
            )
            currentX += size.width
            rowHeight = max(rowHeight, size.height)
        }
    }
}

#Preview("Russian Sentence Tap") {
    RussianInteractiveText(
        text: "Мне нужно записаться к врачу.",
        selectedToken: RussianTextProcessor.extractRussianWords(from: "Мне нужно записаться к врачу.").last
    ) { _ in }
    .padding()
}
