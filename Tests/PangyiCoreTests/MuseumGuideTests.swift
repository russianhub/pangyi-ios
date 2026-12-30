import XCTest
@testable import PangyiCore

final class MuseumGuideTests: XCTestCase {

    func testQ09_15ThreeHallTourSkipsClosedMiddleHallWhilePreservingOrderedFavoritesAcrossRelaunch() throws {
        let suiteName = "pangyi.test.museum.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("Could not create isolated UserDefaults suite")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = MuseumGuideStore(defaults: defaults)
        XCTAssertEqual(store.orderedHalls.map(\.id), ["hall-1", "hall-2", "hall-3"])
        XCTAssertEqual(store.activeTourHalls.map(\.id), ["hall-1", "hall-2", "hall-3"])

        // 1. Favorite exhibits across different halls in a specific chronological order: Hall 2 -> Hall 1 -> Hall 3
        store.toggleFavorite("ex-2-1")
        store.toggleFavorite("ex-1-1")
        store.toggleFavorite("ex-3-1")

        // 2. Close middle hall (Hall 2)
        store.selectHall("hall-1")
        store.setHallClosed("hall-2", closed: true)

        // Tour must skip closed Hall 2 and jump directly from Hall 1 -> Hall 3
        XCTAssertEqual(store.activeTourHalls.map(\.id), ["hall-1", "hall-3"])
        let nextHall = store.advanceToNextOpenHall()
        XCTAssertEqual(nextHall?.id, "hall-3", "Closing Hall 2 must skip Hall 2 in tour order")

        // Favorites must retain exact chronological order AND keep Hall 2 exhibit Russian label + hall name readable
        let favs = store.orderedFavoriteEntries
        XCTAssertEqual(favs.map(\.exhibit.id), ["ex-2-1", "ex-1-1", "ex-3-1"])
        XCTAssertEqual(favs[0].hallTitleZh, "第二厅 · 冬日油画")
        XCTAssertTrue(favs[0].exhibit.labelRu.contains("У́тренний тума́н"))
        XCTAssertTrue(favs[0].isHallClosed)
        XCTAssertFalse(favs[1].isHallClosed)
        XCTAssertFalse(favs[2].isHallClosed)

        // 3. Simulate app relaunch with a fresh MuseumGuideStore backed by the same persisted defaults
        let relaunched = MuseumGuideStore(defaults: defaults)
        XCTAssertTrue(relaunched.isHallClosed("hall-2"))
        XCTAssertEqual(relaunched.activeTourHalls.map(\.id), ["hall-1", "hall-3"])
        XCTAssertEqual(relaunched.currentHall?.id, "hall-3")
        let relaunchedFavs = relaunched.orderedFavoriteEntries
        XCTAssertEqual(relaunchedFavs.map(\.exhibit.id), ["ex-2-1", "ex-1-1", "ex-3-1"])
        XCTAssertEqual(relaunchedFavs[0].hallTitleZh, "第二厅 · 冬日油画")
        XCTAssertEqual(relaunchedFavs[0].exhibit.labelRu, favs[0].exhibit.labelRu)
        XCTAssertTrue(relaunchedFavs[0].isHallClosed)
    }
}
