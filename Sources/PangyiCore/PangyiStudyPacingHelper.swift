import Foundation

/// Pure Swift offline adaptive study pacing helper (SM-2 backlog smoother,
/// streak freeze evaluator, shadowing rhythm scorer & weighted mastery).
public enum PangyiStudyPacingHelper {
    public struct BacklogPlan: Equatable, Sendable {
        public let dailyCap: Int
        public let dailyCounts: [Int]
        public let overflowCount: Int
    }

    public struct StreakResult: Equatable, Sendable {
        public let streak: Int
        public let freezesUsed: Int
    }

    public struct RhythmResult: Equatable, Sendable {
        public let paceLabel: String
        public let score: Int
    }

    public static func smoothReviewBacklog(dueDays: [Int], dailyCap: Int = 30, horizonDays: Int = 7) -> BacklogPlan {
        let cap = max(1, dailyCap)
        let horizon = max(1, horizonDays)
        var counts = Array(repeating: 0, count: horizon)
        var overflow = 0

        for due in dueDays.sorted() {
            let startIdx = max(0, min(horizon - 1, due - 1))
            var placed = false
            for dayIdx in startIdx..<horizon where counts[dayIdx] < cap {
                counts[dayIdx] += 1
                placed = true
                break
            }
            if !placed { overflow += 1 }
        }
        return BacklogPlan(dailyCap: cap, dailyCounts: counts, overflowCount: overflow)
    }

    /// Evaluates consecutive streak from sorted epoch-day integers, allowing 2-day gap when freeze tokens remain.
    public static func evaluateStreakWithFreeze(activeEpochDays: [Int], freezeTokens: Int) -> StreakResult {
        let sorted = Array(Set(activeEpochDays)).sorted()
        guard !sorted.isEmpty else { return StreakResult(streak: 0, freezesUsed: 0) }
        var streak = 1
        var used = 0
        var remaining = max(0, freezeTokens)

        var idx = sorted.count - 1
        while idx > 0 {
            let diff = sorted[idx] - sorted[idx - 1]
            if diff == 1 {
                streak += 1
            } else if diff == 2 && remaining > 0 {
                remaining -= 1
                used += 1
                streak += 1
            } else {
                break
            }
            idx -= 1
        }
        return StreakResult(streak: streak, freezesUsed: used)
    }

    public static func shadowingPaceScore(targetDurationMs: Int, actualDurationMs: Int) -> RhythmResult {
        let target = Double(max(1, targetDurationMs))
        let actual = Double(max(1, actualDurationMs))
        let ratio = actual / target
        let label = ratio < 0.8 ? "too_fast" : (ratio > 1.25 ? "too_slow" : "good")
        let score = max(0, Int(((1.0 - min(1.0, abs(1.0 - ratio))) * 100.0).rounded()))
        return RhythmResult(paceLabel: label, score: score)
    }

    public static func weightedMasteryScore(accuracy: Double, retentionRate: Double, speedFactor: Double) -> Int {
        let a = max(0.0, min(1.0, accuracy))
        let r = max(0.0, min(1.0, retentionRate))
        let s = max(0.5, min(1.0, speedFactor))
        return Int(((a * 0.45 + r * 0.40 + s * 0.15) * 100.0).rounded())
    }
}
