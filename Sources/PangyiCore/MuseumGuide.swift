import Foundation

public struct MuseumExhibit: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let hallId: String
    public let code: String
    public let titleZh: String
    public let labelRu: String
    public let labelZh: String
    public let era: String

    public init(id: String, hallId: String, code: String, titleZh: String, labelRu: String, labelZh: String, era: String) {
        self.id = id
        self.hallId = hallId
        self.code = code
        self.titleZh = titleZh
        self.labelRu = labelRu
        self.labelZh = labelZh
        self.era = era
    }
}

public struct MuseumHall: Codable, Equatable, Sendable, Identifiable {
    public let id: String
    public let order: Int
    public let titleZh: String
    public let titleRu: String
    public let summaryZh: String
    public let summaryRu: String
    public let exhibits: [MuseumExhibit]

    public init(
        id: String,
        order: Int,
        titleZh: String,
        titleRu: String,
        summaryZh: String,
        summaryRu: String,
        exhibits: [MuseumExhibit]
    ) {
        self.id = id
        self.order = order
        self.titleZh = titleZh
        self.titleRu = titleRu
        self.summaryZh = summaryZh
        self.summaryRu = summaryRu
        self.exhibits = exhibits
    }
}

public struct MuseumExhibition: Codable, Equatable, Sendable {
    public let version: Int
    public let exhibitionId: String
    public let titleZh: String
    public let titleRu: String
    public let halls: [MuseumHall]

    public static let defaultOfflineExhibition = MuseumExhibition(
        version: 1,
        exhibitionId: "exhibition-northern-collection",
        titleZh: "极地艺术与器物 · 三厅离线导览",
        titleRu: "Се́верная колле́кция · Офла́йн-гид (3 за́ла)",
        halls: [
            MuseumHall(
                id: "hall-1",
                order: 1,
                titleZh: "第一厅 · 古代陶器",
                titleRu: "Зал 1 · Дре́вняя кера́мика",
                summaryZh: "展示北方河谷出土的实用陶罐与彩绘器皿。",
                summaryRu: "Бытова́я и расписна́я кера́мика се́верных речны́х доли́н.",
                exhibits: [
                    MuseumExhibit(
                        id: "ex-1-1",
                        hallId: "hall-1",
                        code: "H1-01",
                        titleZh: "双耳彩绘陶壶",
                        labelRu: "Гли́няный кувши́н с дву́мя ру́чками и геометри́ческим орна́ментом (XII век).",
                        labelZh: "十二世纪带几何纹样的双耳陶壶。",
                        era: "XII век"
                    ),
                    MuseumExhibit(
                        id: "ex-1-2",
                        hallId: "hall-1",
                        code: "H1-02",
                        titleZh: "冬夜陶油灯",
                        labelRu: "Керами́ческая ма́сляная ла́мпа для до́лгих зи́мних вечеро́в.",
                        labelZh: "漫长冬夜使用的陶瓷油灯。",
                        era: "XIII век"
                    )
                ]
            ),
            MuseumHall(
                id: "hall-2",
                order: 2,
                titleZh: "第二厅 · 冬日油画",
                titleRu: "Зал 2 · Зи́мняя жи́вопись",
                summaryZh: "集中呈现冰河、雪松与北方港口题材的布面油画。",
                summaryRu: "Пейза́жи се́верных рек, засне́женных лесо́в и зи́мних порто́в.",
                exhibits: [
                    MuseumExhibit(
                        id: "ex-2-1",
                        hallId: "hall-2",
                        code: "H2-01",
                        titleZh: "冰封河岸的晨雾",
                        labelRu: "У́тренний тума́н над замёрзшим бе́регом ре́ки. Холст, ма́сло.",
                        labelZh: "冰封河岸上的晨雾，布面油画。",
                        era: "1894 г."
                    ),
                    MuseumExhibit(
                        id: "ex-2-2",
                        hallId: "hall-2",
                        code: "H2-02",
                        titleZh: "雪夜灯塔",
                        labelRu: "Свет маяка́ сквозь янва́рскую мете́ль на Бе́лом мо́ре.",
                        labelZh: "白海一月暴雪中的灯塔微光。",
                        era: "1908 г."
                    )
                ]
            ),
            MuseumHall(
                id: "hall-3",
                order: 3,
                titleZh: "第三厅 · 传统乐器",
                titleRu: "Зал 3 · Музыка́льные инструме́нты",
                summaryZh: "收录巴拉莱卡琴、古斯里琴与冬日民谣手稿。",
                summaryRu: "Балала́йки, гу́сли и рукопи́сные но́ты наро́дных пе́сен.",
                exhibits: [
                    MuseumExhibit(
                        id: "ex-3-1",
                        hallId: "hall-3",
                        code: "H3-01",
                        titleZh: "枫木三角巴拉莱卡琴",
                        labelRu: "Конце́ртная балала́йка из клёна с инкруста́цией перламу́тром.",
                        labelZh: "镶嵌珍珠母的枫木音乐会巴拉莱卡琴。",
                        era: "1912 г."
                    ),
                    MuseumExhibit(
                        id: "ex-3-2",
                        hallId: "hall-3",
                        code: "H3-02",
                        titleZh: "十二弦翼形古斯里琴",
                        labelRu: "Двена́дцатиструнные крылови́дные гу́сли се́верной рабо́ты.",
                        labelZh: "北方工匠制作的十二弦翼形古斯里琴。",
                        era: "1886 г."
                    )
                ]
            )
        ]
    )
}

public struct MuseumFavoriteViewItem: Equatable, Sendable, Identifiable {
    public var id: String { exhibit.id }
    public let exhibit: MuseumExhibit
    public let hallTitleZh: String
    public let hallTitleRu: String
    public let isHallClosed: Bool
    public let favoriteOrder: Int
}

public struct MuseumGuideSnapshot: Codable, Equatable, Sendable {
    public var favoriteExhibitIDs: [String]
    public var closedHallIDs: Set<String>
    public var currentHallID: String

    public init(
        favoriteExhibitIDs: [String] = [],
        closedHallIDs: Set<String> = [],
        currentHallID: String = "hall-1"
    ) {
        self.favoriteExhibitIDs = favoriteExhibitIDs
        self.closedHallIDs = closedHallIDs
        self.currentHallID = currentHallID
    }
}

public final class MuseumGuideStore {
    public static let storageKey = "pangyi.museum.guide.v1"

    public let exhibition: MuseumExhibition
    private let defaults: UserDefaults
    private let key: String
    public private(set) var snapshot: MuseumGuideSnapshot

    public init(
        exhibition: MuseumExhibition = .defaultOfflineExhibition,
        defaults: UserDefaults = .standard,
        storageKey: String = MuseumGuideStore.storageKey
    ) {
        self.exhibition = exhibition
        self.defaults = defaults
        self.key = storageKey
        if let data = defaults.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode(MuseumGuideSnapshot.self, from: data) {
            self.snapshot = decoded
        } else {
            let firstHallID = exhibition.halls.sorted(by: { $0.order < $1.order }).first?.id ?? "hall-1"
            self.snapshot = MuseumGuideSnapshot(currentHallID: firstHallID)
        }
        ensureCurrentHallIsOpen()
    }

    public var orderedHalls: [MuseumHall] {
        exhibition.halls.sorted { $0.order < $1.order }
    }

    public var activeTourHalls: [MuseumHall] {
        orderedHalls.filter { !snapshot.closedHallIDs.contains($0.id) }
    }

    public var currentHall: MuseumHall? {
        activeTourHalls.first(where: { $0.id == snapshot.currentHallID }) ?? activeTourHalls.first
    }

    public func isHallClosed(_ hallID: String) -> Bool {
        snapshot.closedHallIDs.contains(hallID)
    }

    public func isFavorited(_ exhibitID: String) -> Bool {
        snapshot.favoriteExhibitIDs.contains(exhibitID)
    }

    public func toggleFavorite(_ exhibitID: String) {
        if let idx = snapshot.favoriteExhibitIDs.firstIndex(of: exhibitID) {
            snapshot.favoriteExhibitIDs.remove(at: idx)
        } else {
            snapshot.favoriteExhibitIDs.append(exhibitID)
        }
        persist()
    }

    public func setHallClosed(_ hallID: String, closed: Bool) {
        if closed {
            snapshot.closedHallIDs.insert(hallID)
        } else {
            snapshot.closedHallIDs.remove(hallID)
        }
        ensureCurrentHallIsOpen()
        persist()
    }

    public func selectHall(_ hallID: String) {
        guard !snapshot.closedHallIDs.contains(hallID),
              orderedHalls.contains(where: { $0.id == hallID }) else { return }
        snapshot.currentHallID = hallID
        persist()
    }

    /// Advances to the next open hall in tour order, automatically skipping any closed hall (e.g., Hall 1 -> Hall 3 when Hall 2 is closed).
    @discardableResult
    public func advanceToNextOpenHall() -> MuseumHall? {
        let open = activeTourHalls
        guard !open.isEmpty else { return nil }
        if let idx = open.firstIndex(where: { $0.id == snapshot.currentHallID }) {
            let next = open[(idx + 1) % open.count]
            snapshot.currentHallID = next.id
            persist()
            return next
        }
        let first = open[0]
        snapshot.currentHallID = first.id
        persist()
        return first
    }

    /// Returns all favorited exhibits in exact chronological favorite order, including exhibits from closed halls,
    /// preserving each exhibit's Russian label and originating hall title.
    public var orderedFavoriteEntries: [MuseumFavoriteViewItem] {
        let hallByID = Dictionary(uniqueKeysWithValues: exhibition.halls.map { ($0.id, $0) })
        let exhibitByID = Dictionary(uniqueKeysWithValues: exhibition.halls.flatMap(\.exhibits).map { ($0.id, $0) })
        return snapshot.favoriteExhibitIDs.enumerated().compactMap { offset, exhibitID in
            guard let exhibit = exhibitByID[exhibitID],
                  let hall = hallByID[exhibit.hallId] else { return nil }
            return MuseumFavoriteViewItem(
                exhibit: exhibit,
                hallTitleZh: hall.titleZh,
                hallTitleRu: hall.titleRu,
                isHallClosed: snapshot.closedHallIDs.contains(hall.id),
                favoriteOrder: offset + 1
            )
        }
    }

    private func ensureCurrentHallIsOpen() {
        if snapshot.closedHallIDs.contains(snapshot.currentHallID),
           let fallback = activeTourHalls.first {
            snapshot.currentHallID = fallback.id
        }
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: key)
        }
    }
}
