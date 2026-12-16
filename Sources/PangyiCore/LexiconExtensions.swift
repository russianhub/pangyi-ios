import Foundation

public struct RootFamilyMember: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let word: String
    public let stressed: String
    public let pos: String
    public let zh: String
}

public struct WordRootFamily: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let root: String
    public let meaningZh: String
    public let meaningRu: String
    public let members: [RootFamilyMember]
}

public struct HomographSense: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let stressed: String
    public let meaningZh: String
    public let meaningRu: String
    public let exampleRu: String
    public let exampleZh: String

    /// 为同形异音词生成带义项 ID 的独立收藏项，避免 замок 的两个义项合并成一条
    public func makeFavoriteStudyItem(baseWord: String) -> StudyItem {
        StudyItem(
            id: "word:homograph:\(id)",
            kind: .word,
            russianText: baseWord,
            stressedText: stressed,
            lemma: baseWord,
            chineseMeaning: meaningZh,
            contextSentence: exampleRu
        )
    }
}

public struct HomographGroup: Codable, Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let baseWord: String
    public let senses: [HomographSense]
}

public struct LexiconExtensionDataset: Codable, Equatable, Sendable {
    public let version: Int
    public let language: String
    public let rootFamilies: [WordRootFamily]
    public let homographs: [HomographGroup]
    public let accentDictionary: [String: String]

    public static func decode(from data: Data) throws -> LexiconExtensionDataset {
        let ds = try JSONDecoder().decode(LexiconExtensionDataset.self, from: data)
        guard ds.version == 1, ds.language == "ru",
              !ds.rootFamilies.isEmpty, !ds.homographs.isEmpty else {
            throw ServiceError.invalidResponse
        }
        return ds
    }
}

public struct AccentAnnotationResult: Equatable, Sendable {
    public let annotatedText: String
    public let ambiguousWords: [HomographGroup]
}

public enum AccentAnnotator {
    public static func annotate(
        text: String,
        dataset: LexiconExtensionDataset,
        selectedSenses: [String: String] = [:]
    ) -> AccentAnnotationResult {
        let tokens = RussianTextProcessor.tokenize(text)
        let homoByBase = Dictionary(uniqueKeysWithValues: dataset.homographs.map {
            (RussianTextProcessor.foldYoToYe(RussianTextProcessor.normalizeRussianWord($0.baseWord)), $0)
        })

        var out = ""
        var foundAmbiguous: [HomographGroup] = []
        var seenHomo = Set<String>()

        for token in tokens {
            if token.kind == .russianWord {
                let key = token.foldYoKey
                if let homo = homoByBase[key] {
                    if seenHomo.insert(homo.id).inserted {
                        foundAmbiguous.append(homo)
                    }
                    if let chosenID = selectedSenses[homo.id],
                       let sense = homo.senses.first(where: { $0.id == chosenID }) {
                        out += preserveInitialCase(source: token.surface, replacement: sense.stressed)
                    } else {
                        out += token.surface
                    }
                } else if let stressed = dataset.accentDictionary[key] {
                    out += preserveInitialCase(source: token.surface, replacement: stressed)
                } else {
                    out += token.surface
                }
            } else {
                out += token.surface
            }
        }
        return AccentAnnotationResult(annotatedText: out, ambiguousWords: foundAmbiguous)
    }

    private static func preserveInitialCase(source: String, replacement: String) -> String {
        guard let firstSrc = source.first, firstSrc.isUppercase, let firstRep = replacement.first else {
            return replacement
        }
        return String(firstRep).uppercased(with: Locale(identifier: "ru_RU")) + replacement.dropFirst()
    }
}

// MARK: - Local Word Root Quiz (6 Original MCQs from Existing Root Families)

public struct WordRootQuizQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let root: String
    public let rootMeaningZh: String
    public let rootMeaningRu: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        root: String,
        rootMeaningZh: String,
        rootMeaningRu: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.root = root
        self.rootMeaningZh = rootMeaningZh
        self.rootMeaningRu = rootMeaningRu
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum WordRootQuizBuilder {
    public static func buildQuestions(from families: [WordRootFamily], limit: Int = 6) -> [WordRootQuizQuestion] {
        let validFamilies = families.filter { !$0.members.isEmpty }
        guard validFamilies.count >= 2 else { return [] }

        var questions: [WordRootQuizQuestion] = []
        let targetCount = max(1, limit)

        for i in 0..<targetCount {
            let family = validFamilies[i % validFamilies.count]
            let member = family.members[(i / validFamilies.count) % family.members.count]
            let correctOption = "\(member.stressed)（\(member.zh)）"

            var distractors: [String] = []
            for offset in 1..<validFamilies.count where distractors.count < 3 {
                let other = validFamilies[(i + offset) % validFamilies.count]
                if other.id == family.id { continue }
                let m = other.members[i % other.members.count]
                let opt = "\(m.stressed)（\(m.zh)）"
                if opt != correctOption && !distractors.contains(opt) {
                    distractors.append(opt)
                }
            }
            guard distractors.count >= 1 else { continue }

            var options = distractors
            let insertAt = i % (options.count + 1)
            options.insert(correctOption, at: insertAt)

            questions.append(
                WordRootQuizQuestion(
                    id: "root-quiz-\(i + 1)-\(family.id)-\(member.id)",
                    root: family.root,
                    rootMeaningZh: family.meaningZh,
                    rootMeaningRu: family.meaningRu,
                    options: options,
                    correctIndex: insertAt,
                    explanationZh: "词根 \(family.root)（\(family.meaningZh)）对应同根词 \(member.stressed)（\(member.pos)，\(member.zh)）。"
                )
            )
        }
        return questions
    }
}

// MARK: - Device-Only Context Disambiguation Selected Sense Persistence

public enum ContextDisambiguationStore {
    public static let storageKey = "pangyi.lexicon.context.selectedSenseByGroup.v1"

    public static func loadAll(defaults: UserDefaults = .standard) -> [String: String] {
        defaults.dictionary(forKey: storageKey) as? [String: String] ?? [:]
    }

    public static func selectedSenseID(for groupID: String, defaults: UserDefaults = .standard) -> String? {
        loadAll(defaults: defaults)[groupID]
    }

    public static func save(groupID: String, senseID: String, defaults: UserDefaults = .standard) {
        var all = loadAll(defaults: defaults)
        all[groupID] = senseID
        defaults.set(all, forKey: storageKey)
    }
}

// MARK: - Device-Only Accent Annotator Draft (<= 500 chars)

public enum AccentAnnotatorDraftStore {
    public static let storageKey = "pangyi.lexicon.accent.lastParagraph.v1"
    public static let maxLength = 500

    public static func load(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func save(_ text: String, defaults: UserDefaults = .standard) {
        let limited = String(text.prefix(maxLength))
        defaults.set(limited, forKey: storageKey)
    }
}

// MARK: - Stress Minimal Pairs Quiz (6 MCQs from existing homographs, keeping both замок senses)

public struct StressMinimalPairQuestion: Identifiable, Equatable, Sendable {
    public let id: String
    public let groupID: String
    public let senseID: String
    public let baseWord: String
    public let meaningZh: String
    public let options: [String]
    public let correctIndex: Int
    public let explanationZh: String

    public init(
        id: String,
        groupID: String,
        senseID: String,
        baseWord: String,
        meaningZh: String,
        options: [String],
        correctIndex: Int,
        explanationZh: String
    ) {
        self.id = id
        self.groupID = groupID
        self.senseID = senseID
        self.baseWord = baseWord
        self.meaningZh = meaningZh
        self.options = options
        self.correctIndex = correctIndex
        self.explanationZh = explanationZh
    }
}

public enum StressMinimalPairQuizBuilder {
    public static func buildQuestions(from homographs: [HomographGroup], limit: Int = 6) -> [StressMinimalPairQuestion] {
        let validGroups = homographs.filter { $0.senses.count >= 2 }
        guard !validGroups.isEmpty else { return [] }

        // Ensure замок group comes first so both замок senses are guaranteed to be included
        let ordered = validGroups.sorted { lhs, rhs in
            let lIsZamok = lhs.baseWord.lowercased() == "замок"
            let rIsZamok = rhs.baseWord.lowercased() == "замок"
            if lIsZamok != rIsZamok { return lIsZamok }
            return lhs.id < rhs.id
        }

        var result: [StressMinimalPairQuestion] = []
        for group in ordered {
            let distinctStressed = group.senses.map(\.stressed)
            for (sIdx, sense) in group.senses.enumerated() {
                if result.count >= limit { break }
                let options = distinctStressed
                let correctIndex = sIdx
                result.append(
                    StressMinimalPairQuestion(
                        id: "stress-pair-\(group.id)-\(sense.id)",
                        groupID: group.id,
                        senseID: sense.id,
                        baseWord: group.baseWord,
                        meaningZh: sense.meaningZh,
                        options: options,
                        correctIndex: correctIndex,
                        explanationZh: "表示「\(sense.meaningZh)」时重音为 \(sense.stressed)（例句：\(sense.exampleRu)）。"
                    )
                )
            }
            if result.count >= limit { break }
        }
        return result
    }
}

public enum StressMinimalPairWrongStore {
    public static let storageKey = "pangyi.lexicon.stressPairQuiz.wrongIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> [String] {
        defaults.stringArray(forKey: storageKey) ?? []
    }

    @discardableResult
    public static func recordWrong(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        if !list.contains(questionID) {
            list.append(questionID)
            defaults.set(list, forKey: storageKey)
        }
        return list
    }

    @discardableResult
    public static func remove(questionID: String, defaults: UserDefaults = .standard) -> [String] {
        var list = load(defaults: defaults)
        list.removeAll { $0 == questionID }
        defaults.set(list, forKey: storageKey)
        return list
    }

    public static func clear(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: storageKey)
    }
}
