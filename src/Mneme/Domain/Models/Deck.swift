import Foundation
import SwiftData

@Model
final class Deck {
    var id: UUID
    var name: String
    var createdAt: Date
    var updatedAt: Date
    var sortOrder: Int
    var isSystemDeck: Bool

    @Relationship(deleteRule: .nullify, inverse: \MemoryCard.deck)
    var cards: [MemoryCard]

    init(
        name: String,
        sortOrder: Int = 0,
        isSystemDeck: Bool = false,
        now: Date = .now
    ) {
        id = UUID()
        self.name = name
        createdAt = now
        updatedAt = now
        self.sortOrder = sortOrder
        self.isSystemDeck = isSystemDeck
        cards = []
    }
}
