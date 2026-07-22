import Foundation

enum LibraryScope: Hashable {
    case allCards
    case favorites
    case deck(UUID)

    var canReview: Bool {
        self != .allCards
    }
}

enum CardSortOption: String, CaseIterable, Identifiable {
    case updatedAt
    case name

    var id: Self { self }

    var title: String {
        switch self {
        case .updatedAt:
            return "修改时间"
        case .name:
            return "名称"
        }
    }

    var descriptors: [SortDescriptor<MemoryCard>] {
        switch self {
        case .updatedAt:
            return [
                SortDescriptor(\MemoryCard.updatedAt, order: .reverse),
                SortDescriptor(\MemoryCard.question)
            ]
        case .name:
            return [
                SortDescriptor(\MemoryCard.question),
                SortDescriptor(\MemoryCard.updatedAt, order: .reverse)
            ]
        }
    }

    func sorted(_ cards: [MemoryCard]) -> [MemoryCard] {
        switch self {
        case .updatedAt:
            return cards.sorted { lhs, rhs in
                if lhs.updatedAt == rhs.updatedAt {
                    return lhs.question < rhs.question
                }
                return lhs.updatedAt > rhs.updatedAt
            }
        case .name:
            return cards.sorted { lhs, rhs in
                if lhs.question == rhs.question {
                    return lhs.updatedAt > rhs.updatedAt
                }
                return lhs.question < rhs.question
            }
        }
    }
}

enum LibraryNavigationRequest: Equatable {
    case selectScope(LibraryScope)
    case selectCard(UUID?)
    case newCard(deckID: UUID)
    case startStudy(LibraryScope)
}

enum CardEditorMode: Equatable {
    case none
    case viewing
    case editing
    case creating
}
