import Foundation

/// Pure Swift translation privacy DLP guard (mirrors backend r2_backup_and_privacy_guard.mjs
/// and Android PangyiPrivacyDlpGuard.kt).
public enum PangyiPrivacyDlpGuard {
    public struct Result: Equatable, Sendable {
        public let allowPublicCache: Bool
        public let reasons: [String]

        public init(allowPublicCache: Bool, reasons: [String]) {
            self.allowPublicCache = allowPublicCache
            self.reasons = reasons
        }
    }

    public static func luhnCheck(_ raw: String) -> Bool {
        let digits = raw.compactMap { $0.isNumber ? Int(String($0)) : nil }
        guard digits.count >= 13 && digits.count <= 19 else { return false }
        var sum = 0
        var alt = false
        for n in digits.reversed() {
            var v = n
            if alt {
                v *= 2
                if v > 9 { v -= 9 }
            }
            sum += v
            alt.toggle()
        }
        return sum % 10 == 0
    }

    public static func classify(_ text: String?) -> Result {
        let s = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return Result(allowPublicCache: false, reasons: ["EMPTY"]) }

        var reasons: [String] = []
        if matches(s, pattern: #"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"#, caseInsensitive: true) {
            reasons.append("EMAIL")
        }
        if matches(s, pattern: #"\b\+?\d[\d\s\-()]{7,15}\d\b"#) {
            reasons.append("PHONE_OR_ID_NUMBER")
        }
        for candidate in findAll(s, pattern: #"(?:\d[\s-]?){13,19}"#) where luhnCheck(candidate) {
            reasons.append("BANK_CARD_LUHN")
            break
        }
        if matches(s, pattern: #"(?:ИНН|СНИЛС|ОГРН|паспорт)\s*[:№]?\s*\d{6,}"#, caseInsensitive: true) {
            reasons.append("RU_GOV_ID")
        }
        if matches(s, pattern: #"(?:eyJ[A-Za-z0-9_-]{10,}\.|sk-[A-Za-z0-9]{16,}|ghp_[A-Za-z0-9]{20,}|Bearer\s+\S{12,})"#) {
            reasons.append("SECRET_OR_TOKEN")
        }
        if matches(s, pattern: #"(?:с\s+НДС|без\s+НДС|договор|инвойс|сч[её]т|коммерческое\s+предложение|报价单|合同|发票|身份证|护照)"#, caseInsensitive: true) {
            reasons.append("PRIVATE_BUSINESS_OR_DOC")
        }
        if s.unicodeScalars.count > 120 {
            reasons.append("OVER_PUBLIC_CACHE_LENGTH")
        }
        return Result(allowPublicCache: reasons.isEmpty, reasons: reasons)
    }

    private static func matches(_ text: String, pattern: String, caseInsensitive: Bool = false) -> Bool {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return false }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    private static func findAll(_ text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, options: [], range: range).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }
}
