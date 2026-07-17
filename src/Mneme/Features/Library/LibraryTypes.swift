import Foundation

enum LibraryScope: Hashable {
    case allCards
    case deck(UUID)

    var canReview: Bool {
        self != .allCards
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
