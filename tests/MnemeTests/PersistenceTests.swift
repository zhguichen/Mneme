import SwiftData
import XCTest
@testable import Mneme

final class PersistenceTests: XCTestCase {
    func testInMemoryContainerPersistsDeckAndCard() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Deck.self,
            MemoryCard.self,
            configurations: configuration
        )
        let context = ModelContext(container)
        let deck = Deck(name: "未分类", isSystemDeck: true)
        let card = MemoryCard(question: "问题", answer: "答案", deck: deck)
        card.setFavorite(true)

        context.insert(deck)
        context.insert(card)
        try context.save()

        let cards = try context.fetch(FetchDescriptor<MemoryCard>())
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.deck.id, deck.id)
        XCTAssertEqual(cards.first?.isFavorite, true)
    }
}
