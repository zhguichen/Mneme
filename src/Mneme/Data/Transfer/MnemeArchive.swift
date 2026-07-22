import Foundation

struct MnemeArchive: Codable, Equatable, Sendable {
    static let currentFormatVersion = 3

    let formatVersion: Int
    let exportedAt: Date
    let decks: [DeckRecord]
    let cards: [CardRecord]
    let tombstones: [TombstoneRecord]?

    init(
        formatVersion: Int = currentFormatVersion,
        exportedAt: Date = .now,
        decks: [DeckRecord],
        cards: [CardRecord],
        tombstones: [TombstoneRecord]? = []
    ) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.decks = decks
        self.cards = cards
        self.tombstones = tombstones
    }

    init(
        decks: [Deck],
        cards: [MemoryCard],
        tombstones: [SyncTombstone] = [],
        exportedAt: Date = .now
    ) {
        self.init(
            exportedAt: exportedAt,
            decks: decks
                .map { DeckRecord(deck: $0) }
                .sorted { lhs, rhs in
                    if lhs.sortOrder != rhs.sortOrder {
                        return lhs.sortOrder < rhs.sortOrder
                    }
                    return lhs.id.uuidString < rhs.id.uuidString
                },
            cards: cards
                .map { CardRecord(card: $0) }
                .sorted { $0.id.uuidString < $1.id.uuidString },
            tombstones: tombstones
                .compactMap { TombstoneRecord(tombstone: $0) }
                .sorted { lhs, rhs in
                    if lhs.entityKind != rhs.entityKind {
                        return lhs.entityKind.rawValue < rhs.entityKind.rawValue
                    }
                    return lhs.recordID.uuidString < rhs.recordID.uuidString
                }
        )
    }

    var deletionRecords: [TombstoneRecord] {
        tombstones ?? []
    }

    func encoded() throws -> Data {
        try validate()
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    static func decoded(from data: Data) throws -> MnemeArchive {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let archive: MnemeArchive
        do {
            archive = try decoder.decode(MnemeArchive.self, from: data)
        } catch {
            throw MnemeArchiveError.invalidFile
        }
        try archive.validate()
        return archive
    }

    func validate() throws {
        guard (1...Self.currentFormatVersion).contains(formatVersion) else {
            throw MnemeArchiveError.unsupportedVersion(formatVersion)
        }

        guard Set(decks.map(\.id)).count == decks.count else {
            throw MnemeArchiveError.duplicateDeckIdentifier
        }
        guard Set(cards.map(\.id)).count == cards.count else {
            throw MnemeArchiveError.duplicateCardIdentifier
        }
        let tombstoneKeys = deletionRecords.map(\.key)
        guard Set(tombstoneKeys).count == tombstoneKeys.count else {
            throw MnemeArchiveError.duplicateTombstone
        }
        guard decks.filter({ $0.isSystemDeck }).count == 1 else {
            throw MnemeArchiveError.invalidSystemDeckCount
        }

        let deckIdentifiers = Set(decks.map(\.id))
        guard cards.allSatisfy({ deckIdentifiers.contains($0.deckID) }) else {
            throw MnemeArchiveError.cardReferencesMissingDeck
        }
        let deletedDeckIDs = Set(deletionRecords.filter { $0.entityKind == .deck }.map(\.recordID))
        let deletedCardIDs = Set(deletionRecords.filter { $0.entityKind == .card }.map(\.recordID))
        guard deletedDeckIDs.isDisjoint(with: deckIdentifiers),
              deletedCardIDs.isDisjoint(with: Set(cards.map(\.id))) else {
            throw MnemeArchiveError.tombstoneReferencesLiveRecord
        }
        guard decks.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            throw MnemeArchiveError.emptyDeckName
        }
        guard cards.allSatisfy({
            !$0.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
                !$0.answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }) else {
            throw MnemeArchiveError.emptyCardContent
        }

        var deckNames = Set<String>()
        for deck in decks where !deck.isSystemDeck {
            let normalizedName = Self.normalizedDeckName(deck.name)
            guard deckNames.insert(normalizedName).inserted else {
                throw MnemeArchiveError.duplicateDeckName(deck.name)
            }
        }
    }

    static func normalizedDeckName(_ name: String) -> String {
        name
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
    }
}

extension MnemeArchive {
    struct TombstoneRecord: Codable, Equatable, Sendable {
        let entityKind: SyncEntityKind
        let recordID: UUID
        let deletedAt: Date

        var key: String {
            SyncTombstone.key(for: entityKind, recordID: recordID)
        }

        init(entityKind: SyncEntityKind, recordID: UUID, deletedAt: Date) {
            self.entityKind = entityKind
            self.recordID = recordID
            self.deletedAt = deletedAt
        }

        init?(tombstone: SyncTombstone) {
            guard let entityKind = tombstone.entityKind else {
                return nil
            }
            self.init(
                entityKind: entityKind,
                recordID: tombstone.recordID,
                deletedAt: tombstone.deletedAt
            )
        }
    }

    struct DeckRecord: Codable, Equatable, Sendable {
        let id: UUID
        let name: String
        let createdAt: Date
        let updatedAt: Date
        let sortOrder: Int
        let isSystemDeck: Bool

        init(deck: Deck) {
            id = deck.id
            name = deck.name
            createdAt = deck.createdAt
            updatedAt = deck.updatedAt
            sortOrder = deck.sortOrder
            isSystemDeck = deck.isSystemDeck
        }

        init(
            id: UUID,
            name: String,
            createdAt: Date,
            updatedAt: Date,
            sortOrder: Int,
            isSystemDeck: Bool
        ) {
            self.id = id
            self.name = name
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.sortOrder = sortOrder
            self.isSystemDeck = isSystemDeck
        }
    }

    struct CardRecord: Codable, Equatable, Sendable {
        let id: UUID
        let question: String
        let answer: String
        let createdAt: Date
        let updatedAt: Date
        let placementUpdatedAt: Date
        let lastReviewedAt: Date?
        let isFavorite: Bool?
        let favoriteUpdatedAt: Date?
        let deckID: UUID

        init(card: MemoryCard) {
            id = card.id
            question = card.question
            answer = card.answer
            createdAt = card.createdAt
            updatedAt = card.updatedAt
            placementUpdatedAt = card.placementUpdatedAt ?? card.createdAt
            lastReviewedAt = card.lastReviewedAt
            isFavorite = card.isFavorite
            favoriteUpdatedAt = card.favoriteUpdatedAt
            deckID = card.deck.id
        }

        init(
            id: UUID,
            question: String,
            answer: String,
            createdAt: Date,
            updatedAt: Date,
            placementUpdatedAt: Date,
            lastReviewedAt: Date?,
            isFavorite: Bool? = false,
            favoriteUpdatedAt: Date? = nil,
            deckID: UUID
        ) {
            self.id = id
            self.question = question
            self.answer = answer
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.placementUpdatedAt = placementUpdatedAt
            self.lastReviewedAt = lastReviewedAt
            self.isFavorite = isFavorite
            self.favoriteUpdatedAt = favoriteUpdatedAt
            self.deckID = deckID
        }
    }
}

enum MnemeArchiveError: LocalizedError, Equatable {
    case invalidFile
    case unsupportedVersion(Int)
    case duplicateDeckIdentifier
    case duplicateCardIdentifier
    case duplicateTombstone
    case invalidSystemDeckCount
    case cardReferencesMissingDeck
    case tombstoneReferencesLiveRecord
    case emptyDeckName
    case emptyCardContent
    case duplicateDeckName(String)
    case localLibraryHasDuplicateIdentifiers
    case localLibraryHasInvalidSystemDeckCount
    case deckIdentityConflict
    case mergeDeckNameConflict(String)

    var errorDescription: String? {
        switch self {
        case .invalidFile:
            return "所选文件不是有效的 Mneme 资料库。"
        case let .unsupportedVersion(version):
            return "这个文件使用不受支持的格式版本（\(version)）。"
        case .duplicateDeckIdentifier:
            return "导入文件中存在重复的卡组标识。"
        case .duplicateCardIdentifier:
            return "导入文件中存在重复的卡片标识。"
        case .duplicateTombstone:
            return "导入文件中存在重复的删除记录。"
        case .invalidSystemDeckCount:
            return "导入文件必须包含且只能包含一个未分类卡组。"
        case .cardReferencesMissingDeck:
            return "导入文件中有卡片指向不存在的卡组。"
        case .tombstoneReferencesLiveRecord:
            return "导入文件中的删除记录与现有记录冲突。"
        case .emptyDeckName:
            return "导入文件中有名称为空的卡组。"
        case .emptyCardContent:
            return "导入文件中有问题或答案为空的卡片。"
        case let .duplicateDeckName(name):
            return "导入文件中存在重复的卡组名称“\(name)”。"
        case .localLibraryHasDuplicateIdentifiers:
            return "当前资料库存在重复标识，无法安全合并。"
        case .localLibraryHasInvalidSystemDeckCount:
            return "当前资料库的未分类卡组状态异常，无法安全合并。"
        case .deckIdentityConflict:
            return "导入文件中的卡组标识与当前未分类卡组冲突。"
        case let .mergeDeckNameConflict(name):
            return "当前资料库已有另一个名为“\(name)”的卡组，无法按标识合并。"
        }
    }
}
