import Foundation

public struct AnnotatedRussianToken: Identifiable, Equatable, Sendable {
    public let id: String
    public let original: String
    public let annotated: String
    public let isRussianWord: Bool
    public let stressAdded: Bool
    public let matchedLexeme: Lexeme?

    public init(
        id: String,
        original: String,
        annotated: String,
        isRussianWord: Bool,
        stressAdded: Bool,
        matchedLexeme: Lexeme?
    ) {
        self.id = id
        self.original = original
        self.annotated = annotated
        self.isRussianWord = isRussianWord
        self.stressAdded = stressAdded
        self.matchedLexeme = matchedLexeme
    }
}

public struct RussianStressAnnotationResult: Equatable, Sendable {
    public let originalText: String
    public let annotatedText: String
    public let tokens: [AnnotatedRussianToken]
    public let totalRussianWords: Int
    public let annotatedWordCount: Int
    public let matchedWordCount: Int

    public var coveragePercent: Int {
        guard totalRussianWords > 0 else { return 0 }
        return Int((Double(matchedWordCount) / Double(totalRussianWords)) * 100.0)
    }
}

/// 离线俄语全文重音标注与词形分析引擎（直接复用本地 21 万级离线 SQLite + 核心词库，毫秒级响应）
public enum RussianStressAnnotator {
    public static func annotate(
        _ text: String,
        using index: OfflineLexiconIndex
    ) -> RussianStressAnnotationResult {
        let rawTokens = RussianTextProcessor.tokenize(text)
        var outTokens: [AnnotatedRussianToken] = []
        outTokens.reserveCapacity(rawTokens.count)

        var rebuilt = ""
        var totalRu = 0
        var annotatedRu = 0
        var matchedRu = 0

        for (i, tok) in rawTokens.enumerated() {
            guard tok.kind == .russianWord else {
                rebuilt += tok.surface
                outTokens.append(
                    AnnotatedRussianToken(
                        id: "t-\(i)",
                        original: tok.surface,
                        annotated: tok.surface,
                        isRussianWord: false,
                        stressAdded: false,
                        matchedLexeme: nil
                    )
                )
                continue
            }

            totalRu += 1
            let hits = index.search(tok.normalized, limit: 6)
            let bestLexeme = pickBestMatch(for: tok, from: hits)

            var display = tok.surface
            var stressAdded = tok.hasAcuteAccent

            if let lex = bestLexeme {
                matchedRu += 1
                if !tok.hasAcuteAccent, let stressedCandidate = stressedForm(for: tok, in: lex) {
                    display = applyCapitalization(from: tok.surface, to: stressedCandidate)
                    stressAdded = display.unicodeScalars.contains(RussianTextProcessor.combiningAcuteAccent) || display.lowercased().contains("ё")
                }
            }

            if stressAdded {
                annotatedRu += 1
            }

            rebuilt += display
            outTokens.append(
                AnnotatedRussianToken(
                    id: "t-\(i)",
                    original: tok.surface,
                    annotated: display,
                    isRussianWord: true,
                    stressAdded: stressAdded,
                    matchedLexeme: bestLexeme
                )
            )
        }

        return RussianStressAnnotationResult(
            originalText: text,
            annotatedText: rebuilt,
            tokens: outTokens,
            totalRussianWords: totalRu,
            annotatedWordCount: annotatedRu,
            matchedWordCount: matchedRu
        )
    }

    private static func pickBestMatch(for token: RussianTextToken, from hits: [Lexeme]) -> Lexeme? {
        // 1. Exact lemma match (ignoring acute accent, preserving ё first)
        if let exact = hits.first(where: { RussianTextProcessor.normalizeRussianWord($0.lemma) == token.normalized }) {
            return exact
        }
        // 2. Folded ё match on lemma
        if let yoExact = hits.first(where: {
            RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord($0.lemma)) == token.foldYoKey
        }) {
            return yoExact
        }
        // 3. Exact match inside forms dictionary
        if let formHit = hits.first(where: { lex in
            guard let forms = lex.forms else { return false }
            return forms.contains { form in
                RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(form.surface)) == token.foldYoKey
            }
        }) {
            return formHit
        }
        return nil
    }

    private static func stressedForm(for token: RussianTextToken, in lexeme: Lexeme) -> String? {
        let acute = RussianTextProcessor.combiningAcuteAccent
        if RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(lexeme.lemma)) == token.foldYoKey {
            if let s = lexeme.stress,
               !s.isEmpty,
               RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(s)) == token.foldYoKey,
               (s.unicodeScalars.contains(acute) || s.lowercased().contains("ё")) {
                return s
            }
        }
        if let forms = lexeme.forms {
            for form in forms {
                let val = form.surface
                if RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord(val)) == token.foldYoKey,
                   (val.unicodeScalars.contains(acute) || val.lowercased().contains("ё")) {
                    return val
                }
            }
        }
        return nil
    }

    private static func applyCapitalization(from original: String, to stressed: String) -> String {
        guard let firstOrig = original.first else { return stressed }
        let letters = original.filter(\.isLetter)
        if letters.count > 1, letters.allSatisfy(\.isUppercase) {
            return stressed.uppercased()
        }
        if firstOrig.isUppercase {
            guard let firstStressed = stressed.first else { return stressed }
            return String(firstStressed).uppercased() + stressed.dropFirst()
        }
        return stressed
    }
}
