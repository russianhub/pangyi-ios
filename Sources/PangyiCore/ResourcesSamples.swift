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

// MARK: - Device-Only Resources Progress Persistence

public struct PodcastProgressSnapshot: Codable, Equatable, Sendable {
    public var lastEpisodeID: String?
    public var lastLineIndex: Int
    public var completedEpisodeIDs: [String]

    public init(lastEpisodeID: String? = nil, lastLineIndex: Int = 0, completedEpisodeIDs: [String] = []) {
        self.lastEpisodeID = lastEpisodeID
        self.lastLineIndex = max(0, lastLineIndex)
        self.completedEpisodeIDs = completedEpisodeIDs
    }
}

public enum PodcastProgressStore {
    public static let storageKey = "pangyi.resources.podcast.progress.v1"

    public static func load(defaults: UserDefaults = .standard) -> PodcastProgressSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(PodcastProgressSnapshot.self, from: data) else {
            return PodcastProgressSnapshot()
        }
        return decoded
    }

    public static func savePosition(episodeID: String, lineIndex: Int, defaults: UserDefaults = .standard) {
        var snap = load(defaults: defaults)
        snap.lastEpisodeID = episodeID
        snap.lastLineIndex = max(0, lineIndex)
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
    }

    @discardableResult
    public static func markCompleted(episodeID: String, defaults: UserDefaults = .standard) -> PodcastProgressSnapshot {
        var snap = load(defaults: defaults)
        if !snap.completedEpisodeIDs.contains(episodeID) {
            snap.completedEpisodeIDs.append(episodeID)
        }
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
        return snap
    }
}

public struct AudiobookProgressSnapshot: Codable, Equatable, Sendable {
    public var lastBookID: String?
    public var lastParagraphIndex: Int

    public init(lastBookID: String? = nil, lastParagraphIndex: Int = 0) {
        self.lastBookID = lastBookID
        self.lastParagraphIndex = max(0, lastParagraphIndex)
    }
}

public enum AudiobookProgressStore {
    public static let storageKey = "pangyi.resources.audiobook.progress.v1"

    public static func load(defaults: UserDefaults = .standard) -> AudiobookProgressSnapshot {
        guard let data = defaults.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(AudiobookProgressSnapshot.self, from: data) else {
            return AudiobookProgressSnapshot()
        }
        return decoded
    }

    public static func save(bookID: String, paragraphIndex: Int, defaults: UserDefaults = .standard) {
        let snap = AudiobookProgressSnapshot(lastBookID: bookID, lastParagraphIndex: max(0, paragraphIndex))
        if let data = try? JSONEncoder().encode(snap) {
            defaults.set(data, forKey: storageKey)
        }
    }
}

public enum VideoCourseProgressStore {
    public static let storageKey = "pangyi.resources.video.lastLessonID.v1"

    public static func loadLastLessonID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastLessonID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

public enum MovieClipProgressStore {
    public static let storageKey = "pangyi.resources.movie.lastClipID.v1"

    public static func loadLastClipID(defaults: UserDefaults = .standard) -> String? {
        defaults.string(forKey: storageKey)
    }

    public static func saveLastClipID(_ id: String, defaults: UserDefaults = .standard) {
        defaults.set(id, forKey: storageKey)
    }
}

// MARK: - Device-Only Podcast Speed (Separate Key), Library Search Draft & Film Word Learned Marker

public enum PodcastSpeedStore {
    public static let storageKey = "pangyi.resources.podcast.rate.v1"
    public static let defaultRate: Double = 0.45

    public static func loadRate(defaults: UserDefaults = .standard) -> Double {
        guard let raw = defaults.object(forKey: storageKey) else { return defaultRate }
        let val: Double
        if let d = raw as? Double {
            val = d
        } else if let f = raw as? Float {
            val = Double(f)
        } else if let n = raw as? NSNumber {
            val = n.doubleValue
        } else {
            return defaultRate
        }
        return min(max(val, 0.30), 0.60)
    }

    public static func saveRate(_ rate: Double, defaults: UserDefaults = .standard) {
        defaults.set(min(max(rate, 0.30), 0.60), forKey: storageKey)
    }
}

public enum LibrarySearchDraftStore {
    public static let storageKey = "pangyi.resources.library.lastQuery.v1"

    public static func load(defaults: UserDefaults = .standard) -> String {
        defaults.string(forKey: storageKey) ?? ""
    }

    public static func save(_ query: String, defaults: UserDefaults = .standard) {
        defaults.set(query, forKey: storageKey)
    }
}

public enum FilmWordLearnedStore {
    public static let storageKey = "pangyi.resources.filmWords.learnedIDs.v1"

    public static func load(defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: storageKey) ?? [])
    }

    @discardableResult
    public static func toggle(wordID: String, defaults: UserDefaults = .standard) -> Set<String> {
        var set = load(defaults: defaults)
        if set.contains(wordID) {
            set.remove(wordID)
        } else {
            set.insert(wordID)
        }
        defaults.set(Array(set).sorted(), forKey: storageKey)
        return set
    }
}
