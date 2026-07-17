import XCTest
@testable import Mneme

final class ReviewSessionTests: XCTestCase {
    func testFirstForgottenCardReturnsAfterRemainingCards() {
        let first = snapshot(question: "第一张")
        let second = snapshot(question: "第二张")
        let third = snapshot(question: "第三张")
        var session = ReviewSession(cards: [first, second, third], shuffle: false)

        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.markForgotten(), .forgottenAndScheduledForRetry(cardID: first.id))
        XCTAssertEqual(session.currentItem?.card.id, second.id)

        XCTAssertEqual(session.markRemembered(), .remembered(cardID: second.id, wasRetry: false))
        XCTAssertEqual(session.currentItem?.card.id, third.id)

        XCTAssertEqual(session.markRemembered(), .remembered(cardID: third.id, wasRetry: false))
        XCTAssertEqual(session.currentItem?.card.id, first.id)
        XCTAssertEqual(session.currentItem?.attempts, 1)
    }

    func testSecondForgottenAttemptFinishesAsStillLearning() {
        let card = snapshot(question: "需要巩固")
        var session = ReviewSession(cards: [card], shuffle: false)

        XCTAssertEqual(session.markForgotten(), .forgottenAndScheduledForRetry(cardID: card.id))
        XCTAssertFalse(session.isComplete)

        XCTAssertEqual(session.markForgotten(), .stillLearning(cardID: card.id))
        XCTAssertTrue(session.isComplete)
        XCTAssertEqual(session.stillLearning, 1)
        XCTAssertEqual(session.stillLearningCardIDs, [card.id])
    }

    func testRememberingOnRetryIsCountedSeparately() {
        let card = snapshot(question: "需要巩固")
        var session = ReviewSession(cards: [card], shuffle: false)

        _ = session.markForgotten()
        XCTAssertEqual(session.markRemembered(), .remembered(cardID: card.id, wasRetry: true))

        XCTAssertTrue(session.isComplete)
        XCTAssertEqual(session.rememberedOnFirstAttempt, 0)
        XCTAssertEqual(session.rememberedAfterRetry, 1)
        XCTAssertEqual(session.stillLearning, 0)
    }

    private func snapshot(question: String) -> ReviewCardSnapshot {
        ReviewCardSnapshot(cardID: UUID(), question: question, answer: "答案")
    }
}
