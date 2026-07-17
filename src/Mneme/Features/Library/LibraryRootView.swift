import SwiftData
import SwiftUI

struct LibraryRootView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\Deck.sortOrder), SortDescriptor(\Deck.createdAt)]) private var decks: [Deck]
    @Query(sort: [SortDescriptor(\MemoryCard.updatedAt, order: .reverse)]) private var allCards: [MemoryCard]

    @State private var selectedScope: LibraryScope = .allCards
    @State private var selectedCardID: UUID?
    @State private var searchText = ""
    @State private var editorMode: CardEditorMode = .none
    @State private var cardDraft = CardDraft()
    @State private var originalDraft: CardDraft?
    @State private var pendingNavigation: LibraryNavigationRequest?
    @State private var showsUnsavedChangesDialog = false
    @State private var deckEditorRequest: DeckEditorRequest?
    @State private var deckPendingDeletion: UUID?
    @State private var deckAwaitingPermanentDeletion: UUID?
    @State private var cardPendingDeletion: UUID?
    @State private var persistenceError: String?
    @State private var reviewPresentation: ReviewPresentation?

    init() {}

    var body: some View {
        if let presentation = reviewPresentation {
            ReviewFlowView(
                presentation: presentation,
                onExit: { reviewPresentation = nil },
                onReviewStillLearning: { cardIDs in
                    startStillLearningReview(from: presentation, cardIDs: cardIDs)
                }
            )
            .id(presentation.id)
        } else {
            libraryContent
        }
    }

    private var libraryContent: some View {
        NavigationSplitView {
            LibrarySidebar(
                decks: decks,
                selectedScope: selectedScope,
                onSelectScope: { requestNavigation(.selectScope($0)) },
                onCreateDeck: { deckEditorRequest = .create },
                onRenameDeck: { deck in deckEditorRequest = .rename(deck) },
                onDeleteDeck: requestDeckDeletion,
                onCreateCardInDeck: { deck in requestNewCard(in: deck.id) },
                onStartReview: { deck in requestNavigation(.startReview(.deck(deck.id))) },
                onMoveDecks: moveDecks
            )
            .navigationTitle("Mneme")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } content: {
            CardListColumn(
                scope: selectedScope,
                title: title(for: selectedScope),
                searchText: searchText,
                selectedCardID: selectedCardID,
                decks: decks,
                onSelectCard: { requestNavigation(.selectCard($0)) },
                onCreateCard: { requestNewCard() },
                onStartReview: { requestNavigation(.startReview(selectedScope)) },
                onMoveCard: moveCard,
                onRequestDeleteCard: { cardPendingDeletion = $0 }
            )
            .searchable(text: $searchText, prompt: "搜索全部卡片")
            .navigationSplitViewColumnWidth(min: 270, ideal: 340, max: 460)
        } detail: {
            detailContent
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("新建卡片", systemImage: "plus") {
                    requestNewCard()
                }
                .keyboardShortcut("n", modifiers: .command)
                .accessibilityLabel("新建卡片")
            }
        }
        .onAppear(perform: ensureSystemDeck)
        .sheet(item: $deckEditorRequest) { request in
            DeckEditorSheet(request: request) { name in
                saveDeck(named: name, for: request)
            }
        }
        .confirmationDialog("保存对这张卡片的修改？", isPresented: $showsUnsavedChangesDialog) {
            Button("保存") {
                resolveUnsavedChangesBySaving()
            }
            Button("放弃修改", role: .destructive) {
                discardDraft()
                applyPendingNavigation()
            }
            Button("取消", role: .cancel) {
                pendingNavigation = nil
            }
        } message: {
            Text("离开前请决定如何处理尚未保存的内容。")
        }
        .confirmationDialog("删除这个卡组？", isPresented: deckDeletionBinding) {
            Button("将卡片移到未分类") {
                if let deckID = deckPendingDeletion {
                    deleteDeck(deckID, retainingCards: true)
                }
                deckPendingDeletion = nil
            }
            Button("删除卡组和卡片", role: .destructive) {
                deckAwaitingPermanentDeletion = deckPendingDeletion
                deckPendingDeletion = nil
            }
            Button("取消", role: .cancel) {
                deckPendingDeletion = nil
            }
        } message: {
            Text(deckDeletionMessage)
        }
        .alert("永久删除卡组和卡片？", isPresented: permanentDeckDeletionBinding) {
            Button("删除", role: .destructive) {
                if let deckID = deckAwaitingPermanentDeletion {
                    deleteDeck(deckID, retainingCards: false)
                }
                deckAwaitingPermanentDeletion = nil
            }
            Button("取消", role: .cancel) {
                deckAwaitingPermanentDeletion = nil
            }
        } message: {
            Text("此操作会删除卡组中的全部卡片，且无法撤销。")
        }
        .confirmationDialog("删除这张卡片？", isPresented: cardDeletionBinding) {
            Button("删除", role: .destructive) {
                if let cardID = cardPendingDeletion {
                    deleteCard(cardID)
                }
                cardPendingDeletion = nil
            }
            Button("取消", role: .cancel) {
                cardPendingDeletion = nil
            }
        } message: {
            Text("删除后无法恢复。")
        }
        .alert("无法完成操作", isPresented: errorBinding) {
            Button("好") {
                persistenceError = nil
            }
        } message: {
            Text(persistenceError ?? "")
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        switch editorMode {
        case .creating, .editing:
            CardEditorView(
                draft: $cardDraft,
                decks: decks,
                isCreating: editorMode == .creating,
                onCancel: discardDraft,
                onSave: { _ = saveDraft() }
            )
        case .viewing:
            if let selectedCard {
                CardDetailView(
                    card: selectedCard,
                    onEdit: beginEditingSelectedCard
                )
            } else {
                EmptyStateView(
                    title: "选择一张卡片查看内容",
                    message: "卡片的完整答案与复习信息会显示在这里。",
                    systemImage: "text.page"
                )
            }
        case .none:
            EmptyStateView(
                title: "选择一张卡片查看内容",
                message: "卡片的完整答案与复习信息会显示在这里。",
                systemImage: "text.page"
            )
        }
    }

    private var selectedCard: MemoryCard? {
        guard let selectedCardID else {
            return nil
        }
        return allCards.first(where: { $0.id == selectedCardID })
    }

    private var systemDeck: Deck? {
        decks.first(where: { $0.isSystemDeck })
    }

    private var defaultDeckID: UUID? {
        if case let .deck(deckID) = selectedScope {
            return deckID
        }
        return systemDeck?.id
    }

    private var hasUnsavedChanges: Bool {
        switch editorMode {
        case .creating:
            return cardDraft.hasContent
        case .editing:
            return cardDraft != originalDraft
        case .none, .viewing:
            return false
        }
    }

    private var deckDeletionBinding: Binding<Bool> {
        Binding(
            get: { deckPendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    deckPendingDeletion = nil
                }
            }
        )
    }

    private var permanentDeckDeletionBinding: Binding<Bool> {
        Binding(
            get: { deckAwaitingPermanentDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    deckAwaitingPermanentDeletion = nil
                }
            }
        )
    }

    private var cardDeletionBinding: Binding<Bool> {
        Binding(
            get: { cardPendingDeletion != nil },
            set: { isPresented in
                if !isPresented {
                    cardPendingDeletion = nil
                }
            }
        )
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { persistenceError != nil },
            set: { isPresented in
                if !isPresented {
                    persistenceError = nil
                }
            }
        )
    }

    private var deckDeletionMessage: String {
        guard let deckID = deckPendingDeletion,
              let deck = decks.first(where: { $0.id == deckID }) else {
            return ""
        }
        return "“\(deck.name)”包含 \(deck.cards.count) 张卡片。"
    }

    private func ensureSystemDeck() {
        guard systemDeck == nil else {
            return
        }

        let deck = Deck(name: "未分类", sortOrder: 0, isSystemDeck: true)
        modelContext.insert(deck)
        _ = saveChanges()
    }

    private func requestNavigation(_ request: LibraryNavigationRequest) {
        guard !hasUnsavedChanges else {
            pendingNavigation = request
            showsUnsavedChangesDialog = true
            return
        }
        apply(request)
    }

    private func applyPendingNavigation() {
        guard let request = pendingNavigation else {
            return
        }
        pendingNavigation = nil
        apply(request)
    }

    private func apply(_ request: LibraryNavigationRequest) {
        switch request {
        case let .selectScope(scope):
            selectedScope = scope
            searchText = ""
            selectedCardID = nil
            editorMode = .none
            originalDraft = nil
        case let .selectCard(cardID):
            selectedCardID = cardID
            editorMode = cardID == nil ? .none : .viewing
            originalDraft = nil
        case let .newCard(deckID):
            selectedCardID = nil
            cardDraft = CardDraft(deckID: deckID)
            originalDraft = nil
            editorMode = .creating
        case let .startReview(scope):
            startReview(for: scope)
        }
    }

    private func requestNewCard(in deckID: UUID? = nil) {
        guard let destinationDeckID = deckID ?? defaultDeckID else {
            persistenceError = "未分类卡组尚未准备好，请稍后再试。"
            return
        }
        requestNavigation(.newCard(deckID: destinationDeckID))
    }

    private func beginEditingSelectedCard() {
        guard let selectedCard else {
            return
        }
        let draft = CardDraft(card: selectedCard)
        cardDraft = draft
        originalDraft = draft
        editorMode = .editing
    }

    private func discardDraft() {
        let mode = editorMode
        originalDraft = nil
        switch mode {
        case .editing:
            editorMode = selectedCard == nil ? .none : .viewing
        case .creating:
            selectedCardID = nil
            editorMode = .none
        case .none, .viewing:
            break
        }
    }

    @discardableResult
    private func saveDraft() -> Bool {
        let normalizedDraft = cardDraft.normalized
        guard normalizedDraft.isValid else {
            persistenceError = "问题和答案都不能为空。"
            return false
        }
        guard let deck = decks.first(where: { $0.id == normalizedDraft.deckID }) else {
            persistenceError = "无法找到卡片所属的卡组。"
            return false
        }

        switch editorMode {
        case .creating:
            let card = MemoryCard(
                question: normalizedDraft.question,
                answer: normalizedDraft.answer,
                deck: deck
            )
            modelContext.insert(card)
            guard saveChanges() else {
                return false
            }
            selectedCardID = card.id
            editorMode = .viewing
        case .editing:
            guard let selectedCard else {
                persistenceError = "找不到需要保存的卡片。"
                return false
            }
            let contentChanged = selectedCard.question != normalizedDraft.question ||
                selectedCard.answer != normalizedDraft.answer
            selectedCard.question = normalizedDraft.question
            selectedCard.answer = normalizedDraft.answer
            selectedCard.deck = deck
            if contentChanged {
                selectedCard.updatedAt = .now
            }
            guard saveChanges() else {
                return false
            }
            editorMode = .viewing
        case .none, .viewing:
            return false
        }

        cardDraft = normalizedDraft
        originalDraft = normalizedDraft
        return true
    }

    private func resolveUnsavedChangesBySaving() {
        guard saveDraft() else {
            return
        }
        applyPendingNavigation()
    }

    private func saveDeck(named name: String, for request: DeckEditorRequest) -> Bool {
        let normalizedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedName.isEmpty else {
            persistenceError = "卡组名称不能为空。"
            return false
        }
        guard normalizedName.count <= 60 else {
            persistenceError = "卡组名称不能超过 60 个字符。"
            return false
        }

        let duplicate = decks.contains { deck in
            deck.id != request.deckID &&
                deck.name.compare(normalizedName, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
        }
        guard !duplicate else {
            persistenceError = "已经有同名卡组。"
            return false
        }

        switch request.kind {
        case .create:
            let nextSortOrder = (decks.map(\.sortOrder).max() ?? 0) + 1
            modelContext.insert(Deck(name: normalizedName, sortOrder: nextSortOrder))
        case .rename:
            guard let deckID = request.deckID,
                  let deck = decks.first(where: { $0.id == deckID }) else {
                persistenceError = "找不到需要重命名的卡组。"
                return false
            }
            deck.name = normalizedName
            deck.updatedAt = .now
        }

        return saveChanges()
    }

    private func requestDeckDeletion(_ deck: Deck) {
        guard !deck.isSystemDeck else {
            return
        }
        deckPendingDeletion = deck.id
    }

    private func deleteDeck(_ deckID: UUID, retainingCards: Bool) {
        guard let deck = decks.first(where: { $0.id == deckID }) else {
            return
        }
        guard let systemDeck else {
            persistenceError = "找不到未分类卡组，无法继续删除操作。"
            return
        }

        if retainingCards {
            for card in deck.cards {
                card.deck = systemDeck
            }
        } else {
            for card in deck.cards {
                modelContext.delete(card)
            }
        }

        modelContext.delete(deck)
        guard saveChanges() else {
            return
        }

        if case let .deck(selectedDeckID) = selectedScope, selectedDeckID == deckID {
            selectedScope = .deck(systemDeck.id)
            selectedCardID = nil
            editorMode = .none
        }
    }

    private func moveDecks(fromOffsets offsets: IndexSet, toOffset destination: Int) {
        var userDecks = decks.filter { !$0.isSystemDeck }
        userDecks.move(fromOffsets: offsets, toOffset: destination)
        for (index, deck) in userDecks.enumerated() {
            deck.sortOrder = index + 1
            deck.updatedAt = .now
        }
        _ = saveChanges()
    }

    private func moveCard(_ cardID: UUID, to deckID: UUID) {
        guard let card = allCards.first(where: { $0.id == cardID }),
              let destinationDeck = decks.first(where: { $0.id == deckID }),
              card.deck.id != destinationDeck.id else {
            return
        }

        let previousDeckID = card.deck.id
        card.deck = destinationDeck
        guard saveChanges() else {
            return
        }

        if case let .deck(selectedDeckID) = selectedScope, selectedDeckID == previousDeckID {
            selectedCardID = nil
            editorMode = .none
        }
    }

    private func deleteCard(_ cardID: UUID) {
        guard let card = allCards.first(where: { $0.id == cardID }) else {
            return
        }
        modelContext.delete(card)
        guard saveChanges() else {
            return
        }
        if selectedCardID == cardID {
            selectedCardID = nil
            editorMode = .none
        }
    }

    private func startReview(for scope: LibraryScope) {
        let cards: [MemoryCard]
        let title: String
        let sourceDeckID: UUID?

        switch scope {
        case .allCards:
            return
        case .recentlyForgotten:
            cards = allCards.filter { $0.lastReviewResult == .forgotten }
            title = "最近忘记"
            sourceDeckID = nil
        case let .deck(deckID):
            guard let deck = decks.first(where: { $0.id == deckID }) else {
                return
            }
            cards = allCards.filter { $0.deck.id == deckID }
            title = deck.name
            sourceDeckID = deckID
        }

        guard !cards.isEmpty else {
            return
        }

        reviewPresentation = ReviewPresentation(
            title: title,
            sourceDeckID: sourceDeckID,
            cards: cards.map {
                ReviewCardSnapshot(cardID: $0.id, question: $0.question, answer: $0.answer)
            }
        )
    }

    private func startStillLearningReview(from presentation: ReviewPresentation, cardIDs: [UUID]) {
        let cards = presentation.cards.filter { cardIDs.contains($0.id) }
        guard !cards.isEmpty else {
            reviewPresentation = nil
            return
        }
        reviewPresentation = ReviewPresentation(
            title: "仍需学习",
            sourceDeckID: presentation.sourceDeckID,
            cards: cards
        )
    }

    @discardableResult
    private func saveChanges() -> Bool {
        do {
            try modelContext.save()
            return true
        } catch {
            persistenceError = error.localizedDescription
            return false
        }
    }

    private func title(for scope: LibraryScope) -> String {
        switch scope {
        case .allCards:
            return "全部卡片"
        case .recentlyForgotten:
            return "最近忘记"
        case let .deck(deckID):
            return decks.first(where: { $0.id == deckID })?.name ?? "卡组"
        }
    }
}

private enum LibraryScope: Hashable {
    case allCards
    case recentlyForgotten
    case deck(UUID)

    var canReview: Bool {
        self != .allCards
    }
}

private enum LibraryNavigationRequest: Equatable {
    case selectScope(LibraryScope)
    case selectCard(UUID?)
    case newCard(deckID: UUID)
    case startReview(LibraryScope)
}

private enum CardEditorMode: Equatable {
    case none
    case viewing
    case editing
    case creating
}

private struct CardDraft: Equatable {
    var question: String
    var answer: String
    var deckID: UUID

    init(question: String = "", answer: String = "", deckID: UUID = UUID()) {
        self.question = question
        self.answer = answer
        self.deckID = deckID
    }

    init(card: MemoryCard) {
        question = card.question
        answer = card.answer
        deckID = card.deck.id
    }

    var normalized: CardDraft {
        CardDraft(
            question: question.trimmingCharacters(in: .whitespacesAndNewlines),
            answer: answer.trimmingCharacters(in: .whitespacesAndNewlines),
            deckID: deckID
        )
    }

    var isValid: Bool {
        !question.isEmpty && !answer.isEmpty
    }

    var hasContent: Bool {
        !question.isEmpty || !answer.isEmpty
    }
}

private enum DeckEditorKind: Equatable {
    case create
    case rename
}

private struct DeckEditorRequest: Identifiable {
    let id = UUID()
    let kind: DeckEditorKind
    let deckID: UUID?
    let initialName: String

    static let create = DeckEditorRequest(kind: .create, deckID: nil, initialName: "")

    static func rename(_ deck: Deck) -> DeckEditorRequest {
        DeckEditorRequest(kind: .rename, deckID: deck.id, initialName: deck.name)
    }
}

private struct LibrarySidebar: View {
    let selectedScope: LibraryScope
    let systemDeck: Deck?
    let userDecks: [Deck]
    let onSelectScope: (LibraryScope) -> Void
    let onCreateDeck: () -> Void
    let onRenameDeck: (Deck) -> Void
    let onDeleteDeck: (Deck) -> Void
    let onCreateCardInDeck: (Deck) -> Void
    let onStartReview: (Deck) -> Void
    let onMoveDecks: (IndexSet, Int) -> Void

    init(
        decks: [Deck],
        selectedScope: LibraryScope,
        onSelectScope: @escaping (LibraryScope) -> Void,
        onCreateDeck: @escaping () -> Void,
        onRenameDeck: @escaping (Deck) -> Void,
        onDeleteDeck: @escaping (Deck) -> Void,
        onCreateCardInDeck: @escaping (Deck) -> Void,
        onStartReview: @escaping (Deck) -> Void,
        onMoveDecks: @escaping (IndexSet, Int) -> Void
    ) {
        self.selectedScope = selectedScope
        systemDeck = decks.first(where: { $0.isSystemDeck })
        userDecks = decks.filter { !$0.isSystemDeck }
        self.onSelectScope = onSelectScope
        self.onCreateDeck = onCreateDeck
        self.onRenameDeck = onRenameDeck
        self.onDeleteDeck = onDeleteDeck
        self.onCreateCardInDeck = onCreateCardInDeck
        self.onStartReview = onStartReview
        self.onMoveDecks = onMoveDecks
    }

    var body: some View {
        List {
            Section("资料库") {
                SidebarRow(
                    title: "全部卡片",
                    systemImage: "rectangle.stack",
                    count: nil,
                    isSelected: selectedScope == .allCards,
                    action: { onSelectScope(.allCards) }
                )
                SidebarRow(
                    title: "最近忘记",
                    systemImage: "arrow.uturn.backward.circle",
                    count: nil,
                    isSelected: selectedScope == .recentlyForgotten,
                    action: { onSelectScope(.recentlyForgotten) }
                )
            }

            Section("卡组") {
                if let systemDeck {
                    DeckSidebarRow(
                        deck: systemDeck,
                        isSelected: selectedScope == .deck(systemDeck.id),
                        onSelect: { onSelectScope(.deck(systemDeck.id)) },
                        onCreateCard: { onCreateCardInDeck(systemDeck) },
                        onStartReview: { onStartReview(systemDeck) },
                        onRename: { onRenameDeck(systemDeck) },
                        onDelete: { onDeleteDeck(systemDeck) }
                    )
                }

                ForEach(userDecks, id: \.id) { deck in
                    DeckSidebarRow(
                        deck: deck,
                        isSelected: selectedScope == .deck(deck.id),
                        onSelect: { onSelectScope(.deck(deck.id)) },
                        onCreateCard: { onCreateCardInDeck(deck) },
                        onStartReview: { onStartReview(deck) },
                        onRename: { onRenameDeck(deck) },
                        onDelete: { onDeleteDeck(deck) }
                    )
                }
                .onMove(perform: onMoveDecks)
            }

            Section {
                Button("新建卡组", systemImage: "folder.badge.plus") {
                    onCreateDeck()
                }
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .accessibilityLabel("新建卡组")
            }
        }
        .listStyle(.sidebar)
    }
}

private struct SidebarRow: View {
    let title: String
    let systemImage: String
    let count: Int?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                HStack {
                    Text(title)
                    Spacer(minLength: 12)
                    if let count {
                        Text(count, format: .number)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
            } icon: {
                Image(systemName: systemImage)
            }
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct DeckSidebarRow: View {
    let deck: Deck
    let isSelected: Bool
    let onSelect: () -> Void
    let onCreateCard: () -> Void
    let onStartReview: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        SidebarRow(
            title: deck.name,
            systemImage: deck.isSystemDeck ? "tray" : "books.vertical",
            count: deck.cards.count,
            isSelected: isSelected,
            action: onSelect
        )
        .contextMenu {
            Button("开始复习", systemImage: "play.fill", action: onStartReview)
                .disabled(deck.cards.isEmpty)
            Button("新建卡片", systemImage: "plus", action: onCreateCard)

            if !deck.isSystemDeck {
                Divider()
                Button("重命名", systemImage: "pencil", action: onRename)
                Button("删除", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
    }
}

private struct CardListColumn: View {
    @Query private var cards: [MemoryCard]

    let scope: LibraryScope
    let title: String
    let searchText: String
    let selectedCardID: UUID?
    let decks: [Deck]
    let onSelectCard: (UUID) -> Void
    let onCreateCard: () -> Void
    let onStartReview: () -> Void
    let onMoveCard: (UUID, UUID) -> Void
    let onRequestDeleteCard: (UUID) -> Void

    init(
        scope: LibraryScope,
        title: String,
        searchText: String,
        selectedCardID: UUID?,
        decks: [Deck],
        onSelectCard: @escaping (UUID) -> Void,
        onCreateCard: @escaping () -> Void,
        onStartReview: @escaping () -> Void,
        onMoveCard: @escaping (UUID, UUID) -> Void,
        onRequestDeleteCard: @escaping (UUID) -> Void
    ) {
        self.scope = scope
        self.title = title
        self.searchText = searchText
        self.selectedCardID = selectedCardID
        self.decks = decks
        self.onSelectCard = onSelectCard
        self.onCreateCard = onCreateCard
        self.onStartReview = onStartReview
        self.onMoveCard = onMoveCard
        self.onRequestDeleteCard = onRequestDeleteCard

        let sort = [SortDescriptor(\MemoryCard.updatedAt, order: .reverse)]
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        let forgottenResult = ReviewResult.forgotten.rawValue
        if !query.isEmpty {
            _cards = Query(
                filter: #Predicate<MemoryCard> { card in
                    card.question.contains(query) || card.answer.contains(query)
                },
                sort: sort
            )
        } else {
            switch scope {
            case .allCards:
                _cards = Query(sort: sort)
            case .recentlyForgotten:
                _cards = Query(
                    filter: #Predicate<MemoryCard> { card in
                        card.lastReviewResultRaw == forgottenResult
                    },
                    sort: sort
                )
            case let .deck(deckID):
                _cards = Query(
                    filter: #Predicate<MemoryCard> { card in
                        card.deck.id == deckID
                    },
                    sort: sort
                )
            }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            CardListHeader(
                title: searchText.isEmpty ? title : "搜索结果",
                count: cards.count,
                showsReviewAction: searchText.isEmpty && scope.canReview,
                onCreateCard: onCreateCard,
                onStartReview: onStartReview
            )

            if cards.isEmpty {
                CardListEmptyState(
                    isSearching: !searchText.isEmpty,
                    scope: scope,
                    onCreateCard: onCreateCard
                )
            } else {
                List {
                    ForEach(cards, id: \.id) { card in
                        CardListRow(
                            card: card,
                            isSelected: selectedCardID == card.id,
                            showsDeckName: !searchText.isEmpty || scope == .allCards,
                            decks: decks,
                            onSelect: { onSelectCard(card.id) },
                            onMove: { onMoveCard(card.id, $0) },
                            onDelete: { onRequestDeleteCard(card.id) }
                        )
                    }
                }
                .listStyle(.inset)
            }
        }
    }
}

private struct CardListHeader: View {
    let title: String
    let count: Int
    let showsReviewAction: Bool
    let onCreateCard: () -> Void
    let onStartReview: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(.title3, design: .serif, weight: .semibold))
                Text("\(count) 张卡片")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if showsReviewAction {
                Button("开始复习", systemImage: "play.fill", action: onStartReview)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(count == 0)
                    .accessibilityLabel("开始复习当前卡组")
            }

            Button("新建卡片", systemImage: "plus", action: onCreateCard)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .accessibilityLabel("新建卡片")
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .background(.bar)
    }
}

private struct CardListEmptyState: View {
    let isSearching: Bool
    let scope: LibraryScope
    let onCreateCard: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: isSearching ? "magnifyingglass" : "rectangle.stack.badge.plus")
                .font(.system(size: 30))
                .foregroundStyle(.secondary)

            Text(emptyTitle)
                .font(.system(.title3, design: .serif))
            Text(emptyMessage)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            if !isSearching {
                Button("新建卡片", action: onCreateCard)
                    .buttonStyle(.borderedProminent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
        .accessibilityElement(children: .combine)
    }

    private var emptyTitle: String {
        if isSearching {
            return "没有找到相关卡片"
        }
        if scope == .recentlyForgotten {
            return "没有最近忘记的卡片"
        }
        return "这个卡组还没有卡片"
    }

    private var emptyMessage: String {
        if isSearching {
            return "换一个关键词试试。"
        }
        if scope == .recentlyForgotten {
            return "完成复习后，最近忘记的卡片会显示在这里。"
        }
        return "创建第一张卡片，然后开始复习。"
    }
}

private struct CardListRow: View {
    let card: MemoryCard
    let isSelected: Bool
    let showsDeckName: Bool
    let decks: [Deck]
    let onSelect: () -> Void
    let onMove: (UUID) -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 5) {
                Text(card.question)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                if showsDeckName {
                    Text(card.deck.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 5)
        }
        .buttonStyle(.plain)
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.14) : Color.clear)
        .contextMenu {
            Menu("移动到卡组") {
                ForEach(decks, id: \.id) { deck in
                    Button(deck.name) {
                        onMove(deck.id)
                    }
                    .disabled(card.deck.id == deck.id)
                }
            }

            Divider()

            Button("删除", systemImage: "trash", role: .destructive, action: onDelete)
        }
        .accessibilityLabel(showsDeckName ? "\(card.question)，卡组 \(card.deck.name)" : card.question)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct CardDetailView: View {
    let card: MemoryCard
    let onEdit: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack {
                    Text("卡片")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    Spacer()
                    Button("编辑", systemImage: "pencil", action: onEdit)
                        .accessibilityLabel("编辑当前卡片")
                }

                CardDetailSection(title: "问题", content: card.question, prominence: .question)
                CardDetailSection(title: "答案", content: card.answer, prominence: .answer)

                Divider()

                VStack(alignment: .leading, spacing: 9) {
                    DetailMetadataRow(title: "所属卡组", value: card.deck.name)
                    DetailMetadataRow(title: "上次复习", value: lastReviewedText)
                }
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(36)
        }
    }

    private var lastReviewedText: String {
        guard let date = card.lastReviewedAt else {
            return "尚未复习"
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

private enum CardDetailProminence {
    case question
    case answer
}

private struct CardDetailSection: View {
    let title: String
    let content: String
    let prominence: CardDetailProminence

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text(content)
                .font(font)
                .lineSpacing(prominence == .answer ? 4 : 2)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private var font: Font {
        switch prominence {
        case .question:
            return .system(.title2, design: .serif, weight: .medium)
        case .answer:
            return .system(.body, design: .serif)
        }
    }
}

private struct DetailMetadataRow: View {
    let title: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
                .foregroundStyle(.secondary)
                .frame(width: 72, alignment: .leading)
            Text(value)
                .foregroundStyle(.primary)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

private struct CardEditorView: View {
    @Binding var draft: CardDraft
    @FocusState private var focusedField: EditorField?

    let decks: [Deck]
    let isCreating: Bool
    let onCancel: () -> Void
    let onSave: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                HStack {
                    Text(isCreating ? "新建卡片" : "编辑卡片")
                        .font(.system(.title2, design: .serif, weight: .semibold))
                    Spacer()
                    Button("取消", action: onCancel)
                    Button("保存", action: onSave)
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!draft.normalized.isValid)
                }

                VStack(alignment: .leading, spacing: 9) {
                    Text("问题")
                        .font(.headline)
                    TextField("输入你想记住的问题", text: $draft.question, axis: .vertical)
                        .lineLimit(2...6)
                        .textFieldStyle(.roundedBorder)
                        .focused($focusedField, equals: .question)
                }

                VStack(alignment: .leading, spacing: 9) {
                    Text("答案")
                        .font(.headline)
                    ZStack(alignment: .topLeading) {
                        if draft.answer.isEmpty {
                            Text("输入答案")
                                .foregroundStyle(.tertiary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 9)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $draft.answer)
                            .font(.body)
                            .focused($focusedField, equals: .answer)
                            .scrollContentBackground(.hidden)
                            .padding(4)
                    }
                    .frame(minHeight: 180)
                    .background(Color.primary.opacity(0.045), in: .rect(cornerRadius: 7))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7)
                            .stroke(Color.secondary.opacity(0.23))
                    }
                }

                Picker("卡组", selection: $draft.deckID) {
                    ForEach(decks, id: \.id) { deck in
                        Text(deck.name).tag(deck.id)
                    }
                }
                .pickerStyle(.menu)

                Text("问题和答案均为必填项。内容仅保存为普通文本。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(36)
        }
        .onAppear {
            focusedField = .question
        }
        .tint(.indigo)
    }
}

private enum EditorField {
    case question
    case answer
}

private struct DeckEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @FocusState private var isNameFocused: Bool

    let request: DeckEditorRequest
    let onSave: (String) -> Bool

    init(request: DeckEditorRequest, onSave: @escaping (String) -> Bool) {
        self.request = request
        self.onSave = onSave
        _name = State(initialValue: request.initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text(request.kind == .create ? "新建卡组" : "重命名卡组")
                .font(.system(.title2, design: .serif, weight: .semibold))

            TextField("卡组名称", text: $name)
                .textFieldStyle(.roundedBorder)
                .focused($isNameFocused)
                .onSubmit(save)

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                Button("保存", action: save)
                    .buttonStyle(.borderedProminent)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: 360)
        .onAppear {
            isNameFocused = true
        }
    }

    private func save() {
        if onSave(name) {
            dismiss()
        }
    }
}
