import Foundation

/// Pure Swift offline subtitle timeline & storage guard (H03 / R2-H03 / R2-H04 / I03).
public enum PangyiSubtitleTimelineHelper {
    public struct Cue: Equatable, Sendable {
        public let id: Int
        public let startMs: Int
        public let endMs: Int
        public let text: String

        public init(id: Int, startMs: Int, endMs: Int, text: String) {
            self.id = id
            self.startMs = startMs
            self.endMs = endMs
            self.text = text
        }
    }

    public struct Overlap: Equatable, Sendable {
        public let prevId: Int
        public let currId: Int
        public let overlapStartMs: Int
        public let overlapEndMs: Int
    }

    public struct ValidationResult: Equatable, Sendable {
        public let cues: [Cue]
        public let clampedCount: Int
        public let overlaps: [Overlap]
    }

    public struct StorageCheck: Equatable, Sendable {
        public let allowed: Bool
        public let neededBytes: Int64
        public let shortfallBytes: Int64
        public let shouldCleanupPartialFiles: Bool
    }

    public static func validateTimeline(_ input: [Cue]) -> ValidationResult {
        var clamped = 0
        var normalized = input.map { c -> Cue in
            let s = max(0, c.startMs)
            let e = max(s + 200, c.endMs)
            if c.endMs < c.startMs { clamped += 1 }
            return Cue(id: c.id, startMs: s, endMs: e, text: c.text)
        }
        normalized.sort { $0.startMs < $1.startMs }

        var overlaps: [Overlap] = []
        if normalized.count > 1 {
            for i in 1..<normalized.count {
                let prev = normalized[i - 1]
                let curr = normalized[i]
                if curr.startMs < prev.endMs {
                    overlaps.append(Overlap(
                        prevId: prev.id,
                        currId: curr.id,
                        overlapStartMs: curr.startMs,
                        overlapEndMs: min(prev.endMs, curr.endMs)
                    ))
                }
            }
        }
        return ValidationResult(cues: normalized, clampedCount: clamped, overlaps: overlaps)
    }

    public static func isBilingualAligned(ruCues: [Cue], zhCues: [Cue], maxDriftMs: Int = 300) -> Bool {
        guard ruCues.count == zhCues.count else { return false }
        for (ru, zh) in zip(ruCues, zhCues) {
            if abs(ru.startMs - zh.startMs) > maxDriftMs { return false }
        }
        return true
    }

    public static func checkStorage(requiredBytes: Int64, availableBytes: Int64, interrupted: Bool = false) -> StorageCheck {
        let needed = Int64(ceil(Double(max(0, requiredBytes)) * 1.15))
        let hasEnough = availableBytes >= needed
        return StorageCheck(
            allowed: hasEnough && !interrupted,
            neededBytes: needed,
            shortfallBytes: hasEnough ? 0 : (needed - availableBytes),
            shouldCleanupPartialFiles: interrupted || !hasEnough
        )
    }
}
