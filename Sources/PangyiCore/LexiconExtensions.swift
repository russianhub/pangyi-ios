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
