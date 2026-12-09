import Foundation

public struct ReviewState: Codable, Equatable, Sendable {
    public let dueAt: Date
    public let streak: Int

    public init(dueAt: Date, streak: Int = 0) {
        self.dueAt = dueAt
        self.streak = max(0, streak)
    }

    public func rated(remembered: Bool, at date: Date) -> Self {
        let intervals = [1, 3, 7, 14, 30]
        let index = min(streak, intervals.count - 1)
        let days = remembered ? intervals[index] : 1
        return Self(
            dueAt: date.addingTimeInterval(Double(days) * 86_400),
            streak: remembered ? index + 1 : 0
        )
    }
}
