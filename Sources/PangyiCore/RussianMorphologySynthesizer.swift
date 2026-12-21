import Foundation

/// Synthesized grammar table, usage tips, and optional base-lemma pointer for any Russian `Lexeme`,
/// ensuring every word in the 210K+ offline dictionary displays declensions/conjugations and usage notes.
public struct SynthesizedLexemeGuide: Equatable, Sendable {
    public let grammar: LexemeGrammar?
    public let usagePoints: [String]
    public let suggestedBaseLemma: String?

    public init(grammar: LexemeGrammar?, usagePoints: [String], suggestedBaseLemma: String? = nil) {
        self.grammar = grammar
        self.usagePoints = usagePoints
        self.suggestedBaseLemma = suggestedBaseLemma
    }
}

/// Offline Russian morphological analyzer & synthesizer combining:
/// 1. Real UniMorph / Wiktionary forms loaded from SQLite `forms` table (when present),
/// 2. Accurate rule-based Russian declension/conjugation generation (nouns, adjectives, verbs),
/// 3. Human-readable Chinese grammar/usage tips and inflected-form-to-lemma suggestions.
public enum RussianMorphologySynthesizer {

    private static let sevenLetterChars: Set<Character> = ["г", "к", "х", "ж", "ш", "ч", "щ"]
    private static let fiveLetterChars: Set<Character> = ["ж", "ш", "ч", "щ", "ц"]
    private static let sibilants: Set<Character> = ["ж", "ш", "ч", "щ"]
    private static let russianVowels: Set<Character> = ["а", "е", "ё", "и", "о", "у", "ы", "э", "ю", "я"]

    public enum InferredPOS: String, Equatable, Sendable {
        case noun
        case adjective
        case verb
        case adverb
        case preposition
        case other
    }

    // MARK: - Public Entry Point

    public static func synthesize(for entry: Lexeme) -> SynthesizedLexemeGuide? {
        let cleanLemma = RussianTextProcessor.stripAcuteAccents(from: entry.lemma)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        guard !cleanLemma.isEmpty,
              cleanLemma.unicodeScalars.contains(where: { (0x0400...0x04FF).contains($0.value) }),
              !cleanLemma.contains(" ") else {
            return nil
        }

        let pos = inferPOS(lemma: cleanLemma, gloss: entry.gloss, forms: entry.forms)
        let suggestedBase = detectSuggestedBaseLemma(lemma: cleanLemma, gloss: entry.gloss, pos: pos)

        // 1. Prefer real UniMorph / Wiktionary SQLite forms organized into structured tables
        if let rawForms = entry.forms, !rawForms.isEmpty,
           let fromRealForms = buildGrammarFromUniMorph(lemma: cleanLemma, pos: pos, forms: rawForms) {
            let tips = buildUsagePoints(lemma: cleanLemma, stress: entry.stress, gloss: entry.gloss, pos: pos, grammar: fromRealForms, isRuleSynthesized: false)
            return SynthesizedLexemeGuide(grammar: fromRealForms, usagePoints: tips, suggestedBaseLemma: suggestedBase)
        }

        // 2. Fallback to rule-based Russian morphology synthesizer
        let synthesized: LexemeGrammar?
        switch pos {
        case .adjective:
            synthesized = synthesizeAdjective(lemma: cleanLemma)
        case .verb:
            synthesized = synthesizeVerb(lemma: cleanLemma)
        case .noun:
            // If lemma looks like a substantivized feminine/neuter/plural adjective (e.g. политическая),
            // synthesize its full adjective declension if it ends in -ская/-цкая/-ая/-ое
            if let adjBase = suggestedBase, cleanLemma.hasSuffix("ская") || cleanLemma.hasSuffix("цкая") {
                synthesized = synthesizeAdjective(lemma: adjBase)
            } else {
                synthesized = synthesizeNoun(lemma: cleanLemma)
            }
        case .adverb:
            synthesized = LexemeGrammar(
                summaryTag: "副词 · 无词形变化",
                usageRule: "俄语副词没有性、数、格和人称变化，通常修饰动词、形容词或整个句子；由性质形容词派生的 -о/-е 副词常可构成比较级。"
            )
        case .preposition:
            synthesized = LexemeGrammar(
                summaryTag: "前置词 · 支配名词格",
                usageRule: "俄语前置词本身不变化，需根据语义支配后续名词/代词的特定格（如二格、三格、四格、五格或六格）。"
            )
        case .other:
            synthesized = nil
        }

        let tips = buildUsagePoints(
            lemma: cleanLemma,
            stress: entry.stress,
            gloss: entry.gloss,
            pos: pos,
            grammar: synthesized,
            isRuleSynthesized: true
        )
        if synthesized == nil && tips.isEmpty && suggestedBase == nil {
            return nil
        }
        return SynthesizedLexemeGuide(grammar: synthesized, usagePoints: tips, suggestedBaseLemma: suggestedBase)
    }

    // MARK: - Human-Readable UniMorph Label Formatter

    public static func localizeFormLabel(_ raw: String) -> String {
        let upper = raw.uppercased()
        if !upper.contains(";") { return raw }
        let tags = Set(upper.split(separator: ";").map(String.init))

        var parts: [String] = []
        if tags.contains("MASC") { parts.append("阳性") }
        else if tags.contains("FEM") { parts.append("阴性") }
        else if tags.contains("NEUT") { parts.append("中性") }

        if tags.contains("SG") { parts.append("单数") }
        else if tags.contains("PL") { parts.append("复数") }

        if tags.contains("PRS") { parts.append("现在时") }
        else if tags.contains("FUT") { parts.append("将来时") }
        else if tags.contains("PST") { parts.append("过去时") }
        else if tags.contains("IMP") { parts.append("命令式") }

        if tags.contains("1") { parts.append("第一人称") }
        else if tags.contains("2") { parts.append("第二人称") }
        else if tags.contains("3") { parts.append("第三人称") }

        if tags.contains("NOM") { parts.append("一格（主格）") }
        else if tags.contains("GEN") { parts.append("二格（属格）") }
        else if tags.contains("DAT") { parts.append("三格（与格）") }
        else if tags.contains("ACC") { parts.append("四格（宾格）") }
        else if tags.contains("INS") { parts.append("五格（工具格）") }
        else if tags.contains("ESS") || tags.contains("LOC") || tags.contains("PRP") { parts.append("六格（前置格）") }

        return parts.isEmpty ? raw : parts.joined(separator: " · ")
    }

    // MARK: - POS & Base Lemma Inference

    public static func inferPOS(lemma: String, gloss: String, forms: [WordForm]?) -> InferredPOS {
        // 1. Check real UniMorph tags first if available
        if let forms, let firstTag = forms.first?.label.uppercased() {
            if firstTag.hasPrefix("V;") { return .verb }
            if firstTag.hasPrefix("ADJ;") { return .adjective }
            if firstTag.hasPrefix("N;") { return .noun }
        }

        // 2. Check explicit POS marker in gloss
        let headGloss = String(gloss.prefix(24)).lowercased()
        if headGloss.contains("[动]") || headGloss.contains("【动】") || headGloss.hasPrefix("动.") || headGloss.hasPrefix("v.") || headGloss.contains("动词") {
            return .verb
        }
        if headGloss.contains("[形]") || headGloss.contains("【形】") || headGloss.hasPrefix("形.") || headGloss.hasPrefix("adj.") || headGloss.contains("形容词") {
            return .adjective
        }
        if headGloss.contains("[副]") || headGloss.contains("【副】") || headGloss.hasPrefix("副.") || headGloss.hasPrefix("adv.") || headGloss.contains("副词") {
            return .adverb
        }
        if headGloss.contains("[前]") || headGloss.contains("【前】") || headGloss.contains("[介]") || headGloss.hasPrefix("前.") || headGloss.hasPrefix("prep.") || headGloss.contains("前置词") {
            return .preposition
        }
        if headGloss.contains("[名]") || headGloss.contains("【名】") || headGloss.hasPrefix("名.") || headGloss.hasPrefix("n.") || headGloss.contains("名词") {
            return .noun
        }

        // 3. Check Russian ending heuristics
        if lemma.hasSuffix("ться") || lemma.hasSuffix("тись") || lemma.hasSuffix("чься")
            || lemma.hasSuffix("ать") || lemma.hasSuffix("ять") || lemma.hasSuffix("ить")
            || lemma.hasSuffix("еть") || lemma.hasSuffix("овать") || lemma.hasSuffix("евать")
            || lemma.hasSuffix("нуть") || lemma.hasSuffix("ти") {
            return .verb
        }
        if lemma.count >= 4 && (
            lemma.hasSuffix("ский") || lemma.hasSuffix("цкий")
                || lemma.hasSuffix("ный") || lemma.hasSuffix("ной")
                || lemma.hasSuffix("ый") || lemma.hasSuffix("ий") || lemma.hasSuffix("ой")
        ) {
            return .adjective
        }
        if lemma.count >= 4 && (lemma.hasSuffix("о") || lemma.hasSuffix("е")) && gloss.contains("地") {
            return .adverb
        }
        return .noun
    }

    /// Detects when a looked-up entry is a feminine/neuter/plural adjective form (e.g. `политическая` -> `политический`)
    /// so the user can jump directly to the main dictionary headword with one tap.
    public static func detectSuggestedBaseLemma(lemma: String, gloss: String, pos: InferredPOS) -> String? {
        guard lemma.count >= 5 else { return nil }
        if lemma.hasSuffix("ская") || lemma.hasSuffix("ское") || lemma.hasSuffix("ские") {
            return String(lemma.dropLast(2)) + "ий"
        }
        if lemma.hasSuffix("цкая") || lemma.hasSuffix("цкое") || lemma.hasSuffix("цкие") {
            return String(lemma.dropLast(2)) + "ий"
        }
        if gloss.hasPrefix("俄解：") {
            if lemma.hasSuffix("ая") {
                let stem = String(lemma.dropLast(2))
                if let last = stem.last, sevenLetterChars.contains(last) {
                    return stem + "ий"
                }
                return stem + "ый"
            }
            if lemma.hasSuffix("яя") {
                return String(lemma.dropLast(2)) + "ий"
            }
        }
        return nil
    }

    // MARK: - Build Grammar from Real UniMorph Forms

    private static func buildGrammarFromUniMorph(lemma: String, pos: InferredPOS, forms: [WordForm]) -> LexemeGrammar? {
        let tagged: [(surface: String, tags: Set<String>)] = forms.map {
            ($0.surface, Set($0.label.uppercased().split(separator: ";").map(String.init)))
        }

        if pos == .verb || tagged.contains(where: { $0.tags.contains("V") }) {
            func find(_ req: [String]) -> String? {
                tagged.first { item in req.allSatisfy { item.tags.contains($0) } }?.surface
            }
            let tenseTag = tagged.contains(where: { $0.tags.contains("PRS") }) ? "PRS" : "FUT"
            let tenseTitle = tenseTag == "PRS" ? "现在时" : "将来时"
            let personSpecs: [(String, [String])] = [
                ("я（我）", [tenseTag, "1", "SG"]),
                ("ты（你）", [tenseTag, "2", "SG"]),
                ("он/она（他/她）", [tenseTag, "3", "SG"]),
                ("мы（我们）", [tenseTag, "1", "PL"]),
                ("вы（你们/您）", [tenseTag, "2", "PL"]),
                ("они（他们）", [tenseTag, "3", "PL"])
            ]
            let conj: [WordForm] = personSpecs.compactMap { label, req in
                find(req).map { WordForm(surface: $0, label: "\(tenseTitle) · \(label)") }
            }
            let pastParts = [
                find(["PST", "MASC", "SG"]).map { "阳 \($0)" },
                find(["PST", "FEM", "SG"]).map { "阴 \($0)" },
                find(["PST", "NEUT", "SG"]).map { "中 \($0)" },
                find(["PST", "PL"]).map { "复 \($0)" }
            ].compactMap { $0 }
            let impParts = [
                find(["IMP", "2", "SG"]).map { "单 \($0)" },
                find(["IMP", "2", "PL"]).map { "复 \($0)" }
            ].compactMap { $0 }

            if !conj.isEmpty || !pastParts.isEmpty {
                let isReflexive = lemma.hasSuffix("ся") || lemma.hasSuffix("сь")
                return LexemeGrammar(
                    summaryTag: isReflexive ? "反身动词 · 词库实测变位" : "动词 · 词库实测变位",
                    reflexive: isReflexive,
                    verbConjugation: conj.isEmpty ? nil : conj,
                    pastForms: pastParts.isEmpty ? nil : pastParts.joined(separator: " / "),
                    imperative: impParts.isEmpty ? nil : impParts.joined(separator: " / ")
                )
            }
        }

        if pos == .adjective || tagged.contains(where: { $0.tags.contains("ADJ") }) {
            func find(_ req: [String]) -> String? {
                tagged.first { item in req.allSatisfy { item.tags.contains($0) } }?.surface
            }
            let adjForms: [WordForm] = [
                find(["MASC", "SG", "NOM"]).map { WordForm(surface: $0, label: "阳性单数（一格）") },
                find(["FEM", "SG", "NOM"]).map { WordForm(surface: $0, label: "阴性单数（一格）") },
                find(["NEUT", "SG", "NOM"]).map { WordForm(surface: $0, label: "中性单数（一格）") },
                find(["PL", "NOM"]).map { WordForm(surface: $0, label: "复数（一格）") },
                find(["MASC", "SG", "GEN"]).map { WordForm(surface: $0, label: "阳性二格（属格）") },
                find(["FEM", "SG", "GEN"]).map { WordForm(surface: $0, label: "阴性二格（属格）") },
                find(["MASC", "SG", "DAT"]).map { WordForm(surface: $0, label: "阳性三格（与格）") },
                find(["FEM", "SG", "ACC"]).map { WordForm(surface: $0, label: "阴性四格（宾格）") },
                find(["MASC", "SG", "INS"]).map { WordForm(surface: $0, label: "阳性五格（工具格）") },
                find(["MASC", "SG", "ESS"]).map { WordForm(surface: $0, label: "阳性六格（前置格）") }
            ].compactMap { $0 }

            if adjForms.count >= 3 {
                return LexemeGrammar(
                    summaryTag: "形容词 · 词库实测变格",
                    adjectiveForms: adjForms,
                    usageRule: "形容词须与所修饰名词保持性、数、格完全一致。"
                )
            }
        }

        // Noun 6-case singular/plural table from real UniMorph forms
        func findCase(_ num: String, _ caseTags: [String]) -> String? {
            tagged.first { item in
                item.tags.contains(num) && caseTags.contains(where: { item.tags.contains($0) })
            }?.surface
        }
        let caseSpecs: [(String, [String])] = [
            ("一格（主格）", ["NOM"]),
            ("二格（属格）", ["GEN"]),
            ("三格（与格）", ["DAT"]),
            ("四格（宾格）", ["ACC"]),
            ("五格（工具格）", ["INS"]),
            ("六格（前置格）", ["ESS", "LOC", "PRP"])
        ]
        var rows: [LexemeCaseRow] = []
        for (label, cTags) in caseSpecs {
            let sg = findCase("SG", cTags)
            let pl = findCase("PL", cTags)
            if sg != nil || pl != nil {
                rows.append(LexemeCaseRow(caseName: label, singular: sg ?? "—", plural: pl ?? "—"))
            }
        }
        if rows.count >= 3 {
            let gender: String? = tagged.contains(where: { $0.tags.contains("MASC") }) ? "阳性"
                : tagged.contains(where: { $0.tags.contains("FEM") }) ? "阴性"
                : tagged.contains(where: { $0.tags.contains("NEUT") }) ? "中性" : nil
            let animacy: String? = tagged.contains(where: { $0.tags.contains("ANIM") }) ? "动物"
                : tagged.contains(where: { $0.tags.contains("INAN") }) ? "非动物" : nil
            let tag = [gender, animacy, "词库实测六格"].compactMap { $0 }.joined(separator: " · ")
            return LexemeGrammar(summaryTag: tag, gender: gender, animacy: animacy, nounCases: rows)
        }
        return nil
    }

    // MARK: - Rule-Based Russian Morphology Synthesizers

    public static func synthesizeAdjective(lemma: String) -> LexemeGrammar? {
        guard lemma.count >= 4 else { return nil }
        let ending2 = String(lemma.suffix(2))
        guard ["ый", "ий", "ой"].contains(ending2) else { return nil }
        let stem = String(lemma.dropLast(2))
        guard let last = stem.last else { return nil }

        let isSoft = (ending2 == "ий") && !sevenLetterChars.contains(last)
        let isSeven = sevenLetterChars.contains(last)
        let isFive = fiveLetterChars.contains(last)

        let mascNom = lemma
        let femNom = stem + (isSoft ? "яя" : "ая")
        let neutNom = stem + ((isSoft || isFive) ? "ее" : "ое")
        let plNom = stem + ((isSoft || isSeven) ? "ие" : "ые")

        let mascGen = stem + (isSoft ? "его" : "ого")
        let mascDat = stem + (isSoft ? "ему" : "ому")
        let mascIns = stem + ((isSoft || isSeven) ? "им" : "ым")
        let mascPrep = stem + (isSoft ? "ем" : "ом")

        let femOblique = stem + ((isSoft || isFive) ? "ей" : "ой")
        let femAcc = stem + (isSoft ? "юю" : "ую")

        let plGenPrep = stem + ((isSoft || isSeven) ? "их" : "ых")
        let plDat = stem + ((isSoft || isSeven) ? "им" : "ым")
        let plIns = stem + ((isSoft || isSeven) ? "ими" : "ыми")

        let rows: [LexemeCaseRow] = [
            LexemeCaseRow(caseName: "一格（主格）", singular: "\(mascNom) / \(femNom) / \(neutNom)", plural: plNom),
            LexemeCaseRow(caseName: "二格（属格）", singular: "\(mascGen) / \(femOblique)", plural: plGenPrep),
            LexemeCaseRow(caseName: "三格（与格）", singular: "\(mascDat) / \(femOblique)", plural: plDat),
            LexemeCaseRow(caseName: "四格（宾格）", singular: "\(mascNom) / \(femAcc) / \(neutNom)", plural: plNom),
            LexemeCaseRow(caseName: "五格（工具格）", singular: "\(mascIns) / \(femOblique)", plural: plIns),
            LexemeCaseRow(caseName: "六格（前置格）", singular: "\(mascPrep) / \(femOblique)", plural: plGenPrep)
        ]

        let adjForms: [WordForm] = [
            WordForm(surface: mascNom, label: "阳性单数"),
            WordForm(surface: femNom, label: "阴性单数"),
            WordForm(surface: neutNom, label: "中性单数"),
            WordForm(surface: plNom, label: "复数形式")
        ]

        let ruleNote = isSeven
            ? "词干以「\(last)」结尾，适用俄语七字母拼写规则（г/к/х/ж/ш/ч/щ 后写 и 不写 ы）。"
            : (isSoft ? "软变化形容词，词尾以 я/е/ю/и 为主。" : "标准硬变化形容词，须与所修饰名词保持性、数、格一致。")

        return LexemeGrammar(
            summaryTag: isSoft ? "形容词 · 软变化" : (isSeven ? "形容词 · 混合变化" : "形容词 · 硬变化"),
            nounCases: rows,
            irregularNote: "单数列按「阳 / 阴（/ 中）」排列；修饰动物名词时四格同二格。",
            adjectiveForms: adjForms,
            usageRule: ruleNote
        )
    }

    public static func synthesizeNoun(lemma: String) -> LexemeGrammar? {
        guard lemma.count >= 2, let last = lemma.last else { return nil }

        // Neuter -ие
        if lemma.hasSuffix("ие") {
            let stem = String(lemma.dropLast(2))
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + "ия"),
                LexemeCaseRow(caseName: "二格（属格）", singular: stem + "ия", plural: stem + "ий"),
                LexemeCaseRow(caseName: "三格（与格）", singular: stem + "ию", plural: stem + "иям"),
                LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: stem + "ия"),
                LexemeCaseRow(caseName: "五格（工具格）", singular: stem + "ием", plural: stem + "иями"),
                LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "ии", plural: stem + "иях")
            ]
            return LexemeGrammar(summaryTag: "中性 · -ие 特殊变格", gender: "中性", nounCases: rows, usageRule: "以 -ие 结尾的中性名词单数六格以 -ии 结尾（而非 -ие）。")
        }

        // Feminine -ия
        if lemma.hasSuffix("ия") {
            let stem = String(lemma.dropLast(2))
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + "ии"),
                LexemeCaseRow(caseName: "二格（属格）", singular: stem + "ии", plural: stem + "ий"),
                LexemeCaseRow(caseName: "三格（与格）", singular: stem + "ии", plural: stem + "иям"),
                LexemeCaseRow(caseName: "四格（宾格）", singular: stem + "ию", plural: stem + "ии"),
                LexemeCaseRow(caseName: "五格（工具格）", singular: stem + "ией", plural: stem + "иями"),
                LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "ии", plural: stem + "иях")
            ]
            return LexemeGrammar(summaryTag: "阴性 · -ия 特殊变格", gender: "阴性", nounCases: rows, usageRule: "以 -ия 结尾的阴性名词，单数二、三、六格均为 -ии。")
        }

        // Feminine -а / -я
        if last == "а" || last == "я" {
            let stem = String(lemma.dropLast())
            let stemLast = stem.last
            let soft = (last == "я")
            let seven = stemLast.map { sevenLetterChars.contains($0) } ?? false
            let five = stemLast.map { fiveLetterChars.contains($0) } ?? false
            let sgGen = stem + ((soft || seven) ? "и" : "ы")
            let sgIns = stem + ((soft || five) ? "ей" : "ой")
            let plGen = soft ? (stem + "ь") : stem
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: sgGen),
                LexemeCaseRow(caseName: "二格（属格）", singular: sgGen, plural: plGen),
                LexemeCaseRow(caseName: "三格（与格）", singular: stem + "е", plural: stem + (soft ? "ям" : "ам")),
                LexemeCaseRow(caseName: "四格（宾格）", singular: stem + (soft ? "ю" : "у"), plural: sgGen),
                LexemeCaseRow(caseName: "五格（工具格）", singular: sgIns, plural: stem + (soft ? "ями" : "ами")),
                LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "е", plural: stem + (soft ? "ях" : "ах"))
            ]
            return LexemeGrammar(summaryTag: soft ? "阴性 · 软变化名词" : "阴性 · 第一变格法", gender: "阴性", nounCases: rows)
        }

        // Neuter -о / -е
        if last == "о" || last == "е" {
            let stem = String(lemma.dropLast())
            let soft = (last == "е")
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + (soft ? "я" : "а")),
                LexemeCaseRow(caseName: "二格（属格）", singular: stem + (soft ? "я" : "а"), plural: soft ? (stem + "ей") : stem),
                LexemeCaseRow(caseName: "三格（与格）", singular: stem + (soft ? "ю" : "у"), plural: stem + (soft ? "ям" : "ам")),
                LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: stem + (soft ? "я" : "а")),
                LexemeCaseRow(caseName: "五格（工具格）", singular: stem + (soft ? "ем" : "ом"), plural: stem + (soft ? "ями" : "ами")),
                LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "е", plural: stem + (soft ? "ях" : "ах"))
            ]
            return LexemeGrammar(summaryTag: soft ? "中性 · 软变化名词" : "中性 · 第二变格法", gender: "中性", nounCases: rows)
        }

        // Soft sign -ь (treat as feminine 3rd declension if ending in -ость/-есть/-жь/-шь/-чь/-щь, else masculine/soft)
        if last == "ь" {
            let stem = String(lemma.dropLast())
            let likelyFem = lemma.hasSuffix("ость") || lemma.hasSuffix("есть") || lemma.hasSuffix("знь")
                || (stem.last.map { sibilants.contains($0) } ?? false)
            if likelyFem {
                let rows = [
                    LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + "и"),
                    LexemeCaseRow(caseName: "二格（属格）", singular: stem + "и", plural: stem + "ей"),
                    LexemeCaseRow(caseName: "三格（与格）", singular: stem + "и", plural: stem + "ям"),
                    LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: stem + "и"),
                    LexemeCaseRow(caseName: "五格（工具格）", singular: stem + "ью", plural: stem + "ями"),
                    LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "и", plural: stem + "ях")
                ]
                return LexemeGrammar(summaryTag: "阴性 · 第三变格法 (-ь)", gender: "阴性", nounCases: rows)
            } else {
                let rows = [
                    LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + "и"),
                    LexemeCaseRow(caseName: "二格（属格）", singular: stem + "я", plural: stem + "ей"),
                    LexemeCaseRow(caseName: "三格（与格）", singular: stem + "ю", plural: stem + "ям"),
                    LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: stem + "и"),
                    LexemeCaseRow(caseName: "五格（工具格）", singular: stem + "ем", plural: stem + "ями"),
                    LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "е", plural: stem + "ях")
                ]
                return LexemeGrammar(summaryTag: "阳性 · 软变化名词 (-ь)", gender: "阳性", nounCases: rows)
            }
        }

        // Masculine -й
        if last == "й" {
            let stem = String(lemma.dropLast())
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: stem + "и"),
                LexemeCaseRow(caseName: "二格（属格）", singular: stem + "я", plural: stem + "ев"),
                LexemeCaseRow(caseName: "三格（与格）", singular: stem + "ю", plural: stem + "ям"),
                LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: stem + "и"),
                LexemeCaseRow(caseName: "五格（工具格）", singular: stem + "ем", plural: stem + "ями"),
                LexemeCaseRow(caseName: "六格（前置格）", singular: stem + "е", plural: stem + "ях")
            ]
            return LexemeGrammar(summaryTag: "阳性 · -й 软变化名词", gender: "阳性", nounCases: rows)
        }

        // Masculine consonant
        if !russianVowels.contains(last) {
            let seven = sevenLetterChars.contains(last)
            let sib = sibilants.contains(last)
            let rows = [
                LexemeCaseRow(caseName: "一格（主格）", singular: lemma, plural: lemma + (seven ? "и" : "ы")),
                LexemeCaseRow(caseName: "二格（属格）", singular: lemma + "а", plural: lemma + (sib ? "ей" : "ов")),
                LexemeCaseRow(caseName: "三格（与格）", singular: lemma + "у", plural: lemma + "ам"),
                LexemeCaseRow(caseName: "四格（宾格）", singular: lemma, plural: lemma + (seven ? "и" : "ы")),
                LexemeCaseRow(caseName: "五格（工具格）", singular: lemma + (sib ? "ем" : "ом"), plural: lemma + "ами"),
                LexemeCaseRow(caseName: "六格（前置格）", singular: lemma + "е", plural: lemma + "ах")
            ]
            return LexemeGrammar(summaryTag: "阳性 · 第二变格法", gender: "阳性", nounCases: rows)
        }

        return nil
    }

    public static func synthesizeVerb(lemma: String) -> LexemeGrammar? {
        let isReflexive = lemma.hasSuffix("ся") || lemma.hasSuffix("сь")
        let base = isReflexive ? String(lemma.dropLast(2)) : lemma
        guard base.count >= 3 else { return nil }

        let sufV = isReflexive ? "сь" : ""
        let sufC = isReflexive ? "ся" : ""

        let pastStem = base.hasSuffix("ть") ? String(base.dropLast(2)) : base
        let pastForms = "阳 \(pastStem)л\(sufC) / 阴 \(pastStem)ла\(sufV) / 中 \(pastStem)ло\(sufV) / 复 \(pastStem)ли\(sufV)"

        var conj: [WordForm] = []
        var imp = ""
        var summary = isReflexive ? "反身动词" : "动词"

        if base.hasSuffix("овать") {
            let stem = String(base.dropLast(5))
            conj = [
                WordForm(surface: stem + "ую" + sufV, label: "я（我）"),
                WordForm(surface: stem + "уешь" + sufC, label: "ты（你）"),
                WordForm(surface: stem + "ует" + sufC, label: "он/она（他/她）"),
                WordForm(surface: stem + "уем" + sufC, label: "мы（我们）"),
                WordForm(surface: stem + "уете" + sufV, label: "вы（你们/您）"),
                WordForm(surface: stem + "уют" + sufC, label: "они（他们）")
            ]
            imp = "单 \(stem)уй\(sufC) / 复 \(stem)уйте\(sufV)"
            summary += " · 第一变位法 (-овать)"
        } else if base.hasSuffix("евать") {
            let stem = String(base.dropLast(5))
            conj = [
                WordForm(surface: stem + "юю" + sufV, label: "я（我）"),
                WordForm(surface: stem + "юешь" + sufC, label: "ты（你）"),
                WordForm(surface: stem + "юет" + sufC, label: "он/она（他/她）"),
                WordForm(surface: stem + "юем" + sufC, label: "мы（我们）"),
                WordForm(surface: stem + "юете" + sufV, label: "вы（你们/您）"),
                WordForm(surface: stem + "юют" + sufC, label: "они（他们）")
            ]
            imp = "单 \(stem)юй\(sufC) / 复 \(stem)юйте\(sufV)"
            summary += " · 第一变位法 (-евать)"
        } else if base.hasSuffix("ить") {
            let stem = String(base.dropLast(3))
            let sib = stem.last.map { sibilants.contains($0) } ?? false
            conj = [
                WordForm(surface: stem + (sib ? "у" : "ю") + sufV, label: "я（我）"),
                WordForm(surface: stem + "ишь" + sufC, label: "ты（你）"),
                WordForm(surface: stem + "ит" + sufC, label: "он/она（他/她）"),
                WordForm(surface: stem + "им" + sufC, label: "мы（我们）"),
                WordForm(surface: stem + "ите" + sufV, label: "вы（你们/您）"),
                WordForm(surface: stem + (sib ? "ат" : "ят") + sufC, label: "они（他们）")
            ]
            imp = "单 \(stem)и\(sufV) / 复 \(stem)ите\(sufV)"
            summary += " · 第二变位法 (-ить)"
        } else if base.hasSuffix("ать") || base.hasSuffix("ять") || base.hasSuffix("еть") {
            let stem = String(base.dropLast(2))
            conj = [
                WordForm(surface: stem + "ю" + sufV, label: "я（我）"),
                WordForm(surface: stem + "ешь" + sufC, label: "ты（你）"),
                WordForm(surface: stem + "ет" + sufC, label: "он/она（他/她）"),
                WordForm(surface: stem + "ем" + sufC, label: "мы（我们）"),
                WordForm(surface: stem + "ете" + sufV, label: "вы（你们/您）"),
                WordForm(surface: stem + "ют" + sufC, label: "они（他们）")
            ]
            imp = "单 \(stem)й\(sufC) / 复 \(stem)йте\(sufV)"
            summary += " · 第一变位法"
        } else {
            return LexemeGrammar(summaryTag: summary, reflexive: isReflexive, pastForms: pastForms)
        }

        return LexemeGrammar(
            summaryTag: summary,
            reflexive: isReflexive,
            verbConjugation: conj,
            pastForms: pastForms,
            imperative: imp.isEmpty ? nil : imp,
            usageRule: isReflexive ? "带 -ся/-сь 的反身动词通常为不及物动词，元音后接 -сь、辅音后接 -ся。" : "规则变位参考：少数不规则词干或重音移动请结合例句核对。"
        )
    }

    // MARK: - Usage & Memory Points Generator

    private static func buildUsagePoints(
        lemma: String,
        stress: String?,
        gloss: String,
        pos: InferredPOS,
        grammar: LexemeGrammar?,
        isRuleSynthesized: Bool
    ) -> [String] {
        var lines: [String] = []

        if let stress, stress != lemma {
            lines.append("重音标注：\(stress)（俄语非重读元音 о 常弱化为接近 а 的音，朗读时请突出重读音节）。")
        }

        switch pos {
        case .adjective:
            lines.append("句法用法：俄语形容词通常置于名词之前作定语，必须与所修饰名词保持性、数、格完全一致。")
            if lemma.hasSuffix("ский") || lemma.hasSuffix("цкий") {
                lines.append("构词规律：-ский/-цкий 结尾多为关系形容词（如表示领域、国别或性质），通常没有短尾形式与比较级。")
            }
        case .verb:
            lines.append("句法用法：俄语动词分未完成体（强调过程/重复）与完成体（强调结果/一次性），过去时按主语的性、数变化。")
            if lemma.hasSuffix("ся") || lemma.hasSuffix("сь") {
                lines.append("反身后缀：元音字母后写作 -сь，辅音或软音符号后写作 -ся，一般不直接带第四格直接宾语。")
            }
        case .noun:
            if let g = grammar?.gender {
                lines.append("性属与搭配：该词按词尾判定为「\(g)名词」，修饰它的形容词、物主代词与动词过去时须与「\(g)」保持一致。")
            }
            lines.append("格的用法：一格作主语，二格表所属/否定，三格表对象，四格作直接宾语，五格表工具/职业，六格与 в/на/о 连用表地点或话题。")
        case .adverb:
            lines.append("句法用法：副词无词尾变化，直接修饰动词、形容词或全句。")
        case .preposition:
            lines.append("句法用法：前置词必须与特定格的名词或代词连用，建议结合固定短语整体记忆。")
        case .other:
            break
        }

        if isRuleSynthesized && grammar != nil {
            lines.append("智能变格/变位引擎：基于俄语标准构形规则即时生成；如遇不规则重音转移或特殊词干，可点击下方维基词典交叉核对。")
        }
        return lines
    }
}
