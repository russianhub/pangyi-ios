import Foundation

/// Pure-Swift vocabulary exporter for Anki (`.tsv`) and spreadsheet-compatible CSV (`.csv`).
/// Free users can preview/export up to `freeExportLimit` items; Pro users export unlimited items.
public enum VocabExportFormatter {
    public static let freeExportLimit = 20

    public enum Format: String, CaseIterable, Sendable {
        case ankiTSV
        case csv

        public var fileExtension: String {
            switch self {
            case .ankiTSV: return "tsv"
            case .csv: return "csv"
            }
        }
    }

    public struct ExportResult: Equatable, Sendable {
        public let format: Format
        public let content: String
        public let exportedCount: Int
        public let totalCount: Int
        public let wasTruncatedForFree: Bool
        public let suggestedFilename: String

        public init(
            format: Format,
            content: String,
            exportedCount: Int,
            totalCount: Int,
            wasTruncatedForFree: Bool,
            suggestedFilename: String
        ) {
            self.format = format
            self.content = content
            self.exportedCount = exportedCount
            self.totalCount = totalCount
            self.wasTruncatedForFree = wasTruncatedForFree
            self.suggestedFilename = suggestedFilename
        }
    }

    public static func export(items: [StudyItem], format: Format, isPro: Bool) -> ExportResult {
        switch format {
        case .ankiTSV:
            return buildAnkiTSV(items: items, isPro: isPro)
        case .csv:
            return buildCSV(items: items, isPro: isPro)
        }
    }

    /// Generates an Anki-ready 3-column tab-separated deck:
    /// Front (Stressed Russian), Back (Chinese Meaning + Context), Tags (`pangyi pangyi_word|sentence`)
    public static func buildAnkiTSV(items: [StudyItem], isPro: Bool) -> ExportResult {
        let slice = isPro ? items : Array(items.prefix(freeExportLimit))
        let truncated = !isPro && items.count > freeExportLimit

        var lines: [String] = [
            "#separator:tab",
            "#html:false",
            "#columns:Front\tBack\tTags"
        ]
        for item in slice {
            let front = sanitizeTSVField((item.stressedText?.isEmpty == false ? item.stressedText : nil) ?? item.russianText)
            var backParts: [String] = [item.chineseMeaning]
            if let lemma = item.lemma, !lemma.isEmpty, lemma != item.russianText {
                backParts.append("[\(lemma)]")
            }
            if let ctx = item.contextSentence, !ctx.isEmpty {
                backParts.append("例: \(ctx)")
            }
            let back = sanitizeTSVField(backParts.joined(separator: " | "))
            let tags = "pangyi pangyi_\(item.kind.rawValue)"
            lines.append("\(front)\t\(back)\t\(tags)")
        }

        return ExportResult(
            format: .ankiTSV,
            content: lines.joined(separator: "\n") + "\n",
            exportedCount: slice.count,
            totalCount: items.count,
            wasTruncatedForFree: truncated,
            suggestedFilename: "pangyi-anki-\(slice.count).tsv"
        )
    }

    /// Generates an RFC-4180 UTF-8 CSV (with BOM so Excel/Numbers opens Cyrillic & Chinese cleanly).
    public static func buildCSV(items: [StudyItem], isPro: Bool) -> ExportResult {
        let slice = isPro ? items : Array(items.prefix(freeExportLimit))
        let truncated = !isPro && items.count > freeExportLimit

        var lines: [String] = [
            "\u{FEFF}Russian,Stressed,Lemma,Chinese,Kind,Context,ReviewStreak"
        ]
        for item in slice {
            let row = [
                csvEscape(item.russianText),
                csvEscape(item.stressedText ?? item.russianText),
                csvEscape(item.lemma ?? ""),
                csvEscape(item.chineseMeaning),
                csvEscape(item.kind.rawValue),
                csvEscape(item.contextSentence ?? ""),
                String(item.reviewState.streak)
            ].joined(separator: ",")
            lines.append(row)
        }

        return ExportResult(
            format: .csv,
            content: lines.joined(separator: "\r\n") + "\r\n",
            exportedCount: slice.count,
            totalCount: items.count,
            wasTruncatedForFree: truncated,
            suggestedFilename: "pangyi-vocab-\(slice.count).csv"
        )
    }

    private static func sanitizeTSVField(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\t", with: " ")
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func csvEscape(_ raw: String) -> String {
        var clean = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
        let leadingTrimmed = clean.drop(while: { $0 == " " || $0 == "\t" })
        if let first = leadingTrimmed.first,
           first == "=" || first == "+" || first == "-" || first == "@" || clean.hasPrefix("\t") {
            clean = "'" + clean
        }
        if clean.contains(",") || clean.contains("\"") {
            return "\"\(clean.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        return clean
    }
}
