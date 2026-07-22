import SwiftData
import XCTest
@testable import Mneme

@MainActor
final class ArchiveTests: XCTestCase {
    func testArchiveEncodingRoundTripPreservesRecords() throws {
        let systemDeckID = UUID()
        let cardID = UUID()
        let createdAt = Date(timeIntervalSinceReferenceDate: 100)
        let archive = MnemeArchive(
            exportedAt: Date(timeIntervalSinceReferenceDate: 400),
            decks: [
                .init(
                    id: systemDeckID,
                    name: "未分类",
                    createdAt: createdAt,
                    updatedAt: createdAt,
                    sortOrder: 0,
                    isSystemDeck: true
                )
            ],
            cards: [
                .init(
                    id: cardID,
                    question: "问题",
                    answer: "答案",
                    createdAt: createdAt,
                    updatedAt: createdAt,
                    placementUpdatedAt: createdAt,
                    lastReviewedAt: nil,
                    isFavorite: true,
                    favoriteUpdatedAt: Date(timeIntervalSinceReferenceDate: 200),
                    deckID: systemDeckID
                )
            ]
        )

        let decoded = try MnemeArchive.decoded(from: archive.encoded())

        XCTAssertEqual(decoded, archive)
    }

    func testArchiveDecodesVersionOneWithoutFavoriteState() throws {
        let systemDeckID = UUID()
        let cardID = UUID()
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let archive = MnemeArchive(
            formatVersion: 1,
            decks: [
                .init(
                    id: systemDeckID,
                    name: "未分类",
                    createdAt: date,
                    updatedAt: date,
                    sortOrder: 0,
                    isSystemDeck: true
                )
            ],
            cards: [
                .init(
                    id: cardID,
                    question: "问题",
                    answer: "答案",
                    createdAt: date,
                    updatedAt: date,
                    placementUpdatedAt: date,
                    lastReviewedAt: nil,
                    isFavorite: nil,
                    favoriteUpdatedAt: nil,
                    deckID: systemDeckID
                )
            ]
        )

        let decoded = try MnemeArchive.decoded(from: archive.encoded())

        XCTAssertNil(decoded.cards.first?.isFavorite)
        XCTAssertNil(decoded.cards.first?.favoriteUpdatedAt)
    }

    func testMergeUsesSeparateContentPlacementAndReviewDates() throws {
        let context = try makeContext()
        let localDate = Date(timeIntervalSinceReferenceDate: 100)
        let importedContentDate = Date(timeIntervalSinceReferenceDate: 300)
        let importedPlacementDate = Date(timeIntervalSinceReferenceDate: 400)
        let localReviewDate = Date(timeIntervalSinceReferenceDate: 500)
        let importedDeckID = UUID()
        let cardID = UUID()
        let localSystemDeck = Deck(name: "未分类", isSystemDeck: true, now: localDate)
        let localCard = MemoryCard(
            id: cardID,
            question: "旧问题",
            answer: "旧答案",
            deck: localSystemDeck,
            now: localDate
        )
        localCard.lastReviewedAt = localReviewDate
        localCard.setFavorite(false, now: Date(timeIntervalSinceReferenceDate: 550))
        context.insert(localSystemDeck)
        context.insert(localCard)
        try context.save()

        let archiveSystemDeckID = UUID()
        let archive = MnemeArchive(
            exportedAt: Date(timeIntervalSinceReferenceDate: 600),
            decks: [
                .init(
                    id: archiveSystemDeckID,
                    name: "未分类",
                    createdAt: localDate,
                    updatedAt: localDate,
                    sortOrder: 0,
                    isSystemDeck: true
                ),
                .init(
                    id: importedDeckID,
                    name: "导入卡组",
                    createdAt: localDate,
                    updatedAt: importedContentDate,
                    sortOrder: 1,
                    isSystemDeck: false
                )
            ],
            cards: [
                .init(
                    id: cardID,
                    question: "新问题",
                    answer: "新答案",
                    createdAt: localDate,
                    updatedAt: importedContentDate,
                    placementUpdatedAt: importedPlacementDate,
                    lastReviewedAt: Date(timeIntervalSinceReferenceDate: 450),
                    isFavorite: true,
                    favoriteUpdatedAt: Date(timeIntervalSinceReferenceDate: 600),
                    deckID: importedDeckID
                )
            ]
        )

        let result = try MnemeArchiveService.apply(archive, mode: .merge, to: context)
        let cards = try context.fetch(FetchDescriptor<MemoryCard>())
        let systemDecks = try context.fetch(FetchDescriptor<Deck>()).filter { $0.isSystemDeck }

        XCTAssertEqual(result, MnemeImportResult(insertedDecks: 1, updatedDecks: 0, insertedCards: 0, updatedCards: 1))
        XCTAssertEqual(cards.first?.question, "新问题")
        XCTAssertEqual(cards.first?.deck.id, importedDeckID)
        XCTAssertEqual(cards.first?.placementUpdatedAt, importedPlacementDate)
        XCTAssertEqual(cards.first?.lastReviewedAt, localReviewDate)
        XCTAssertEqual(cards.first?.isFavorite, true)
        XCTAssertEqual(cards.first?.favoriteUpdatedAt, Date(timeIntervalSinceReferenceDate: 600))
        XCTAssertEqual(systemDecks.count, 1)
        XCTAssertEqual(systemDecks.first?.id, localSystemDeck.id)
    }

    func testReplaceRemovesLocalOnlyRecords() throws {
        let context = try makeContext()
        let localDeck = Deck(name: "未分类", isSystemDeck: true)
        context.insert(localDeck)
        context.insert(MemoryCard(question: "本地问题", answer: "本地答案", deck: localDeck))
        try context.save()

        let archiveSystemDeckID = UUID()
        let archiveCardID = UUID()
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let archive = MnemeArchive(
            decks: [
                .init(
                    id: archiveSystemDeckID,
                    name: "未分类",
                    createdAt: date,
                    updatedAt: date,
                    sortOrder: 0,
                    isSystemDeck: true
                )
            ],
            cards: [
                .init(
                    id: archiveCardID,
                    question: "导入问题",
                    answer: "导入答案",
                    createdAt: date,
                    updatedAt: date,
                    placementUpdatedAt: date,
                    lastReviewedAt: nil,
                    isFavorite: true,
                    favoriteUpdatedAt: Date(timeIntervalSinceReferenceDate: 200),
                    deckID: archiveSystemDeckID
                )
            ]
        )

        _ = try MnemeArchiveService.apply(archive, mode: .replace, to: context)
        let decks = try context.fetch(FetchDescriptor<Deck>())
        let cards = try context.fetch(FetchDescriptor<MemoryCard>())

        XCTAssertEqual(decks.map(\.id), [archiveSystemDeckID])
        XCTAssertEqual(cards.map(\.id), [archiveCardID])
        XCTAssertEqual(cards.first?.question, "导入问题")
        XCTAssertEqual(cards.first?.isFavorite, true)
    }

    func testMergeAppliesCardDeletionAndKeepsTombstone() throws {
        let context = try makeContext()
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let systemDeck = Deck(name: "未分类", isSystemDeck: true, now: date)
        let card = MemoryCard(question: "问题", answer: "答案", deck: systemDeck, now: date)
        context.insert(systemDeck)
        context.insert(card)
        try context.save()

        let archive = MnemeArchive(
            decks: [.init(deck: systemDeck)],
            cards: [],
            tombstones: [
                .init(entityKind: .card, recordID: card.id, deletedAt: date.addingTimeInterval(10))
            ]
        )

        _ = try MnemeArchiveService.apply(archive, mode: .merge, to: context)

        XCTAssertTrue(try context.fetch(FetchDescriptor<MemoryCard>()).isEmpty)
        let tombstones = try context.fetch(FetchDescriptor<SyncTombstone>())
        XCTAssertEqual(tombstones.count, 1)
        XCTAssertEqual(tombstones.first?.recordID, card.id)
    }

    func testLocalTombstonePreventsStaleCardFromReturning() throws {
        let context = try makeContext()
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let systemDeck = Deck(name: "未分类", isSystemDeck: true, now: date)
        let deletedCardID = UUID()
        context.insert(systemDeck)
        context.insert(
            SyncTombstone(
                entityKind: .card,
                recordID: deletedCardID,
                deletedAt: date.addingTimeInterval(20)
            )
        )
        try context.save()

        let archive = MnemeArchive(
            decks: [.init(deck: systemDeck)],
            cards: [
                .init(
                    id: deletedCardID,
                    question: "旧问题",
                    answer: "旧答案",
                    createdAt: date,
                    updatedAt: date,
                    placementUpdatedAt: date,
                    lastReviewedAt: nil,
                    deckID: systemDeck.id
                )
            ]
        )

        _ = try MnemeArchiveService.apply(archive, mode: .merge, to: context)

        XCTAssertTrue(try context.fetch(FetchDescriptor<MemoryCard>()).isEmpty)
    }

    func testDeletedDeckMovesLocalOnlyCardToSystemDeck() throws {
        let context = try makeContext()
        let date = Date(timeIntervalSinceReferenceDate: 100)
        let systemDeck = Deck(name: "未分类", isSystemDeck: true, now: date)
        let deletedDeck = Deck(name: "已删除", sortOrder: 1, now: date)
        let localOnlyCard = MemoryCard(
            question: "并发问题",
            answer: "并发答案",
            deck: deletedDeck,
            now: date.addingTimeInterval(5)
        )
        context.insert(systemDeck)
        context.insert(deletedDeck)
        context.insert(localOnlyCard)
        try context.save()

        let deletedAt = date.addingTimeInterval(10)
        let archive = MnemeArchive(
            decks: [.init(deck: systemDeck)],
            cards: [],
            tombstones: [
                .init(entityKind: .deck, recordID: deletedDeck.id, deletedAt: deletedAt)
            ]
        )

        _ = try MnemeArchiveService.apply(archive, mode: .merge, to: context)

        let cards = try context.fetch(FetchDescriptor<MemoryCard>())
        XCTAssertEqual(cards.count, 1)
        XCTAssertEqual(cards.first?.deck.id, systemDeck.id)
        XCTAssertEqual(cards.first?.placementUpdatedAt, deletedAt)
        XCTAssertFalse(try context.fetch(FetchDescriptor<Deck>()).contains { $0.id == deletedDeck.id })
    }

    private func makeContext() throws -> ModelContext {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try ModelContainer(
            for: Deck.self,
            MemoryCard.self,
            SyncTombstone.self,
            configurations: configuration
        )
        return ModelContext(container)
    }
}
