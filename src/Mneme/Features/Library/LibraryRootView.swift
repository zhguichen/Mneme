import SwiftData
import SwiftUI

struct LibraryRootView: View {
    private let studyPreferences = StudyPreferences()

    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\Deck.sortOrder), SortDescriptor(\Deck.createdAt)]) private var decks: [Deck]
    @Query(sort: [SortDescriptor(\MemoryCard.updatedAt, order: .reverse)]) private var allCards: [MemoryCard]
    @Query(sort: [SortDescriptor(\SyncTombstone.deletedAt)]) private var syncTombstones: [SyncTombstone]

    @State private var selectedScope: LibraryScope = .allCards
    @State private var selectedCardID: UUID?
    @State private var searchText = ""
    @State private var cardSortOption: CardSortOption = .updatedAt
    @State private var editorMode: CardEditorMode = .none
    @State private var cardDraft = CardDraft()
    @State private var originalDraft: CardDraft?
    @State private var pendingNavigation: LibraryNavigationRequest?
    @State private var showsUnsavedChangesDialog = false
    @State private var deckEditorRequest: DeckEditorRequest?
    @State private var deckPendingDeletion: UUID?
    @State private var deckAwaitingPermanentDeletion: UUID?
    @State private var cardPendingDeletion: UUID?
    @State private var cardIDsPendingBatchDeletion: [UUID] = []
    @State private var persistenceError: String?
    @State private var isSyncing = false
    @State private var syncSuccessMessage: String?
    @State private var syncError: String?
    @State private var studySetupRequest: StudySetupRequest?
    @State private var studyPresentation: StudyPresentation?
    @State private var preferredCompactColumn: NavigationSplitViewColumn = .sidebar

    init() {}

    var body: some View {
        ZStack {
            if let presentation = studyPresentation {
                ReviewFlowView(
                    presentation: presentation,
                    onExit: finishStudy
                )
                .id(presentation.id)
                .transition(.opacity)
            } else {
                libraryContent
                    .transition(.opacity)
            }
        }
    }

    private var libraryContent: some View {
        NavigationSplitView(preferredCompactColumn: $preferredCompactColumn) {
            LibrarySidebar(
                decks: decks,
                favoriteCount: allCards.filter(\.isFavorite).count,
                selectedScope: selectedScope,
                isSyncing: isSyncing,
                onSelectScope: { requestNavigation(.selectScope($0)) },
                onSync: synchronizeLibrary,
                onCreateDeck: { deckEditorRequest = .create },
                onRenameDeck: { deck in deckEditorRequest = .rename(deck) },
                onDeleteDeck: requestDeckDeletion,
                onCreateCardInDeck: { deck in requestNewCard(in: deck.id) },
                onStartStudy: { deck in requestNavigation(.startStudy(.deck(deck.id))) },
                onMoveDecks: moveDecks
            )
            .navigationTitle("Mneme")
            .navigationSplitViewColumnWidth(min: 190, ideal: 220, max: 300)
        } detail: {
            workspaceContent
        }
        .navigationSplitViewStyle(.balanced)
        .toolbar {
#if os(macOS)
            ToolbarItem(placement: .secondaryAction) {
                Button(action: synchronizeLibrary) {
                    if isSyncing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("同步", systemImage: "arrow.triangle.2.circlepath")
                    }
                }
                .disabled(isSyncing)
                .accessibilityLabel(isSyncing ? "正在同步" : "同步手机和电脑资料库")
                .accessibilityHint("连接云服务器并合并已保存的资料库内容")
            }
#endif
            ToolbarItem(placement: .secondaryAction) {
                DataTransferToolbarButton(defaultDeckID: defaultDeckID)
            }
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
        .sheet(item: $studySetupRequest) { request in
            StudySetupView(
                request: request,
                preferences: studyPreferences,
                onStart: { configuration in
                    startStudy(from: request, configuration: configuration)
                }
            )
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
        .confirmationDialog("删除已选择的卡片？", isPresented: batchCardDeletionBinding) {
            Button("删除", role: .destructive) {
                deleteCards(cardIDsPendingBatchDeletion)
                cardIDsPendingBatchDeletion.removeAll()
            }
            Button("取消", role: .cancel) {
                cardIDsPendingBatchDeletion.removeAll()
            }
        } message: {
            Text(batchCardDeletionMessage)
        }
        .alert("无法完成操作", isPresented: errorBinding) {
            Button("好") {
                persistenceError = nil
            }
        } message: {
            Text(persistenceError ?? "")
        }
        .alert("同步完成", isPresented: syncSuccessBinding) {
            Button("好") {
                syncSuccessMessage = nil
            }
        } message: {
            Text(syncSuccessMessage ?? "")
        }
        .alert("同步失败", isPresented: syncErrorBinding) {
            Button("重试") {
                syncError = nil
                synchronizeLibrary()
            }
            Button("取消", role: .cancel) {
                syncError = nil
            }
        } message: {
            Text(syncError ?? "")
        }
    }

    @ViewBuilder
    private var workspaceContent: some View {
        switch editorMode {
        case .none:
            CardListColumn(
                scope: selectedScope,
                title: title(for: selectedScope),
                searchText: searchText,
                sortOption: $cardSortOption,
                selectedCardID: selectedCardID,
                decks: decks,
                onSelectCard: { requestNavigation(.selectCard($0)) },
                onCreateCard: { requestNewCard() },
                onStartStudy: { requestNavigation(.startStudy(selectedScope)) },
                onMoveCard: moveCard,
                onMoveCards: moveCards,
                onRequestDeleteCard: { cardPendingDeletion = $0 },
                onRequestDeleteCards: requestBatchCardDeletion
            )
            .searchable(text: $searchText, prompt: "搜索全部卡片")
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
                    onBack: { requestNavigation(.selectCard(nil)) },
                    onEdit: beginEditingSelectedCard
                )
            } else {
                CardListColumn(
                    scope: selectedScope,
                    title: title(for: selectedScope),
                    searchText: searchText,
                    sortOption: $cardSortOption,
                    selectedCardID: nil,
                    decks: decks,
                    onSelectCard: { requestNavigation(.selectCard($0)) },
                    onCreateCard: { requestNewCard() },
                    onStartStudy: { requestNavigation(.startStudy(selectedScope)) },
                    onMoveCard: moveCard,
                    onMoveCards: moveCards,
                    onRequestDeleteCard: { cardPendingDeletion = $0 },
                    onRequestDeleteCards: requestBatchCardDeletion
                )
                .searchable(text: $searchText, prompt: "搜索全部卡片")
            }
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

    private var batchCardDeletionBinding: Binding<Bool> {
        Binding(
            get: { !cardIDsPendingBatchDeletion.isEmpty },
            set: { isPresented in
                if !isPresented {
                    cardIDsPendingBatchDeletion.removeAll()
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

    private var syncSuccessBinding: Binding<Bool> {
        Binding(
            get: { syncSuccessMessage != nil },
            set: { isPresented in
                if !isPresented {
                    syncSuccessMessage = nil
                }
            }
        )
    }

    private var syncErrorBinding: Binding<Bool> {
        Binding(
            get: { syncError != nil },
            set: { isPresented in
                if !isPresented {
                    syncError = nil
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

    private var batchCardDeletionMessage: String {
        "将删除 \(cardIDsPendingBatchDeletion.count) 张卡片，此操作无法恢复。"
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
            preferredCompactColumn = .detail
        case let .selectCard(cardID):
            selectedCardID = cardID
            editorMode = cardID == nil ? .none : .viewing
            originalDraft = nil
        case let .newCard(deckID):
            selectedCardID = nil
            cardDraft = CardDraft(deckID: deckID)
            originalDraft = nil
            editorMode = .creating
            preferredCompactColumn = .detail
        case let .startStudy(scope):
            prepareStudy(for: scope)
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
            if selectedCard.deck.id != deck.id {
                selectedCard.move(to: deck)
            }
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

        let deletedAt = Date.now
        do {
            try MnemeArchiveService.recordDeletion(
                of: .deck,
                recordID: deck.id,
                at: deletedAt,
                in: modelContext
            )
            if !retainingCards {
                for card in deck.cards {
                    try MnemeArchiveService.recordDeletion(
                        of: .card,
                        recordID: card.id,
                        at: deletedAt,
                        in: modelContext
                    )
                }
            }
        } catch {
            modelContext.rollback()
            persistenceError = error.localizedDescription
            return
        }

        if retainingCards {
            for card in deck.cards {
                card.move(to: systemDeck, now: deletedAt)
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
        card.move(to: destinationDeck)
        guard saveChanges() else {
            return
        }

        if case let .deck(selectedDeckID) = selectedScope, selectedDeckID == previousDeckID {
            selectedCardID = nil
            editorMode = .none
        }
    }

    private func moveCards(_ cardIDs: [UUID], to deckID: UUID) {
        guard let destinationDeck = decks.first(where: { $0.id == deckID }) else {
            return
        }

        let cardIDSet = Set(cardIDs)
        let cardsToMove = allCards.filter { cardIDSet.contains($0.id) && $0.deck.id != destinationDeck.id }
        guard !cardsToMove.isEmpty else {
            return
        }

        let previousDeckIDs = Set(cardsToMove.map { $0.deck.id })
        for card in cardsToMove {
            card.move(to: destinationDeck)
        }
        guard saveChanges() else {
            return
        }

        if case let .deck(selectedDeckID) = selectedScope, previousDeckIDs.contains(selectedDeckID) {
            selectedCardID = nil
            editorMode = .none
        }
    }

    private func requestBatchCardDeletion(_ cardIDs: [UUID]) {
        let existingCardIDs = Set(allCards.map(\.id))
        cardIDsPendingBatchDeletion = cardIDs.filter { cardID in
            existingCardIDs.contains(cardID)
        }
    }

    private func deleteCard(_ cardID: UUID) {
        guard let card = allCards.first(where: { $0.id == cardID }) else {
            return
        }
        do {
            try MnemeArchiveService.recordDeletion(
                of: .card,
                recordID: card.id,
                in: modelContext
            )
        } catch {
            modelContext.rollback()
            persistenceError = error.localizedDescription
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

    private func deleteCards(_ cardIDs: [UUID]) {
        let cardIDSet = Set(cardIDs)
        let cardsToDelete = allCards.filter { cardIDSet.contains($0.id) }
        guard !cardsToDelete.isEmpty else {
            return
        }

        let deletedAt = Date.now
        do {
            for card in cardsToDelete {
                try MnemeArchiveService.recordDeletion(
                    of: .card,
                    recordID: card.id,
                    at: deletedAt,
                    in: modelContext
                )
            }
        } catch {
            modelContext.rollback()
            persistenceError = error.localizedDescription
            return
        }

        for card in cardsToDelete {
            modelContext.delete(card)
        }
        guard saveChanges() else {
            return
        }

        if let selectedCardID, cardIDSet.contains(selectedCardID) {
            self.selectedCardID = nil
            editorMode = .none
        }
    }

    private func prepareStudy(for scope: LibraryScope) {
        let cards: [MemoryCard]
        let title: String

        switch scope {
        case .allCards:
            cards = cardSortOption.sorted(allCards)
            title = "全部卡片"
        case .favorites:
            cards = cardSortOption.sorted(allCards.filter(\.isFavorite))
            title = "收藏"
        case let .deck(deckID):
            guard let deck = decks.first(where: { $0.id == deckID }) else {
                return
            }
            cards = cardSortOption.sorted(allCards.filter { $0.deck.id == deckID })
            title = deck.name
        }

        guard !cards.isEmpty else {
            return
        }

        studySetupRequest = StudySetupRequest(
            title: title,
            cards: cards.map {
                ReviewCardSnapshot(
                    cardID: $0.id,
                    question: $0.question,
                    answer: $0.answer,
                    deckName: $0.deck.name,
                    isFavorite: $0.isFavorite
                )
            },
            showsDeckName: scope == .allCards
        )
    }

    private func startStudy(
        from request: StudySetupRequest,
        configuration: StudyConfiguration
    ) {
        withAnimation(studyTransitionAnimation) {
            studyPresentation = StudyPresentation(
                title: request.title,
                cards: request.cards,
                showsDeckName: request.showsDeckName,
                configuration: configuration
            )
        }
    }

    private func finishStudy() {
        withAnimation(studyTransitionAnimation) {
            studyPresentation = nil
        }
    }

    private func synchronizeLibrary() {
        guard !isSyncing else {
            return
        }
        guard !hasUnsavedChanges else {
            syncError = "当前卡片有尚未保存的修改。请先保存或放弃修改，再重新同步。"
            return
        }

        isSyncing = true
        Task {
            do {
                let result = try await MnemeSyncService.synchronize(
                    decks: decks,
                    cards: allCards,
                    tombstones: syncTombstones,
                    in: modelContext
                )
                try repairSelectionAfterSync()
                syncSuccessMessage = "云端同步完成。\(result.summary)"
            } catch {
                syncError = error.localizedDescription
            }
            isSyncing = false
        }
    }

    private func repairSelectionAfterSync() throws {
        let synchronizedDecks = try modelContext.fetch(FetchDescriptor<Deck>())
        let synchronizedCards = try modelContext.fetch(FetchDescriptor<MemoryCard>())
        let availableDeckIDs = Set(synchronizedDecks.map(\.id))
        let availableCardIDs = Set(synchronizedCards.map(\.id))

        if case let .deck(deckID) = selectedScope, !availableDeckIDs.contains(deckID) {
            selectedScope = .allCards
            selectedCardID = nil
            editorMode = .none
        }
        if let selectedCardID, !availableCardIDs.contains(selectedCardID) {
            self.selectedCardID = nil
            editorMode = .none
        }
    }

    private var studyTransitionAnimation: Animation? {
        accessibilityReduceMotion ? nil : .easeInOut(duration: 0.22)
    }

    @discardableResult
    private func saveChanges() -> Bool {
        do {
            try modelContext.saveOrRollback()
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
        case .favorites:
            return "收藏"
        case let .deck(deckID):
            return decks.first(where: { $0.id == deckID })?.name ?? "卡组"
        }
    }
}
