import SwiftData
import XCTest
@testable import Mneme

final class PersistenceTests: XCTestCase {
    func testFailedSaveDiscardsPendingInsert() throws {
        let directory = try FileManager.default.url(
            for: .itemReplacementDirectory,
            in: .userDomainMask,
            appropriateFor: FileManager.default.temporaryDirectory,
            create: true
        )
        let url = directory.appending(path: "Library.store")
        try autoreleasepool {
            _ = try ModelContainer(for: Deck.self, MemoryCard.self, configurations: ModelConfiguration(url: url))
        }
        let configuration = ModelConfiguration(url: url, allowsSave: false)
        let container = try ModelContainer(for: Deck.self, MemoryCard.self, configurations: configuration)
        let context = ModelContext(container)
        context.insert(Deck(name: "保存失败"))

        XCTAssertThrowsError(try context.saveOrRollback())
        XCTAssertFalse(context.hasChanges)
        XCTAssertTrue(context.insertedModelsArray.isEmpty)
        XCTAssertTrue(try ModelContext(container).fetch(FetchDescriptor<Deck>()).isEmpty)
    }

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
