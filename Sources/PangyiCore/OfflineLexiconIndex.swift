import Foundation

/// In-memory bidirectional RU⇄ZH offline dictionary index backed by bundled Pangyi datasets
/// plus a curated A1 core vocabulary table (zero external/commercial dictionary dependencies).
/// Uses O(1) inverted hash indexes for exact lemma, inflected form, and Chinese gloss matches,
/// and restricts typo fallback to same-initial, length±1 candidate buckets when primary hits are sparse.
public struct OfflineLexiconIndex: Sendable {
    private struct Entry: Sendable {
        let lexeme: Lexeme
        let normalizedLemma: String
        let normalizedForms: [String]
        let glossParts: [String]
        let normalizedGloss: String
    }

    private struct FuzzyBucketKey: Hashable, Sendable {
        let first: Character
        let length: Int
    }

    private let entries: [Entry]
    private let lemmaExactIndex: [String: [Int]]
    private let formExactIndex: [String: [Int]]
    private let zhExactIndex: [String: [Int]]
    private let ruFuzzyBuckets: [FuzzyBucketKey: [Int]]
    private let sqliteStores: [SQLiteLexiconStore]
    private let sqliteEntryCount: Int

    /// Total indexed entries across in-memory L1 datasets and any attached L2 SQLite stores.
    public var count: Int { entries.count + sqliteEntryCount }

    public init(
        wordBooks: WordBookDataset? = nil,
        lexicon: LexiconExtensionDataset? = nil,
        extraPacks: [DownloadedLexiconPackPayload] = [],
        sqliteStore: SQLiteLexiconStore? = nil,
        sqliteStores: [SQLiteLexiconStore] = []
    ) {
        var collected: [Lexeme] = ProDictionaryCatalog.allProfiles.map { $0.toLexeme() }
        var seenIDs = Set(collected.map { Self.key(for: $0.stress ?? $0.lemma) + "|" + Self.normZh($0.gloss) })
        for core in Self.coreA1Lexemes {
            let k = Self.key(for: core.stress ?? core.lemma) + "|" + Self.normZh(core.gloss)
            if !seenIDs.contains(k),
               !collected.contains(where: { Self.key(for: $0.lemma) == Self.key(for: core.lemma) }) {
                seenIDs.insert(k)
                collected.append(core)
            }
        }

        if let wordBooks {
            for book in wordBooks.books {
                for word in book.words {
                    let dedupKey = Self.key(for: word.lemma) + "|" + Self.normZh(word.meaningZh)
                    guard seenIDs.insert(dedupKey).inserted else { continue }
                    let gloss = word.posZh.isEmpty ? word.meaningZh : "\(word.posZh) · \(word.meaningZh)"
                    let example = word.exampleRu.isEmpty ? nil : [
                        word.exampleZh.isEmpty ? word.exampleRu : "\(word.exampleRu)\n\(word.exampleZh)"
                    ]
                    collected.append(
                        Lexeme(
                            id: "wb-\(word.id)",
                            lemma: word.lemma,
                            stress: word.stressed,
                            gloss: gloss,
                            forms: Self.extraForms(for: word.lemma),
                            examples: example,
                            source: nil
                        )
                    )
                }
            }
        }

        if let lexicon {
            for item in lexicon.homographs {
                for sense in item.senses {
                    let dedupKey = sense.stressed + "|" + Self.normZh(sense.meaningZh)
                    guard seenIDs.insert(dedupKey).inserted else { continue }
                    collected.append(
                        Lexeme(
                            id: "homo-\(sense.id)",
                            lemma: item.baseWord,
                            stress: sense.stressed,
                            gloss: sense.meaningZh,
                            forms: nil,
                            examples: sense.exampleRu.isEmpty ? nil : ["\(sense.exampleRu)\n\(sense.exampleZh)"],
                            source: nil
                        )
                    )
                }
            }
            for family in lexicon.rootFamilies {
                for member in family.members {
                    let dedupKey = Self.key(for: member.word) + "|" + Self.normZh(member.zh)
                    guard seenIDs.insert(dedupKey).inserted else { continue }
                    let gloss = member.pos.isEmpty ? member.zh : "\(member.pos) · \(member.zh)"
                    collected.append(
                        Lexeme(
                            id: "root-\(member.id)",
                            lemma: member.word,
                            stress: member.stressed,
                            gloss: gloss,
                            forms: Self.extraForms(for: member.word),
                            examples: nil,
                            source: nil
                        )
                    )
                }
            }
        }

        for pack in extraPacks {
            for item in pack.entries {
                let dedupKey = (item.stress ?? Self.key(for: item.lemma)) + "|" + Self.normZh(item.gloss)
                guard seenIDs.insert(dedupKey).inserted else { continue }
                collected.append(item)
            }
        }

        var builtEntries: [Entry] = []
        builtEntries.reserveCapacity(collected.count)
        var lemmaMap: [String: [Int]] = [:]
        var formMap: [String: [Int]] = [:]
        var zhMap: [String: [Int]] = [:]
        var fuzzyMap: [FuzzyBucketKey: [Int]] = [:]

        for (idx, lexeme) in collected.enumerated() {
            let normLemma = Self.key(for: lexeme.lemma)
            let forms = (lexeme.forms ?? []).map { Self.key(for: $0.surface) }
            let parts = lexeme.gloss
                .components(separatedBy: CharacterSet(charactersIn: "·；;，,、/（）() "))
                .map { Self.normZh($0) }
                .filter { !$0.isEmpty }
            let entry = Entry(
                lexeme: lexeme,
                normalizedLemma: normLemma,
                normalizedForms: forms,
                glossParts: parts,
                normalizedGloss: Self.normZh(lexeme.gloss)
            )
            builtEntries.append(entry)

            if !normLemma.isEmpty {
                lemmaMap[normLemma, default: []].append(idx)
                if let first = normLemma.first {
                    let bucket = FuzzyBucketKey(first: first, length: normLemma.count)
                    fuzzyMap[bucket, default: []].append(idx)
                }
            }
            for form in forms where !form.isEmpty {
                formMap[form, default: []].append(idx)
            }
            for part in parts {
                zhMap[part, default: []].append(idx)
            }
        }

        self.entries = builtEntries
        self.lemmaExactIndex = lemmaMap
        self.formExactIndex = formMap
        self.zhExactIndex = zhMap
        self.ruFuzzyBuckets = fuzzyMap
        var allStores: [SQLiteLexiconStore] = []
        if let sqliteStore { allStores.append(sqliteStore) }
        allStores.append(contentsOf: sqliteStores)
        self.sqliteStores = allStores
        self.sqliteEntryCount = allStores.reduce(0) { $0 + ($1.metadata()?.entryCount ?? 0) }
    }

    /// Loads the offline index from raw JSON data (used by both the iOS app bundle and SwiftPM tests).
    public static func fromBundle(
        wordBooksData: Data?,
        lexiconData: Data?,
        coreLexiconData: Data? = nil
    ) -> OfflineLexiconIndex {
        let wb = wordBooksData.flatMap { try? WordBookDataset.decode(from: $0) }
        let lex = lexiconData.flatMap { try? LexiconExtensionDataset.decode(from: $0) }
        var packs: [DownloadedLexiconPackPayload] = []
        if let coreLexiconData,
           let decoded = try? DownloadedLexiconPackPayload.decode(from: coreLexiconData) {
            packs.append(decoded)
        }
        return OfflineLexiconIndex(wordBooks: wb, lexicon: lex, extraPacks: packs)
    }

    /// Loads directly from `Bundle.main` resources (`wordbooks.json`, `lexicon.json`, optional `core-lexicon.json`)
    /// plus any SHA256-verified extension packs installed via `LexiconPackStore`.
    public static func loadFromMainBundle() -> OfflineLexiconIndex {
        let wb = Bundle.main.url(forResource: "wordbooks", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        let lex = Bundle.main.url(forResource: "lexicon", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        let coreData = Bundle.main.url(forResource: "core-lexicon", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
        let wbDecoded = wb.flatMap { try? WordBookDataset.decode(from: $0) }
        let lexDecoded = lex.flatMap { try? LexiconExtensionDataset.decode(from: $0) }
        var packs: [DownloadedLexiconPackPayload] = []
        if let coreData,
           let decoded = try? DownloadedLexiconPackPayload.decode(from: coreData) {
            packs.append(decoded)
        }
        packs.append(contentsOf: LexiconPackStore.shared.loadAllInstalledPacks())
        let bundledSQLite = Bundle.main.url(forResource: "core-lexicon", withExtension: "sqlite")
            .flatMap { SQLiteLexiconStore(databaseURL: $0) }
        let installedSQLite = LexiconPackStore.shared.loadAllInstalledSQLiteStores()
        return OfflineLexiconIndex(
            wordBooks: wbDecoded,
            lexicon: lexDecoded,
            extraPacks: packs,
            sqliteStore: bundledSQLite,
            sqliteStores: installedSQLite
        )
    }

    public func search(_ rawQuery: String, limit: Int = 20) -> [Lexeme] {
        let trimmed = RussianTextProcessor.stripAcuteAccents(from: rawQuery)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .precomposedStringWithCanonicalMapping
        guard !trimmed.isEmpty else { return [] }

        let maxResults = max(1, limit)
        let ruKey = Self.key(for: trimmed)
        let zhKey = Self.normZh(trimmed)
        let isRussianQuery = trimmed.unicodeScalars.contains { (0x0400...0x04FF).contains($0.value) }

        var scored: [(score: Int, index: Int, lexeme: Lexeme)] = []
        scored.reserveCapacity(min(32, maxResults))
        var seenIndices = Set<Int>()

        func appendHit(_ idx: Int, score: Int) {
            guard seenIndices.insert(idx).inserted else { return }
            scored.append((score, idx, entries[idx].lexeme))
        }

        if isRussianQuery {
            // Fast O(1) exact lemma and exact inflected-form lookup
            if let exactLemmas = lemmaExactIndex[ruKey] {
                for idx in exactLemmas { appendHit(idx, score: 0) }
            }
            if let exactForms = formExactIndex[ruKey] {
                for idx in exactForms { appendHit(idx, score: 1) }
            }

            // Prefix / substring pass only when needed
            if scored.count < maxResults {
                for (idx, entry) in entries.enumerated() where !seenIndices.contains(idx) {
                    if entry.normalizedLemma.hasPrefix(ruKey) {
                        appendHit(idx, score: 2)
                    } else if entry.normalizedForms.contains(where: { $0.hasPrefix(ruKey) }) {
                        appendHit(idx, score: 3)
                    } else if ruKey.count >= 3 && entry.normalizedLemma.contains(ruKey) {
                        appendHit(idx, score: 4)
                    }
                }
            }

            // Edit-distance typo fallback only when primary matches are sparse, restricted to same-initial length±1 buckets
            if scored.count < min(5, maxResults), ruKey.count >= 4, let first = ruKey.first {
                let len = ruKey.count
                for candidateLen in (len - 1)...(len + 1) where candidateLen >= 3 {
                    let bucket = FuzzyBucketKey(first: first, length: candidateLen)
                    guard let bucketIndices = ruFuzzyBuckets[bucket] else { continue }
                    for idx in bucketIndices where !seenIndices.contains(idx) {
                        if Self.editDistanceAtMostOne(ruKey, entries[idx].normalizedLemma) {
                            appendHit(idx, score: 5)
                        }
                    }
                }
            }
        } else {
            // Fast O(1) exact Chinese gloss-part lookup
            if let exactZh = zhExactIndex[zhKey] {
                for idx in exactZh { appendHit(idx, score: 0) }
            }

            if scored.count < maxResults {
                for (idx, entry) in entries.enumerated() where !seenIndices.contains(idx) {
                    if entry.glossParts.contains(where: { $0.hasPrefix(zhKey) }) {
                        appendHit(idx, score: 1)
                    } else if entry.normalizedGloss.contains(zhKey) {
                        appendHit(idx, score: 2)
                    } else if !ruKey.isEmpty && entry.normalizedLemma.hasPrefix(ruKey) {
                        appendHit(idx, score: 3)
                    }
                }
            }
        }

        scored.sort {
            if $0.score != $1.score { return $0.score < $1.score }
            return $0.index < $1.index
        }
        var results = Array(scored.prefix(maxResults).map(\.lexeme))
        if !sqliteStores.isEmpty, results.count < maxResults {
            var seen = Set(results.map { ($0.stress ?? Self.key(for: $0.lemma)) + "|" + Self.normZh(String($0.gloss.prefix(12))) })
            for store in sqliteStores where results.count < maxResults {
                let extra = store.search(trimmed, limit: maxResults)
                for item in extra where results.count < maxResults {
                    let k = (item.stress ?? Self.key(for: item.lemma)) + "|" + Self.normZh(String(item.gloss.prefix(12)))
                    if seen.insert(k).inserted {
                        results.append(item)
                    }
                }
            }
        }
        return results
    }

    /// Merges local offline matches with online dictionary entries while keeping stable order and deduplicating.
    public static func mergeAndDeduplicate(local: [Lexeme], remote: [Lexeme], query: String) -> [Lexeme] {
        var seen = Set<String>()
        var merged: [Lexeme] = []
        for item in local + remote {
            let k = (item.stress ?? Self.key(for: item.lemma)) + "|" + Self.normZh(item.gloss.prefix(12).description)
            if seen.insert(k).inserted {
                merged.append(item)
            }
        }
        return DictionaryLookupSession.rankEntries(merged, for: query)
    }

    private static func key(for text: String) -> String {
        RussianTextProcessor.normalizedSearchKey(for: text)
    }

    private static func normZh(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
    }

    private static func editDistanceAtMostOne(_ a: String, _ b: String) -> Bool {
        let s = Array(a)
        let t = Array(b)
        if abs(s.count - t.count) > 1 { return false }
        var i = 0, j = 0, edits = 0
        while i < s.count && j < t.count {
            if s[i] == t[j] {
                i += 1; j += 1
            } else {
                edits += 1
                if edits > 1 { return false }
                if s.count > t.count { i += 1 }
                else if t.count > s.count { j += 1 }
                else { i += 1; j += 1 }
            }
        }
        if i < s.count || j < t.count { edits += 1 }
        return edits <= 1
    }

    private static func extraForms(for lemma: String) -> [WordForm]? {
        switch key(for: lemma) {
        case "студент":
            return [
                WordForm(surface: "студе́нта", label: "单数二格 / 四格"),
                WordForm(surface: "студе́нту", label: "单数三格"),
                WordForm(surface: "студе́нты", label: "复数一格"),
                WordForm(surface: "студе́нтов", label: "复数二格")
            ]
        case "книга":
            return [
                WordForm(surface: "кни́ги", label: "单数二格 / 复数一格"),
                WordForm(surface: "кни́гу", label: "单数四格"),
                WordForm(surface: "кни́гой", label: "单数五格"),
                WordForm(surface: "кни́ге", label: "单数三格 / 六格")
            ]
        case "университет":
            return [
                WordForm(surface: "университе́та", label: "单数二格"),
                WordForm(surface: "университе́те", label: "单数六格"),
                WordForm(surface: "университе́ты", label: "复数一格")
            ]
        case "магазин":
            return [
                WordForm(surface: "магази́на", label: "单数二格"),
                WordForm(surface: "магази́не", label: "单数六格"),
                WordForm(surface: "магази́ны", label: "复数一格")
            ]
        default:
            return nil
        }
    }

    /// Curated core A1 bidirectional vocabulary (guaranteed offline availability even without network).
    private static let coreA1Lexemes: [Lexeme] = [
        Lexeme(
            id: "core-zdravstvuyte", lemma: "здравствуйте", stress: "здра́вствуйте",
            gloss: "感叹词 · 您好；你好（正式/礼貌问候）",
            forms: [WordForm(surface: "здра́вствуй", label: "单数非正式")],
            examples: ["Здра́вствуйте, профе́ссор!\n教授您好！"]
        ),
        Lexeme(
            id: "core-spasibo", lemma: "спасибо", stress: "спаси́бо",
            gloss: "感叹词 · 谢谢；感谢",
            forms: nil,
            examples: ["Большо́е спаси́бо за по́мощь!\n非常感谢你的帮助！"]
        ),
        Lexeme(
            id: "core-poka", lemma: "пока", stress: "пока́",
            gloss: "感叹词 · 再见；拜拜（非正式）",
            forms: nil,
            examples: ["Пока́, до за́втра!\n再见，明天见！"]
        ),
        Lexeme(
            id: "core-do-svidaniya", lemma: "до свидания", stress: "до свида́ния",
            gloss: "短语 · 再见（礼貌）",
            forms: nil,
            examples: ["До свида́ния, всего́ до́брого!\n再见，祝一切顺利！"]
        ),
        Lexeme(
            id: "core-uchitsya", lemma: "учиться", stress: "учи́ться",
            gloss: "动词 · 学习；就读",
            forms: [
                WordForm(surface: "учу́сь", label: "我（现在时）"),
                WordForm(surface: "у́чишься", label: "你（现在时）"),
                WordForm(surface: "у́чится", label: "他/她（现在时）"),
                WordForm(surface: "учи́лся", label: "过去时阳性")
            ],
            examples: ["Я учу́сь в университе́те.\n我在大学学习。"]
        ),
        Lexeme(
            id: "core-uchitel", lemma: "учитель", stress: "учи́тель",
            gloss: "名词 · 老师；教师",
            forms: [
                WordForm(surface: "учи́теля", label: "单数二格"),
                WordForm(surface: "учителя́", label: "复数一格")
            ],
            examples: ["Наш учи́тель о́чень до́брый.\n我们的老师非常和蔼。"]
        ),
        Lexeme(
            id: "core-prepodavatel", lemma: "преподаватель", stress: "преподава́тель",
            gloss: "名词 · 老师；大学讲师",
            forms: [WordForm(surface: "преподава́тели", label: "复数一格")],
            examples: ["Преподава́тель объясня́ет но́вую те́му.\n老师正在讲解新课题。"]
        ),
        Lexeme(
            id: "core-drug", lemma: "друг", stress: "друг",
            gloss: "名词 · 朋友",
            forms: [
                WordForm(surface: "дру́га", label: "单数二格"),
                WordForm(surface: "друзья́", label: "复数一格"),
                WordForm(surface: "друзе́й", label: "复数二格")
            ],
            examples: ["Это мой лу́чший друг.\n这是我最好的朋友。"]
        ),
        Lexeme(
            id: "core-chelovek", lemma: "человек", stress: "челове́к",
            gloss: "名词 · 人",
            forms: [
                WordForm(surface: "лю́ди", label: "复数一格（人们）"),
                WordForm(surface: "люде́й", label: "复数二格")
            ],
            examples: ["Здесь мно́го люде́й.\n这里有很多人。"]
        ),
        Lexeme(
            id: "core-rossiya", lemma: "Россия", stress: "Росси́я",
            gloss: "专有名词 · 俄罗斯",
            forms: [
                WordForm(surface: "Росси́и", label: "二格 / 三格 / 六格"),
                WordForm(surface: "Росси́ю", label: "四格")
            ],
            examples: ["Он живёт в Росси́и.\n他住在俄罗斯。"]
        ),
        Lexeme(
            id: "core-kitay", lemma: "Китай", stress: "Кита́й",
            gloss: "专有名词 · 中国",
            forms: [
                WordForm(surface: "Кита́я", label: "二格"),
                WordForm(surface: "Кита́е", label: "六格")
            ],
            examples: ["Я из Кита́я.\n我来自中国。"]
        ),
        Lexeme(
            id: "core-est", lemma: "есть", stress: "есть",
            gloss: "动词 · 吃；吃饭",
            forms: [
                WordForm(surface: "ем", label: "我（现在时）"),
                WordForm(surface: "ешь", label: "你（现在时）"),
                WordForm(surface: "ел", label: "过去时阳性")
            ],
            examples: ["Я хочу́ есть.\n我想吃饭了。"]
        ),
        Lexeme(
            id: "core-lyubit", lemma: "любить", stress: "люби́ть",
            gloss: "动词 · 喜欢；爱",
            forms: [
                WordForm(surface: "люблю́", label: "我（现在时）"),
                WordForm(surface: "лю́бишь", label: "你（现在时）"),
                WordForm(surface: "лю́бит", label: "他/她（现在时）")
            ],
            examples: ["Я люблю́ чита́ть кни́ги.\n我喜欢读书。"]
        ),
        Lexeme(
            id: "core-rabota", lemma: "работа", stress: "рабо́та",
            gloss: "名词 · 工作",
            forms: [
                WordForm(surface: "рабо́ты", label: "单数二格 / 复数一格"),
                WordForm(surface: "рабо́те", label: "单数三格 / 六格"),
                WordForm(surface: "рабо́тать", label: "动词原形（工作）")
            ],
            examples: ["У меня́ сего́дня мно́го рабо́ты.\n我今天有很多工作。"]
        ),
        Lexeme(
            id: "core-basketbol", lemma: "баскетбол", stress: "баскетбо́л",
            gloss: "名词 · 篮球",
            forms: [
                WordForm(surface: "баскетбо́ла", label: "二格"),
                WordForm(surface: "баскетбо́лом", label: "五格")
            ],
            examples: ["Мы игра́ем в баскетбо́л по суббо́там.\n我们周六打篮球。"]
        ),
        Lexeme(
            id: "core-idti", lemma: "идти", stress: "идти́",
            gloss: "动词 · 走；去（定向未完成体）",
            forms: [
                WordForm(surface: "иду́", label: "我（现在时）"),
                WordForm(surface: "идёшь", label: "你（现在时）"),
                WordForm(surface: "шёл", label: "过去时阳性"),
                WordForm(surface: "шла", label: "过去时阴性")
            ],
            examples: ["Я иду́ в магази́н.\n我正在去商店。"]
        ),
        Lexeme(
            id: "core-govorit", lemma: "говорить", stress: "говори́ть",
            gloss: "动词 · 说；讲",
            forms: [
                WordForm(surface: "говорю́", label: "我（现在时）"),
                WordForm(surface: "говори́шь", label: "你（现在时）"),
                WordForm(surface: "говори́л", label: "过去时阳性")
            ],
            examples: ["Я немного говорю́ по-ру́сски.\n我会说一点俄语。"]
        ),
        Lexeme(
            id: "core-kniga", lemma: "книга", stress: "кни́га",
            gloss: "名词 · 书；书籍",
            forms: [
                WordForm(surface: "кни́ги", label: "单数二格 / 复数一格"),
                WordForm(surface: "кни́гу", label: "单数四格"),
                WordForm(surface: "кни́гой", label: "单数五格"),
                WordForm(surface: "кни́ге", label: "单数三格 / 六格")
            ],
            examples: ["Это интере́сная кни́га.\n这是一本有趣的书。"]
        )
    ]
}
