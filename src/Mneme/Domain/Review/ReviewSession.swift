import Foundation

/// 一次复习启动时冻结的卡片内容。
/// 复习期间即使原卡片被编辑，本次会话仍保持开始时的题面与答案。
struct ReviewCardSnapshot: Identifiable, Hashable {
    let id: UUID
    let question: String
    let answer: String

    init(cardID: UUID, question: String, answer: String) {
        id = cardID
        self.question = question
        self.answer = answer
    }
}

enum ReviewEvaluation: Equatable {
    case remembered(cardID: UUID, wasRetry: Bool)
    case forgottenAndScheduledForRetry(cardID: UUID)
    case stillLearning(cardID: UUID)
}

struct ReviewSession {
    let sourceDeckID: UUID?
    let originalCardCount: Int

    private(set) var queue: [ReviewItem]
    private(set) var rememberedOnFirstAttempt: Int
    private(set) var rememberedAfterRetry: Int
    private(set) var stillLearning: Int
    private(set) var stillLearningCardIDs: [UUID]
    private(set) var firstPassReviewedCount: Int

    init(
        cards: [ReviewCardSnapshot],
        sourceDeckID: UUID? = nil,
        shuffle: Bool = true
    ) {
        self.sourceDeckID = sourceDeckID
        originalCardCount = cards.count
        queue = cards.map { ReviewItem(card: $0, attempts: 0) }
        if shuffle {
            queue.shuffle()
        }
        rememberedOnFirstAttempt = 0
        rememberedAfterRetry = 0
        stillLearning = 0
        stillLearningCardIDs = []
        firstPassReviewedCount = 0
    }

    var currentItem: ReviewItem? {
        queue.first
    }

    var isComplete: Bool {
        queue.isEmpty
    }

    /// 本轮主进度只统计每张卡片的第一次出现，重复巩固不改变总张数。
    var progressText: String {
        let currentPosition = min(firstPassReviewedCount + 1, originalCardCount)
        return "\(currentPosition) / \(originalCardCount)"
    }

    mutating func markRemembered() -> ReviewEvaluation? {
        guard let item = dequeueCurrentItem() else {
            return nil
        }

        if item.attempts == 0 {
            rememberedOnFirstAttempt += 1
            return .remembered(cardID: item.card.id, wasRetry: false)
        }

        rememberedAfterRetry += 1
        return .remembered(cardID: item.card.id, wasRetry: true)
    }

    mutating func markForgotten() -> ReviewEvaluation? {
        guard let item = dequeueCurrentItem() else {
            return nil
        }

        guard item.attempts == 0 else {
            stillLearning += 1
            stillLearningCardIDs.append(item.card.id)
            return .stillLearning(cardID: item.card.id)
        }

        queue.append(ReviewItem(card: item.card, attempts: 1))
        return .forgottenAndScheduledForRetry(cardID: item.card.id)
    }

    private mutating func dequeueCurrentItem() -> ReviewItem? {
        guard !queue.isEmpty else {
            return nil
        }

        let item = queue.removeFirst()
        if item.attempts == 0 {
            firstPassReviewedCount += 1
        }
        return item
    }
}

struct ReviewItem: Identifiable, Hashable {
    let card: ReviewCardSnapshot
    let attempts: Int

    var id: UUID {
        card.id
    }
}
