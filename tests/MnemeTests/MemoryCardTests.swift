import XCTest
@testable import Mneme

final class MemoryCardTests: XCTestCase {
    func testMovingCardKeepsContentAndReviewDatesButTracksPlacementDate() {
        let originalDate = Date(timeIntervalSinceReferenceDate: 123)
        let sourceDeck = Deck(name: "来源", now: originalDate)
        let destinationDeck = Deck(name: "目标", now: originalDate)
        let card = MemoryCard(
            question: "问题",
            answer: "答案",
            deck: sourceDeck,
            now: originalDate
        )
        card.lastReviewedAt = Date(timeIntervalSinceReferenceDate: 456)

        let movedAt = Date(timeIntervalSinceReferenceDate: 789)
        card.move(to: destinationDeck, now: movedAt)

        XCTAssertEqual(card.deck.id, destinationDeck.id)
        XCTAssertEqual(card.updatedAt, originalDate)
        XCTAssertEqual(card.placementUpdatedAt, movedAt)
        XCTAssertEqual(card.lastReviewedAt, Date(timeIntervalSinceReferenceDate: 456))
    }
}
