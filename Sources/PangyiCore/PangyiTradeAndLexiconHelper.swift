import Foundation

/// Pure Swift offline helper for Russian false-friend alerts, Incoterms 2020,
/// customs checklists, and Russian 6-digit postal validation (mirrors backend R2 engines).
public enum PangyiTradeAndLexiconHelper {
    public struct FalseFriend: Equatable, Sendable {
        public let ru: String
        public let wrongZh: String
        public let rightZh: String
        public let note: String
    }

    public struct IncotermInfo: Equatable, Sendable {
        public let code: String
        public let sellerRiskEnd: String
        public let buyerHandlesExport: Bool
        public let freightBy: String
        public let insuranceBy: String
    }

    public static let falseFriends: [FalseFriend] = [
        FalseFriend(ru: "магази\u{0301}н", wrongZh: "杂志", rightZh: "商店", note: "英语 magazine 在俄语是 журна\u{0301}л"),
        FalseFriend(ru: "фами\u{0301}лия", wrongZh: "家庭", rightZh: "姓氏", note: "家庭是 семья\u{0301}"),
        FalseFriend(ru: "бискви\u{0301}т", wrongZh: "饼干", rightZh: "海绵蛋糕", note: "硬饼干是 пече\u{0301}нье"),
        FalseFriend(ru: "арти\u{0301}ст", wrongZh: "艺术家/画家", rightZh: "演员/艺人", note: "画家是 худо\u{0301}жник"),
        FalseFriend(ru: "бато\u{0301}н", wrongZh: "棍子", rightZh: "长条白面包", note: "面包店常用词"),
        FalseFriend(ru: "кабине\u{0301}т", wrongZh: "橱柜", rightZh: "办公室/诊室/书房", note: "橱柜是 шкаф"),
        FalseFriend(ru: "проду\u{0301}кты", wrongZh: "工业产品", rightZh: "食品/副食品", note: "工业产品是 проду\u{0301}кция"),
        FalseFriend(ru: "интеллиге\u{0301}нт", wrongZh: "聪明人", rightZh: "知识分子", note: "侧重文化与社会属性"),
    ]

    public static func lookupFalseFriend(_ query: String) -> FalseFriend? {
        let key = normalizeRu(query)
        return falseFriends.first { normalizeRu($0.ru) == key }
    }

    public static func lookupIncoterm(_ code: String) -> IncotermInfo? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "EXW": return IncotermInfo(code: "EXW", sellerRiskEnd: "卖方工厂交货", buyerHandlesExport: true, freightBy: "buyer", insuranceBy: "buyer")
        case "FCA": return IncotermInfo(code: "FCA", sellerRiskEnd: "交至指定承运人", buyerHandlesExport: false, freightBy: "buyer", insuranceBy: "buyer")
        case "FOB": return IncotermInfo(code: "FOB", sellerRiskEnd: "起运港装船越过船舷", buyerHandlesExport: false, freightBy: "buyer", insuranceBy: "buyer")
        case "CIF": return IncotermInfo(code: "CIF", sellerRiskEnd: "起运港装船完成", buyerHandlesExport: false, freightBy: "seller", insuranceBy: "seller")
        case "DAP": return IncotermInfo(code: "DAP", sellerRiskEnd: "目的港/地指定地点卸载前", buyerHandlesExport: false, freightBy: "seller", insuranceBy: "optional_seller")
        case "DDP": return IncotermInfo(code: "DDP", sellerRiskEnd: "目的国完税交货", buyerHandlesExport: false, freightBy: "seller", insuranceBy: "optional_seller")
        default: return nil
        }
    }

    public static func customsChecklist(incoterm: String) -> [String] {
        let term = incoterm.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        var docs = ["商业发票 (Commercial Invoice)", "装箱单 (Packing List)", "合同 (Contract)"]
        if ["CIF", "FOB", "CFR"].contains(term) { docs.append("海运提单 (Bill of Lading)") }
        if term == "CIF" { docs.append("货运保险单 (Insurance Policy)") }
        if term == "DDP" { docs.append("目的国完税清关凭证 (Import Duty Receipt)") }
        return docs
    }

    public static func isValidRussianPostalCode(_ code: String) -> Bool {
        let clean = code.trimmingCharacters(in: .whitespacesAndNewlines)
        return clean.count == 6 && clean.allSatisfy { $0.isASCII && $0.isNumber }
    }

    private static func normalizeRu(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "\u{0301}", with: "")
            .replacingOccurrences(of: "ё", with: "е")
    }
}
