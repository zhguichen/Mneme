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
    let cards: [ReviewCardSnapshot]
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
