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

    func testCardSortOptionOrdersByUpdatedAtDescending() {
        let deck = Deck(name: "默认")
        let older = MemoryCard(
            question: "B",
            answer: "答案",
            deck: deck,
            now: Date(timeIntervalSinceReferenceDate: 1)
        )
        let newer = MemoryCard(
            question: "A",
            answer: "答案",
            deck: deck,
            now: Date(timeIntervalSinceReferenceDate: 2)
        )

        let sorted = CardSortOption.updatedAt.sorted([older, newer])

        XCTAssertEqual(sorted.map(\.question), ["A", "B"])
    }

    func testSettingFavoriteTracksItsOwnUpdateDate() {
        let originalDate = Date(timeIntervalSinceReferenceDate: 123)
        let deck = Deck(name: "默认", now: originalDate)
        let card = MemoryCard(question: "问题", answer: "答案", deck: deck, now: originalDate)
        let favoritedAt = Date(timeIntervalSinceReferenceDate: 456)

        card.setFavorite(true, now: favoritedAt)

        XCTAssertTrue(card.isFavorite)
        XCTAssertEqual(card.favoriteUpdatedAt, favoritedAt)
        XCTAssertEqual(card.updatedAt, originalDate)
    }

    func testCardSortOptionOrdersByNameAscending() {
        let deck = Deck(name: "默认")
        let first = MemoryCard(question: "Alpha", answer: "答案", deck: deck)
        let second = MemoryCard(question: "Beta", answer: "答案", deck: deck)

        let sorted = CardSortOption.name.sorted([second, first])

        XCTAssertEqual(sorted.map(\.question), ["Alpha", "Beta"])
    }
}
