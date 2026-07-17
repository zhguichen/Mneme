import Foundation
import SwiftData

@Model
final class MemoryCard {
    @Attribute(.unique) var id: UUID
    var question: String
    var answer: String
    var createdAt: Date
    var updatedAt: Date
    var placementUpdatedAt: Date?
    var lastReviewedAt: Date?
    var deck: Deck

    init(
        id: UUID = UUID(),
        question: String,
        answer: String,
        deck: Deck,
        now: Date = .now
    ) {
        self.id = id
        self.question = question
        self.answer = answer
        createdAt = now
        updatedAt = now
        placementUpdatedAt = now
        self.deck = deck
    }

    func move(to deck: Deck, now: Date = .now) {
        self.deck = deck
        placementUpdatedAt = now
    }
}
