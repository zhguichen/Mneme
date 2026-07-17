import SwiftData
import XCTest
@testable import Mneme

@MainActor
final class CardBatchImportTests: XCTestCase {
    func testDecodingAcceptsVersionedQuestionAnswerJSON() throws {
        let data = Data(
            """
            {
              "formatVersion": 1,
              "cards": [
                {"question": "问题一", "answer": "答案一"},
                {"question": "问题二", "answer": "答案二"}
              ]
            }
            """.utf8
        )

        let batch = try CardBatchImport.decoded(from: data)

        XCTAssertEqual(batch.formatVersion, 1)
        XCTAssertEqual(batch.cards.count, 2)
        XCTAssertEqual(batch.cards[0].question, "问题一")
        XCTAssertEqual(batch.cards[1].answer, "答案二")
    }

    func testDecodingRejectsBlankContentWithPosition() throws {
        let data = Data(
            """
            {
              "formatVersion": 1,
              "cards": [
                {"question": "有效问题", "answer": "有效答案"},
                {"question": "  ", "answer": "答案"}
              ]
            }
            """.utf8
        )

        XCTAssertThrowsError(try CardBatchImport.decoded(from: data)) { error in
            XCTAssertEqual(error as? CardBatchImportError, .emptyQuestion(2))
        }
    }

    func testDecodingRejectsUnsupportedVersion() throws {
        let data = Data(
            """
            {
              "formatVersion": 2,
              "cards": [
                {"question": "问题", "answer": "答案"}
              ]
            }
            """.utf8
        )

        XCTAssertThrowsError(try CardBatchImport.decoded(from: data)) { error in
            XCTAssertEqual(error as? CardBatchImportError, .unsupportedVersion(2))
        }
    }

    func testDecodingRejectsEmptyCardList() throws {
        let data = Data(
            """
            {
              "formatVersion": 1,
              "cards": []
            }
            """.utf8
        )

        XCTAssertThrowsError(try CardBatchImport.decoded(from: data)) { error in
            XCTAssertEqual(error as? CardBatchImportError, .emptyBatch)
        }
    }

    func testDecodingRejectsBlankAnswerWithPosition() throws {
        let data = Data(
            """
            {
              "formatVersion": 1,
              "cards": [
                {"question": "问题", "answer": "\\n"}
              ]
            }
            """.utf8
        )

        XCTAssertThrowsError(try CardBatchImport.decoded(from: data)) { error in
            XCTAssertEqual(error as? CardBatchImportError, .emptyAnswer(1))
        }
    }

    func testApplyCreatesNewCardsInSelectedDeck() throws {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Deck.self,
            MemoryCard.self,
            configurations: configuration
        )
        let context = ModelContext(container)
        let deck = Deck(name: "目标卡组", now: Date(timeIntervalSinceReferenceDate: 10))
        context.insert(deck)
        try context.save()

        let data = Data(
            """
            {
              "formatVersion": 1,
              "cards": [
                {"question": "问题一", "answer": "答案一"},
                {"question": "问题二", "answer": "答案二"}
              ]
            }
            """.utf8
        )
        let batch = try CardBatchImport.decoded(from: data)
        let importDate = Date(timeIntervalSinceReferenceDate: 20)

        let count = try CardBatchImportService.apply(
            batch,
            to: deck,
            in: context,
            now: importDate
        )
        let cards = try context.fetch(FetchDescriptor<MemoryCard>())

        XCTAssertEqual(count, 2)
        XCTAssertEqual(Set(cards.map(\.question)), ["问题一", "问题二"])
        XCTAssertTrue(cards.allSatisfy { $0.deck.id == deck.id })
        XCTAssertTrue(cards.allSatisfy { $0.createdAt == importDate })
        XCTAssertTrue(cards.allSatisfy { $0.updatedAt == importDate })
        XCTAssertTrue(cards.allSatisfy { $0.placementUpdatedAt == importDate })
        XCTAssertTrue(cards.allSatisfy { $0.lastReviewedAt == nil })
        XCTAssertEqual(Set(cards.map(\.id)).count, 2)
    }
}
