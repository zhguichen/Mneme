import SwiftData

enum MnemeModelContainer {
    static func make() -> ModelContainer {
        do {
            return try ModelContainer(for: Deck.self, MemoryCard.self, SyncTombstone.self)
        } catch {
            fatalError("无法创建本地数据存储：\(error.localizedDescription)")
        }
    }
}

extension ModelContext {
    func saveOrRollback() throws {
        do {
            try save()
        } catch {
            rollback()
            throw error
        }
    }
}
