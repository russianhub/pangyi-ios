import Foundation

/// Pure Swift offline resilience, dynamic font scaling, bilingual a11y status copy,
/// and deterministic FNV-1a rollout bucketing (B04 / B06 / R2-B02..B04 / R2-I01).
public enum PangyiOfflineResilienceHelper {
    public struct FallbackState: Equatable, Sendable {
        public let source: String
        public let staleWarning: Bool
        public let canServe: Bool
    }

    public struct FontScaleResult: Equatable, Sendable {
        public let fontPt: Double
        public let expandToFullPage: Bool
    }

    public static func resolveOfflineFallback(
        networkAvailable: Bool,
        hasLocalCache: Bool,
        cacheAgeMs: Int64 = 0,
        maxStaleMs: Int64 = 7 * 86_400_000
    ) -> FallbackState {
        if networkAvailable {
            return FallbackState(source: "network", staleWarning: false, canServe: true)
        }
        if hasLocalCache {
            return FallbackState(source: "local_cache", staleWarning: cacheAgeMs > maxStaleMs, canServe: true)
        }
        return FallbackState(source: "none", staleWarning: false, canServe: false)
    }

    public static func computeDynamicFontScale(
        basePt: Double = 16.0,
        scaleFactor: Double = 1.0,
        minPt: Double = 12.0,
        maxPt: Double = 32.0
    ) -> FontScaleResult {
        let scaled = (basePt * scaleFactor * 10.0).rounded() / 10.0
        let clamped = max(minPt, min(maxPt, scaled))
        return FontScaleResult(fontPt: clamped, expandToFullPage: clamped >= 24.0)
    }

    public static func a11yStatusAnnouncement(status: String, errorCode: String? = nil, locale: String = "zh") -> String {
        if status == "error" {
            let suffix = errorCode.map { locale == "ru" ? ": \($0)" : "（\($0)）" } ?? ""
            return locale == "ru"
                ? "Ошибка выполнения\(suffix). Попробуйте снова."
                : "操作失败\(suffix)，请重试。"
        }
        if status == "completed" {
            return locale == "ru" ? "Готово." : "已完成。"
        }
        return locale == "ru" ? "Выполняется..." : "处理中…"
    }

    public static func deterministicRolloutBucket(userId: String, salt: String = "pangyi-r2") -> Int {
        let input = "\(salt):\(userId)"
        var hash: UInt32 = 2166136261
        for byte in input.utf8 {
            hash ^= UInt32(byte)
            hash = hash &* 16777619
        }
        return Int(hash % 100)
    }

    public static func isUserInRollout(userId: String, percentage: Int, salt: String = "pangyi-r2") -> Bool {
        let pct = max(0, min(100, percentage))
        if pct == 0 { return false }
        if pct == 100 { return true }
        return deterministicRolloutBucket(userId: userId, salt: salt) < pct
    }
}
