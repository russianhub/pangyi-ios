import Foundation

/// Pure Swift Share Extension text intake sanitizer (H08 / R2-H05).
/// Enforces plain-text intake, blocks automatic URL fetching, reports truncation,
/// and optionally strips emails/phones before translation.
public enum PangyiShareIntakeGuard {
    public struct Result: Equatable, Sendable {
        public let accepted: Bool
        public let displayText: String
        public let detectedUrls: [String]
        public let autoFetchBlocked: Bool
        public let originalLength: Int
        public let truncated: Bool
        public let redactedCount: Int
    }

    public static func sanitize(_ rawInput: String?, maxScalars: Int = 300, redactPii: Bool = true) -> Result {
        let trimmed = (rawInput ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Result(
                accepted: false,
                displayText: "",
                detectedUrls: [],
                autoFetchBlocked: false,
                originalLength: 0,
                truncated: false,
                redactedCount: 0
            )
        }

        let urls = uniqueMatches(trimmed, pattern: #"\bhttps?://[^\s<>()]+"#, caseInsensitive: true)
        var working = trimmed
        var redacted = 0

        if redactPii {
            let emailReplaced = replaceAll(working, pattern: #"\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b"#, with: "[REDACTED_EMAIL]", caseInsensitive: true)
            working = emailReplaced.text
            redacted += emailReplaced.count

            let phoneReplaced = replaceAll(working, pattern: #"\b\+?\d[\d\s-]{7,15}\d\b"#, with: "[REDACTED_PHONE]", caseInsensitive: false)
            working = phoneReplaced.text
            redacted += phoneReplaced.count
        }

        let origLen = trimmed.unicodeScalars.count
        let scalars = Array(working.unicodeScalars)
        let truncated = scalars.count > maxScalars
        let finalText = truncated ? String(String.UnicodeScalarView(scalars.prefix(maxScalars))) : working

        return Result(
            accepted: true,
            displayText: finalText,
            detectedUrls: urls,
            autoFetchBlocked: !urls.isEmpty,
            originalLength: origLen,
            truncated: truncated,
            redactedCount: redacted
        )
    }

    private static func uniqueMatches(_ text: String, pattern: String, caseInsensitive: Bool) -> [String] {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen: Set<String> = []
        var out: [String] = []
        for m in regex.matches(in: text, options: [], range: range) {
            if let r = Range(m.range, in: text) {
                let s = String(text[r])
                if seen.insert(s).inserted { out.append(s) }
            }
        }
        return out
    }

    private static func replaceAll(_ text: String, pattern: String, with replacement: String, caseInsensitive: Bool) -> (text: String, count: Int) {
        let opts: NSRegularExpression.Options = caseInsensitive ? [.caseInsensitive] : []
        guard let regex = try? NSRegularExpression(pattern: pattern, options: opts) else { return (text, 0) }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let count = regex.numberOfMatches(in: text, options: [], range: range)
        let replaced = regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: replacement)
        return (replaced, count)
    }
}
