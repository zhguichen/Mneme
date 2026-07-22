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
    var isFavorite: Bool = false
    var favoriteUpdatedAt: Date?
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
        favoriteUpdatedAt = nil
        self.deck = deck
    }

    func move(to deck: Deck, now: Date = .now) {
        self.deck = deck
        placementUpdatedAt = now
    }

    func setFavorite(_ isFavorite: Bool, now: Date = .now) {
        guard self.isFavorite != isFavorite else {
            return
        }
        self.isFavorite = isFavorite
        favoriteUpdatedAt = now
    }
}
