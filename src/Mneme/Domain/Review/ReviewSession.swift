import Foundation

/// 一次学习启动时取得的卡片内容；学习界面显式保存编辑后会同步替换会话内同标识的快照。
struct ReviewCardSnapshot: Identifiable, Hashable {
    let id: UUID
    let question: String
    let answer: String
    let deckName: String
    let isFavorite: Bool

    init(
        cardID: UUID,
        question: String,
        answer: String,
        deckName: String,
        isFavorite: Bool = false
    ) {
        id = cardID
        self.question = question
        self.answer = answer
        self.deckName = deckName
        self.isFavorite = isFavorite
    }
}

enum StudyMode: String, CaseIterable, Equatable, Identifiable {
    case selfReview
    case automaticMemory

    var id: Self { self }

    var title: String {
        switch self {
        case .selfReview:
            return "自主复习"
        case .automaticMemory:
            return "自动记忆"
        }
    }
}

enum StudyOrder: String, CaseIterable, Equatable, Identifiable {
    case shuffled
    case listOrder

    var id: Self { self }

    var title: String {
        switch self {
        case .shuffled:
            return "随机顺序"
        case .listOrder:
            return "列表顺序"
        }
    }
}

struct StudyConfiguration: Equatable {
    static let durationRange = 1...300
    static let defaultQuestionDuration = 10
    static let defaultAnswerDuration = 10

    var mode: StudyMode
    var order: StudyOrder
    var questionDuration: Int
    var answerDuration: Int

    static let defaultValue = StudyConfiguration(
        mode: .selfReview,
        order: .shuffled,
        questionDuration: defaultQuestionDuration,
        answerDuration: defaultAnswerDuration
    )

    var isValid: Bool {
        Self.durationRange.contains(questionDuration) &&
            Self.durationRange.contains(answerDuration)
    }

    func orderedCards(_ cards: [ReviewCardSnapshot]) -> [ReviewCardSnapshot] {
        switch order {
        case .shuffled:
            return cards.shuffled()
        case .listOrder:
            return cards
        }
    }
}

struct ReviewSession {
    let originalCardCount: Int

    private(set) var queue: [ReviewItem]
    private(set) var firstPassReviewedCount: Int
    private var previousStates: [ReviewSessionState]

    init(
        cards: [ReviewCardSnapshot],
        shuffle: Bool = true
    ) {
        originalCardCount = cards.count
        queue = cards.map { ReviewItem(card: $0, attempts: 0) }
        if shuffle {
            queue.shuffle()
        }
        firstPassReviewedCount = 0
        previousStates = []
    }

    var currentItem: ReviewItem? {
        queue.first
    }

    var isComplete: Bool {
        queue.isEmpty
    }

    var canReturnToPreviousCard: Bool {
        !previousStates.isEmpty
    }

    /// 本轮主进度只统计每张卡片的第一次出现，重复巩固不改变总张数。
    var progressText: String {
        let currentPosition = min(firstPassReviewedCount + 1, originalCardCount)
        return "\(currentPosition) / \(originalCardCount)"
    }

    mutating func markRemembered() -> UUID? {
        dequeueCurrentItem()?.card.id
    }

    mutating func markForgotten() -> UUID? {
        guard let item = dequeueCurrentItem() else {
            return nil
        }

        if item.attempts == 0 {
            queue.append(ReviewItem(card: item.card, attempts: 1))
        }
        return item.card.id
    }

    mutating func updateCard(_ card: ReviewCardSnapshot) {
        queue = queue.updating(card)
        previousStates = previousStates.map { state in
            ReviewSessionState(
                queue: state.queue.updating(card),
                firstPassReviewedCount: state.firstPassReviewedCount
            )
        }
    }

    mutating func updateFavorite(for cardID: UUID, isFavorite: Bool) {
        updateCardSnapshot(for: cardID) { card in
            ReviewCardSnapshot(
                cardID: card.id,
                question: card.question,
                answer: card.answer,
                deckName: card.deckName,
                isFavorite: isFavorite
            )
        }
    }

    @discardableResult
    mutating func returnToPreviousCard() -> Bool {
        guard let state = previousStates.popLast() else {
            return false
        }
        queue = state.queue
        firstPassReviewedCount = state.firstPassReviewedCount
        return true
    }

    private mutating func dequeueCurrentItem() -> ReviewItem? {
        guard !queue.isEmpty else {
            return nil
        }

        previousStates.append(
            ReviewSessionState(
                queue: queue,
                firstPassReviewedCount: firstPassReviewedCount
            )
        )
        let item = queue.removeFirst()
        if item.attempts == 0 {
            firstPassReviewedCount += 1
        }
        return item
    }

    private mutating func updateCardSnapshot(
        for cardID: UUID,
        transform: (ReviewCardSnapshot) -> ReviewCardSnapshot
    ) {
        queue = queue.map { item in
            guard item.card.id == cardID else {
                return item
            }
            return ReviewItem(card: transform(item.card), attempts: item.attempts)
        }
        previousStates = previousStates.map { state in
            ReviewSessionState(
                queue: state.queue.map { item in
                    guard item.card.id == cardID else {
                        return item
                    }
                    return ReviewItem(card: transform(item.card), attempts: item.attempts)
                },
                firstPassReviewedCount: state.firstPassReviewedCount
            )
        }
    }
}

private struct ReviewSessionState {
    let queue: [ReviewItem]
    let firstPassReviewedCount: Int
}

enum AutomaticMemoryPhase: Equatable {
    case question
    case answer
}

struct AutomaticMemorySession {
    private(set) var cards: [ReviewCardSnapshot]
    private(set) var currentIndex = 0
    private(set) var phase: AutomaticMemoryPhase = .question

    var currentCard: ReviewCardSnapshot? {
        guard cards.indices.contains(currentIndex) else {
            return nil
        }
        return cards[currentIndex]
    }

    var isComplete: Bool {
        currentIndex >= cards.count
    }

    var canReturnToPreviousCard: Bool {
        currentIndex > 0
    }

    var progressText: String {
        "\(min(currentIndex + 1, cards.count)) / \(cards.count)"
    }

    /// 问题阶段只揭示答案；答案阶段完成当前卡片并前往下一张。
    mutating func advance() -> UUID? {
        guard let currentCard else {
            return nil
        }

        switch phase {
        case .question:
            phase = .answer
            return nil
        case .answer:
            currentIndex += 1
            phase = .question
            return currentCard.id
        }
    }

    mutating func updateCard(_ card: ReviewCardSnapshot) {
        cards = cards.map { existingCard in
            existingCard.id == card.id ? card : existingCard
        }
    }

    mutating func updateFavorite(for cardID: UUID, isFavorite: Bool) {
        cards = cards.map { card in
            guard card.id == cardID else {
                return card
            }
            return ReviewCardSnapshot(
                cardID: card.id,
                question: card.question,
                answer: card.answer,
                deckName: card.deckName,
                isFavorite: isFavorite
            )
        }
    }

    @discardableResult
    mutating func returnToPreviousCard() -> Bool {
        guard currentIndex > 0 else {
            return false
        }
        currentIndex -= 1
        phase = .question
        return true
    }
}

struct ReviewItem: Identifiable, Hashable {
    let card: ReviewCardSnapshot
    let attempts: Int

    var id: UUID {
        card.id
    }
}

private extension [ReviewItem] {
    func updating(_ card: ReviewCardSnapshot) -> [ReviewItem] {
        map { item in
            guard item.card.id == card.id else {
                return item
            }
            return ReviewItem(card: card, attempts: item.attempts)
        }
    }
}
