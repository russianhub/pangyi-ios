import Foundation

public struct ResourceBilingualLine: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let speaker: String?
    public let ru: String
    public let zh: String
}

public struct LibrarySampleText: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let level: String
    public let paragraphs: [ResourceBilingualLine]
}

public struct VideoSampleDialogue: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let sceneNoteZh: String
    public let lines: [ResourceBilingualLine]
}

public struct FilmSampleWord: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let wordRu: String
    public let meaningZh: String
    public let sampleLineRu: String
    public let sampleLineZh: String
    public let tagZh: String

    public func makeFavoriteStudyItem() -> StudyItem {
        let bare = RussianTextProcessor.stripAcuteAccents(from: wordRu)
        return StudyItem(
            id: "word:resource:\(id)",
            kind: .word,
            russianText: bare,
            stressedText: wordRu,
            chineseMeaning: meaningZh,
            contextSentence: "\(sampleLineRu)（\(sampleLineZh)）"
        )
    }
}

public struct PodcastSampleEpisode: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let titleZh: String
    public let titleRu: String
    public let durationLabel: String
    public let transcript: [ResourceBilingualLine]
}

public struct ResourcesSampleDataset: Codable, Equatable, Sendable {
    public let version: Int
    public let sourceLabel: String
    public let externalMediaNotice: String
    public let libraryTexts: [LibrarySampleText]
    public let videoDialogues: [VideoSampleDialogue]
    public let filmWords: [FilmSampleWord]
    public let podcastEpisodes: [PodcastSampleEpisode]

    public static func decode(from data: Data) throws -> ResourcesSampleDataset {
        let dataset = try JSONDecoder().decode(ResourcesSampleDataset.self, from: data)
        guard dataset.version == 1,
              !dataset.libraryTexts.isEmpty,
              !dataset.videoDialogues.isEmpty,
              !dataset.filmWords.isEmpty,
              !dataset.podcastEpisodes.isEmpty else {
            throw ServiceError.invalidResponse
        }
        return dataset
    }
}
