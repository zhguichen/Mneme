import XCTest
@testable import Mneme

final class MemoryCardTests: XCTestCase {
    func testMovingCardKeepsItsReviewHistoryAndModificationDate() {
        let originalDate = Date(timeIntervalSinceReferenceDate: 123)
        let sourceDeck = Deck(name: "来源", now: originalDate)
        let destinationDeck = Deck(name: "目标", now: originalDate)
        let card = MemoryCard(
            question: "问题",
            answer: "答案",
            deck: sourceDeck,
            now: originalDate
        )
        card.reviewCount = 3
        card.rememberedCount = 2
        card.forgottenCount = 1
        card.lastReviewedAt = Date(timeIntervalSinceReferenceDate: 456)
        card.lastReviewResult = .forgotten

        card.deck = destinationDeck

        XCTAssertEqual(card.deck.id, destinationDeck.id)
        XCTAssertEqual(card.updatedAt, originalDate)
        XCTAssertEqual(card.reviewCount, 3)
        XCTAssertEqual(card.rememberedCount, 2)
        XCTAssertEqual(card.forgottenCount, 1)
        XCTAssertEqual(card.lastReviewedAt, Date(timeIntervalSinceReferenceDate: 456))
        XCTAssertEqual(card.lastReviewResult, .forgotten)
    }
}
