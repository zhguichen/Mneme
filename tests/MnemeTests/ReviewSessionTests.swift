import XCTest
@testable import Mneme

final class ReviewSessionTests: XCTestCase {
    func testChangingFirstPassDecisionRemovesOnlyItsRetry() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        var session = ReviewSession(cards: [first, second], shuffle: false)
        XCTAssertEqual(session.markForgotten(), first.id)
        XCTAssertEqual(session.markForgotten(), second.id)
        XCTAssertEqual(session.markRemembered(), first.id)
        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertEqual(session.markRemembered(), second.id)
        XCTAssertEqual(session.markForgotten(), first.id)
        XCTAssertTrue(session.isComplete)
    }

    func testFirstForgottenCardReturnsAfterRemainingCards() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        let third = snapshot(question: "第三张")
        var session = ReviewSession(cards: [first, second, third], shuffle: false)

        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.markForgotten(), first.id)
        XCTAssertEqual(session.currentItem?.card.id, second.id)

        XCTAssertEqual(session.markRemembered(), second.id)
        XCTAssertEqual(session.currentItem?.card.id, third.id)

        XCTAssertEqual(session.markRemembered(), third.id)
        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.currentItem?.attempts, 1)
    }

    func testSecondForgottenAttemptFinishesWithoutPersistedResult() {
        let card = snapshot(question: "需要巩固")
        var session = ReviewSession(cards: [card], shuffle: false)

        XCTAssertEqual(session.markForgotten(), card.id)
        XCTAssertFalse(session.isComplete)

        XCTAssertEqual(session.markForgotten(), card.id)
        XCTAssertTrue(session.isComplete)
    }

    func testRememberingOnRetryFinishesTheSession() {
        let card = snapshot(question: "需要巩固")
        var session = ReviewSession(cards: [card], shuffle: false)

        _ = session.markForgotten()
        XCTAssertEqual(session.markRemembered(), card.id)

        XCTAssertTrue(session.isComplete)
    }

    func testSelfReviewCanReturnToPreviousRememberedCard() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        var session = ReviewSession(cards: [first, second], shuffle: false)

        XCTAssertFalse(session.canReturnToPreviousCard)
        XCTAssertEqual(session.markRemembered(), first.id)
        XCTAssertEqual(session.currentItem?.card.id, second.id)
        XCTAssertEqual(session.progressText, "2 / 2")

        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.progressText, "1 / 2")
        XCTAssertFalse(session.canReturnToPreviousCard)
    }

    func testSelfReviewReturningFromForgottenCardRestoresRetryQueue() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        var session = ReviewSession(cards: [first, second], shuffle: false)

        XCTAssertEqual(session.markForgotten(), first.id)
        XCTAssertEqual(session.currentItem?.card.id, second.id)
        XCTAssertTrue(session.returnToPreviousCard())

        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.markForgotten(), first.id)
        XCTAssertEqual(session.markRemembered(), second.id)
        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.currentItem?.attempts, 1)
    }

    func testSelfReviewUpdatesEditedCardInCurrentAndPreviousStates() {
        let first = snapshot(question: "旧问题")
        let second = snapshot(question: "第二张")
        var session = ReviewSession(cards: [first, second], shuffle: false)

        XCTAssertEqual(session.markRemembered(), first.id)
        let edited = ReviewCardSnapshot(
            cardID: first.id,
            question: "新问题",
            answer: "新答案",
            deckName: first.deckName
        )
        session.updateCard(edited)

        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertEqual(session.currentItem?.card.question, "新问题")
        XCTAssertEqual(session.currentItem?.card.answer, "新答案")
    }

    func testSelfReviewUpdatesEditedCardInRetryQueue() {
        let card = snapshot(question: "旧问题")
        var session = ReviewSession(cards: [card], shuffle: false)

        XCTAssertEqual(session.markForgotten(), card.id)
        let edited = ReviewCardSnapshot(
            cardID: card.id,
            question: "新问题",
            answer: "新答案",
            deckName: card.deckName
        )
        session.updateCard(edited)

        XCTAssertEqual(session.currentItem?.card, edited)
        XCTAssertEqual(session.currentItem?.attempts, 1)
    }

    func testAutomaticMemoryAdvancesFromQuestionToAnswerThenNextCard() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        var session = AutomaticMemorySession(cards: [first, second])

        XCTAssertEqual(session.phase, .question)
        XCTAssertNil(session.advance())
        XCTAssertEqual(session.phase, .answer)
        XCTAssertEqual(session.currentCard?.id, first.id)

        XCTAssertEqual(session.advance(), first.id)
        XCTAssertEqual(session.phase, .question)
        XCTAssertEqual(session.currentCard?.id, second.id)

        XCTAssertNil(session.advance())
        XCTAssertEqual(session.advance(), second.id)
        XCTAssertTrue(session.isComplete)
    }

    func testAutomaticMemoryCanReturnToPreviousCard() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        var session = AutomaticMemorySession(cards: [first, second])

        XCTAssertFalse(session.canReturnToPreviousCard)
        XCTAssertNil(session.advance())
        XCTAssertEqual(session.advance(), first.id)
        XCTAssertEqual(session.currentCard?.id, second.id)
        XCTAssertTrue(session.canReturnToPreviousCard)

        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertEqual(session.currentCard?.id, first.id)
        XCTAssertEqual(session.phase, .question)
        XCTAssertFalse(session.canReturnToPreviousCard)
    }

    func testAutomaticMemoryCanReturnFromCompletionToLastCard() {
        let card = snapshot(question: "最后一张")
        var session = AutomaticMemorySession(cards: [card])

        XCTAssertNil(session.advance())
        XCTAssertEqual(session.advance(), card.id)
        XCTAssertTrue(session.isComplete)
        XCTAssertTrue(session.canReturnToPreviousCard)

        XCTAssertTrue(session.returnToPreviousCard())
        XCTAssertEqual(session.currentCard?.id, card.id)
        XCTAssertEqual(session.phase, .question)
        XCTAssertFalse(session.isComplete)
    }

    func testAutomaticMemoryUpdatesEditedCard() {
        let card = snapshot(question: "旧问题")
        var session = AutomaticMemorySession(cards: [card])
        let edited = ReviewCardSnapshot(
            cardID: card.id,
            question: "新问题",
            answer: "新答案",
            deckName: card.deckName
        )

        session.updateCard(edited)

        XCTAssertEqual(session.currentCard, edited)
    }

    func testLearningSessionsUpdateFavoriteState() {
        let card = ReviewCardSnapshot(
            cardID: UUID(),
            question: "问题",
            answer: "答案",
            deckName: "收藏卡组",
            isFavorite: false
        )
        var selfReviewSession = ReviewSession(cards: [card], shuffle: false)
        var automaticMemorySession = AutomaticMemorySession(cards: [card])

        selfReviewSession.updateFavorite(for: card.id, isFavorite: true)
        automaticMemorySession.updateFavorite(for: card.id, isFavorite: true)

        XCTAssertEqual(selfReviewSession.currentItem?.card.isFavorite, true)
        XCTAssertEqual(automaticMemorySession.currentCard?.isFavorite, true)
        XCTAssertEqual(selfReviewSession.currentItem?.card.deckName, "收藏卡组")
        XCTAssertEqual(automaticMemorySession.currentCard?.deckName, "收藏卡组")
    }

    func testStudyPreferencesPersistExplicitConfiguration() {
        let suiteName = "MnemeTests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suiteName) else {
            XCTFail("无法创建测试用 UserDefaults。")
            return
        }
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = StudyPreferences(defaults: defaults)
        XCTAssertEqual(preferences.load(), .defaultValue)

        let configuration = StudyConfiguration(
            mode: .automaticMemory,
            order: .listOrder,
            questionDuration: 17,
            answerDuration: 23
        )
        preferences.save(configuration)

        XCTAssertEqual(preferences.load(), configuration)
    }

    private func snapshot(question: String) -> ReviewCardSnapshot {
        ReviewCardSnapshot(cardID: UUID(), question: question, answer: "答案", deckName: "测试卡组")
    }
}
