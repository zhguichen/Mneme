import Foundation
import SwiftData

enum SyncEntityKind: String, Codable, CaseIterable, Sendable {
    case deck
    case card
}

@Model
final class SyncTombstone {
    @Attribute(.unique) var key: String
    var entityKindRawValue: String
    var recordID: UUID
    var deletedAt: Date

    var entityKind: SyncEntityKind? {
        SyncEntityKind(rawValue: entityKindRawValue)
    }

    init(entityKind: SyncEntityKind, recordID: UUID, deletedAt: Date = .now) {
        key = Self.key(for: entityKind, recordID: recordID)
        entityKindRawValue = entityKind.rawValue
        self.recordID = recordID
        self.deletedAt = deletedAt
    }

    static func key(for entityKind: SyncEntityKind, recordID: UUID) -> String {
        "\(entityKind.rawValue):\(recordID.uuidString.lowercased())"
    }
}
