import Foundation
import SwiftData

@Model
final class MemoryCard {
    @Attribute(.unique) var id: UUID
    var question: String
    var answer: String
    var createdAt: Date
    var updatedAt: Date
    var lastReviewedAt: Date?
    var lastReviewResultRaw: String?
    var reviewCount: Int
    var rememberedCount: Int
    var forgottenCount: Int
    var deck: Deck

    var lastReviewResult: ReviewResult? {
        get { lastReviewResultRaw.flatMap(ReviewResult.init(rawValue:)) }
        set { lastReviewResultRaw = newValue?.rawValue }
    }

    init(
        question: String,
        answer: String,
        deck: Deck,
        now: Date = .now
    ) {
        id = UUID()
        self.question = question
        self.answer = answer
        createdAt = now
        updatedAt = now
        self.deck = deck
        reviewCount = 0
        rememberedCount = 0
        forgottenCount = 0
    }
}
