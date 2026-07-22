import Foundation
import SwiftData

enum MnemeImportMode {
    case merge
    case replace
}

struct MnemeImportResult: Equatable {
    let insertedDecks: Int
    let updatedDecks: Int
    let insertedCards: Int
    let updatedCards: Int

    var summary: String {
        "新增 \(insertedDecks) 个卡组、\(insertedCards) 张卡片；更新 \(updatedDecks) 个卡组、\(updatedCards) 张卡片。"
    }
}

@MainActor
enum MnemeArchiveService {
    static func makeArchive(
        decks: [Deck],
        cards: [MemoryCard],
        tombstones: [SyncTombstone] = [],
        exportedAt: Date = .now
    ) throws -> MnemeArchive {
        let archive = MnemeArchive(
            decks: decks,
            cards: cards,
            tombstones: tombstones,
            exportedAt: exportedAt
        )
        try archive.validate()
        return archive
    }

    static func apply(
        _ archive: MnemeArchive,
        mode: MnemeImportMode,
        to context: ModelContext
    ) throws -> MnemeImportResult {
        try archive.validate()

        do {
            switch mode {
            case .merge:
                return try merge(archive, into: context)
            case .replace:
                return try replaceLibrary(with: archive, in: context)
            }
        } catch {
            context.rollback()
            throw error
        }
    }

    static func recordDeletion(
        of entityKind: SyncEntityKind,
        recordID: UUID,
        at deletedAt: Date = .now,
        in context: ModelContext
    ) throws {
        let key = SyncTombstone.key(for: entityKind, recordID: recordID)
        let descriptor = FetchDescriptor<SyncTombstone>(
            predicate: #Predicate { $0.key == key }
        )
        if let existing = try context.fetch(descriptor).first {
            if deletedAt > existing.deletedAt {
                existing.deletedAt = deletedAt
            }
        } else {
            context.insert(
                SyncTombstone(
                    entityKind: entityKind,
                    recordID: recordID,
                    deletedAt: deletedAt
                )
            )
        }
    }

    private static func merge(
        _ archive: MnemeArchive,
        into context: ModelContext
    ) throws -> MnemeImportResult {
        let localDecks = try context.fetch(FetchDescriptor<Deck>())
        let localCards = try context.fetch(FetchDescriptor<MemoryCard>())
        let localTombstones = try context.fetch(FetchDescriptor<SyncTombstone>())
        try validateLocalLibrary(decks: localDecks, cards: localCards)

        let deletedDeckIDs = Set(
            localTombstones.filter { $0.entityKind == .deck }.map(\.recordID) +
                archive.deletionRecords.filter { $0.entityKind == .deck }.map(\.recordID)
        )
        let deletedCardIDs = Set(
            localTombstones.filter { $0.entityKind == .card }.map(\.recordID) +
                archive.deletionRecords.filter { $0.entityKind == .card }.map(\.recordID)
        )
        try validateMergedDeckNames(
            archive: archive,
            localDecks: localDecks,
            deletedDeckIDs: deletedDeckIDs
        )

        guard let archiveSystemDeck = archive.decks.first(where: \.isSystemDeck) else {
            throw MnemeArchiveError.invalidSystemDeckCount
        }

        var insertedDecks = 0
        var updatedDecks = 0
        var insertedCards = 0
        var updatedCards = 0
        var localDecksByID = Dictionary(uniqueKeysWithValues: localDecks.map { ($0.id, $0) })
        let localSystemDecks = localDecks.filter { $0.isSystemDeck }
        let destinationSystemDeck: Deck

        if let localSystemDeck = localSystemDecks.first {
            if let collision = localDecksByID[archiveSystemDeck.id], !collision.isSystemDeck {
                throw MnemeArchiveError.deckIdentityConflict
            }
            destinationSystemDeck = localSystemDeck
        } else {
            if localDecksByID[archiveSystemDeck.id] != nil {
                throw MnemeArchiveError.deckIdentityConflict
            }
            let newSystemDeck = makeDeck(from: archiveSystemDeck)
            context.insert(newSystemDeck)
            localDecksByID[newSystemDeck.id] = newSystemDeck
            destinationSystemDeck = newSystemDeck
            insertedDecks += 1
        }

        var destinationDecksByArchiveID: [UUID: Deck] = [
            archiveSystemDeck.id: destinationSystemDeck
        ]

        for record in archive.decks where !record.isSystemDeck && !deletedDeckIDs.contains(record.id) {
            if let localDeck = localDecksByID[record.id] {
                guard !localDeck.isSystemDeck else {
                    throw MnemeArchiveError.deckIdentityConflict
                }
                if record.updatedAt > localDeck.updatedAt {
                    localDeck.name = record.name
                    localDeck.sortOrder = record.sortOrder
                    localDeck.updatedAt = record.updatedAt
                    updatedDecks += 1
                }
                destinationDecksByArchiveID[record.id] = localDeck
            } else {
                let newDeck = makeDeck(from: record)
                context.insert(newDeck)
                localDecksByID[newDeck.id] = newDeck
                destinationDecksByArchiveID[record.id] = newDeck
                insertedDecks += 1
            }
        }

        var localCardsByID = Dictionary(uniqueKeysWithValues: localCards.map { ($0.id, $0) })
        for record in archive.cards where !deletedCardIDs.contains(record.id) {
            guard let destinationDeck = destinationDecksByArchiveID[record.deckID] else {
                throw MnemeArchiveError.cardReferencesMissingDeck
            }

            if let localCard = localCardsByID[record.id] {
                var changed = false
                if record.updatedAt > localCard.updatedAt {
                    localCard.question = record.question
                    localCard.answer = record.answer
                    localCard.updatedAt = record.updatedAt
                    changed = true
                }

                let localPlacementDate = localCard.placementUpdatedAt ?? localCard.createdAt
                if record.placementUpdatedAt > localPlacementDate {
                    localCard.move(to: destinationDeck, now: record.placementUpdatedAt)
                    changed = true
                }

                if let importedReviewDate = record.lastReviewedAt,
                   importedReviewDate > (localCard.lastReviewedAt ?? .distantPast) {
                    localCard.lastReviewedAt = importedReviewDate
                    changed = true
                }

                if let importedFavorite = record.isFavorite,
                   let importedFavoriteDate = record.favoriteUpdatedAt,
                   importedFavoriteDate > (localCard.favoriteUpdatedAt ?? .distantPast) {
                    localCard.isFavorite = importedFavorite
                    localCard.favoriteUpdatedAt = importedFavoriteDate
                    changed = true
                }

                if changed {
                    updatedCards += 1
                }
            } else {
                let newCard = makeCard(from: record, deck: destinationDeck)
                context.insert(newCard)
                localCardsByID[newCard.id] = newCard
                insertedCards += 1
            }
        }

        try mergeTombstones(archive.deletionRecords, into: context)
        try applyRecordedDeletions(in: context)

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        return MnemeImportResult(
            insertedDecks: insertedDecks,
            updatedDecks: updatedDecks,
            insertedCards: insertedCards,
            updatedCards: updatedCards
        )
    }

    private static func replaceLibrary(
        with archive: MnemeArchive,
        in context: ModelContext
    ) throws -> MnemeImportResult {
        let localCards = try context.fetch(FetchDescriptor<MemoryCard>())
        let localDecks = try context.fetch(FetchDescriptor<Deck>())
        let localTombstones = try context.fetch(FetchDescriptor<SyncTombstone>())
        for card in localCards {
            context.delete(card)
        }
        for deck in localDecks {
            context.delete(deck)
        }
        for tombstone in localTombstones {
            context.delete(tombstone)
        }

        var decksByID: [UUID: Deck] = [:]
        for record in archive.decks {
            let deck = makeDeck(from: record)
            context.insert(deck)
            decksByID[record.id] = deck
        }
        for record in archive.cards {
            guard let deck = decksByID[record.deckID] else {
                context.rollback()
                throw MnemeArchiveError.cardReferencesMissingDeck
            }
            context.insert(makeCard(from: record, deck: deck))
        }
        try mergeTombstones(archive.deletionRecords, into: context)

        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }

        return MnemeImportResult(
            insertedDecks: archive.decks.count,
            updatedDecks: 0,
            insertedCards: archive.cards.count,
            updatedCards: 0
        )
    }

    private static func validateLocalLibrary(decks: [Deck], cards: [MemoryCard]) throws {
        guard Set(decks.map(\.id)).count == decks.count,
              Set(cards.map(\.id)).count == cards.count else {
            throw MnemeArchiveError.localLibraryHasDuplicateIdentifiers
        }
        guard decks.filter({ $0.isSystemDeck }).count <= 1 else {
            throw MnemeArchiveError.localLibraryHasInvalidSystemDeckCount
        }
    }

    private static func validateMergedDeckNames(
        archive: MnemeArchive,
        localDecks: [Deck],
        deletedDeckIDs: Set<UUID>
    ) throws {
        var finalNamesByID = Dictionary(
            uniqueKeysWithValues: localDecks
                .filter { !$0.isSystemDeck && !deletedDeckIDs.contains($0.id) }
                .map { ($0.id, ($0.name, $0.updatedAt)) }
        )

        for record in archive.decks where !record.isSystemDeck && !deletedDeckIDs.contains(record.id) {
            if let existing = finalNamesByID[record.id] {
                if record.updatedAt > existing.1 {
                    finalNamesByID[record.id] = (record.name, record.updatedAt)
                }
            } else {
                finalNamesByID[record.id] = (record.name, record.updatedAt)
            }
        }

        var identifiersByName: [String: UUID] = [:]
        for (identifier, value) in finalNamesByID {
            let normalizedName = MnemeArchive.normalizedDeckName(value.0)
            if identifiersByName[normalizedName] != nil {
                throw MnemeArchiveError.mergeDeckNameConflict(value.0)
            }
            identifiersByName[normalizedName] = identifier
        }
    }

    private static func mergeTombstones(
        _ records: [MnemeArchive.TombstoneRecord],
        into context: ModelContext
    ) throws {
        let localTombstones = try context.fetch(FetchDescriptor<SyncTombstone>())
        var localByKey = Dictionary(uniqueKeysWithValues: localTombstones.map { ($0.key, $0) })
        for record in records {
            if let local = localByKey[record.key] {
                if record.deletedAt > local.deletedAt {
                    local.deletedAt = record.deletedAt
                }
            } else {
                let tombstone = SyncTombstone(
                    entityKind: record.entityKind,
                    recordID: record.recordID,
                    deletedAt: record.deletedAt
                )
                context.insert(tombstone)
                localByKey[record.key] = tombstone
            }
        }
    }

    private static func applyRecordedDeletions(in context: ModelContext) throws {
        let tombstones = try context.fetch(FetchDescriptor<SyncTombstone>())
        let deletedCardIDs = Set(tombstones.filter { $0.entityKind == .card }.map(\.recordID))
        let deletedDeckDates = Dictionary(
            uniqueKeysWithValues: tombstones
                .filter { $0.entityKind == .deck }
                .map { ($0.recordID, $0.deletedAt) }
        )

        let cards = try context.fetch(FetchDescriptor<MemoryCard>())
        for card in cards where deletedCardIDs.contains(card.id) {
            context.delete(card)
        }

        let decks = try context.fetch(FetchDescriptor<Deck>())
        guard let systemDeck = decks.first(where: \.isSystemDeck) else {
            throw MnemeArchiveError.localLibraryHasInvalidSystemDeckCount
        }
        for deck in decks where !deck.isSystemDeck {
            guard let deletedAt = deletedDeckDates[deck.id] else {
                continue
            }
            for card in deck.cards where !deletedCardIDs.contains(card.id) {
                let placementDate = max(card.placementUpdatedAt ?? card.createdAt, deletedAt)
                card.move(to: systemDeck, now: placementDate)
            }
            context.delete(deck)
        }
    }

    private static func makeDeck(from record: MnemeArchive.DeckRecord) -> Deck {
        let deck = Deck(
            id: record.id,
            name: record.name,
            sortOrder: record.sortOrder,
            isSystemDeck: record.isSystemDeck,
            now: record.createdAt
        )
        deck.updatedAt = record.updatedAt
        return deck
    }

    private static func makeCard(
        from record: MnemeArchive.CardRecord,
        deck: Deck
    ) -> MemoryCard {
        let card = MemoryCard(
            id: record.id,
            question: record.question,
            answer: record.answer,
            deck: deck,
            now: record.createdAt
        )
        card.updatedAt = record.updatedAt
        card.placementUpdatedAt = record.placementUpdatedAt
        card.lastReviewedAt = record.lastReviewedAt
        if let isFavorite = record.isFavorite {
            card.isFavorite = isFavorite
            card.favoriteUpdatedAt = record.favoriteUpdatedAt
        }
        return card
    }
}
