import Foundation
import Testing
@testable import PangyiCore

struct VocabExportFormatterTests {
    private func makeItems(count: Int) -> [StudyItem] {
        (0..<count).map { idx in
            StudyItem(
                id: "word:item_\(idx)",
                kind: .word,
                russianText: "слово\(idx)",
                stressedText: "сло́во\(idx)",
                lemma: "слово\(idx)",
                chineseMeaning: idx == 0 ? "词, \"核心\"含义" : "释义\(idx)",
                contextSentence: idx == 0 ? "Это\tпример\nстроки." : nil
            )
        }
    }

    @Test func ankiTSVTruncatesForFreeAndExportsAllForPro() {
        let items = makeItems(count: 25)
        let freeRes = VocabExportFormatter.buildAnkiTSV(items: items, isPro: false)
        #expect(freeRes.exportedCount == VocabExportFormatter.freeExportLimit)
        #expect(freeRes.totalCount == 25)
        #expect(freeRes.wasTruncatedForFree == true)
        #expect(freeRes.content.contains("#separator:tab"))
        #expect(freeRes.content.contains("сло́во0\t"))
        // Tabs and newlines inside context must be flattened
        #expect(!freeRes.content.contains("Это\tпример"))

        let proRes = VocabExportFormatter.buildAnkiTSV(items: items, isPro: true)
        #expect(proRes.exportedCount == 25)
        #expect(proRes.wasTruncatedForFree == false)
        #expect(proRes.content.contains("сло́во24"))
    }

    @Test func csvEscapesQuotesCommasAndIncludesBOM() {
        let items = makeItems(count: 2)
        let res = VocabExportFormatter.buildCSV(items: items, isPro: true)
        #expect(res.content.hasPrefix("\u{FEFF}Russian,Stressed,Lemma,Chinese,Kind,Context,ReviewStreak"))
        #expect(res.content.contains("\"词, \"\"核心\"\"含义\""))
        #expect(res.exportedCount == 2)
        #expect(res.wasTruncatedForFree == false)
    }

    @Test func csvNeutralizesSpreadsheetFormulaInjection() {
        let items = [
            StudyItem(
                id: "word:formula",
                kind: .word,
                russianText: "=CMD|' /C calc'!A0",
                stressedText: "+7 (495) 123-45-67",
                lemma: "  -ий",
                chineseMeaning: "@danger, \"quoted\"",
                contextSentence: "=SUM(A1:A2)"
            )
        ]
        let res = VocabExportFormatter.buildCSV(items: items, isPro: true)
        let rows = res.content.split(separator: "\r\n", omittingEmptySubsequences: true)
        #expect(rows.count == 2)
        let dataRow = String(rows[1])
        #expect(dataRow.hasPrefix("'=CMD|' /C calc'!A0,'+7 (495) 123-45-67,'  -ий,\"'@danger, \"\"quoted\"\"\""))
        #expect(dataRow.contains(",'=SUM(A1:A2),"))
    }

    @Test func translationDiagnosticRecognizesUserQuotaExceeded() {
        let diag = TranslationDiagnostic.classify(httpStatus: 429, serverErrorCode: "user_quota_exceeded")
        #expect(diag.category == .quota)
        #expect(diag.serviceError == .quota)
        #expect(diag.isUserQuotaExceeded == true)
        #expect(diag.label(ru: false).contains("Pro"))
    }
}
