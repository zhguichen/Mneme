import XCTest
@testable import Mneme

final class DeckTests: XCTestCase {
    func testNewDeckStartsWithoutCards() {
        let deck = Deck(name: "英语")

        XCTAssertEqual(deck.name, "英语")
        XCTAssertTrue(deck.cards.isEmpty)
        XCTAssertFalse(deck.isSystemDeck)
    }
}
