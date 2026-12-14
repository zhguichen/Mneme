import Foundation

/// 一次学习启动时取得的卡片内容；学习界面显式保存编辑后会同步替换会话内同标识的快照。
struct ReviewCardSnapshot: Identifiable, Hashable {
    let id: UUID
    let question: String
    let answer: String
    let deckName: String
    var isFavorite: Bool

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
    private var cards: [ReviewCardSnapshot]
    private var retryIndices: [Int] = []
    private var position = 0

    init(cards: [ReviewCardSnapshot], shuffle: Bool = true) {
        self.cards = shuffle ? cards.shuffled() : cards
    }

    var originalCardCount: Int { cards.count }
    var isComplete: Bool { position == cards.count + retryIndices.count }
    var canReturnToPreviousCard: Bool { position > 0 }

    var currentItem: ReviewItem? {
        guard !isComplete else { return nil }
        if position < cards.count {
            return ReviewItem(card: cards[position], attempts: 0)
        }
        let index = retryIndices[position - cards.count]
        return ReviewItem(card: cards[index], attempts: 1)
    }

    var progressText: String {
        "\(min(position + 1, cards.count)) / \(cards.count)"
    }

    mutating func markRemembered() -> UUID? {
        advance(forgotten: false)
    }

    mutating func markForgotten() -> UUID? {
        advance(forgotten: true)
    }

    private mutating func advance(forgotten: Bool) -> UUID? {
        guard let item = currentItem else { return nil }
        if forgotten && item.attempts == 0 {
            retryIndices.append(position)
        }
        position += 1
        return item.card.id
    }

    mutating func updateCard(_ card: ReviewCardSnapshot) {
        cards.updateCard(card)
    }

    mutating func updateFavorite(for cardID: UUID, isFavorite: Bool) {
        cards.updateFavorite(for: cardID, isFavorite: isFavorite)
    }

    @discardableResult
    mutating func returnToPreviousCard() -> Bool {
        guard canReturnToPreviousCard else { return false }
        position -= 1
        // 回到首轮时撤销该次评价，重答后再决定是否加入重试。
        if retryIndices.last == position {
            retryIndices.removeLast()
        }
        return true
    }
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
        cards.updateCard(card)
    }

    mutating func updateFavorite(for cardID: UUID, isFavorite: Bool) {
        cards.updateFavorite(for: cardID, isFavorite: isFavorite)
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

private extension Array where Element == ReviewCardSnapshot {
    mutating func updateCard(_ card: ReviewCardSnapshot) {
        if let index = firstIndex(where: { $0.id == card.id }) {
            self[index] = card
        }
    }

    mutating func updateFavorite(for cardID: UUID, isFavorite: Bool) {
        if let index = firstIndex(where: { $0.id == cardID }) {
            self[index].isFavorite = isFavorite
        }
    }
}
