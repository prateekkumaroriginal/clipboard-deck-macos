import XCTest
@testable import ClipboardDeck

final class HistoryPolicyTests: XCTestCase {
    func testAddingMovesDuplicateToFrontWithoutLosingPin() {
        let oldDate = Date(timeIntervalSince1970: 1)
        let newDate = Date(timeIntervalSince1970: 2)
        let item = HistoryItem(
            text: "same",
            isPinned: true,
            createdAt: oldDate
        )

        let result = HistoryPolicy.adding("same", to: [item], now: newDate)

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].id, item.id)
        XCTAssertTrue(result[0].isPinned)
        XCTAssertEqual(result[0].createdAt, newDate)
    }

    func testHistoryIsBoundedIncludingPinnedItems() {
        let items = (0..<(HistoryPolicy.limit + 50)).map {
            HistoryItem(
                text: "\($0)",
                isPinned: true,
                createdAt: Date(timeIntervalSince1970: TimeInterval($0))
            )
        }

        let result = HistoryPolicy.prune(items)

        XCTAssertEqual(result.count, HistoryPolicy.limit)
        XCTAssertTrue(result.allSatisfy(\.isPinned))
    }

    func testPinnedItemsSortBeforeRecentItems() {
        let recent = HistoryItem(
            text: "recent",
            createdAt: Date(timeIntervalSince1970: 3)
        )
        let pinned = HistoryItem(
            text: "pinned",
            isPinned: true,
            createdAt: Date(timeIntervalSince1970: 1)
        )

        XCTAssertEqual(
            HistoryPolicy.prune([recent, pinned]).map(\.text),
            ["pinned", "recent"]
        )
    }

    func testBlankAndOversizedTextAreIgnored() {
        XCTAssertTrue(HistoryPolicy.adding("   ", to: []).isEmpty)
        XCTAssertTrue(
            HistoryPolicy.adding(
                String(repeating: "x", count: HistoryPolicy.maximumCharacters + 1),
                to: []
            ).isEmpty
        )
    }
}
