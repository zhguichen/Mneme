import SwiftData
import SwiftUI

struct CardListColumn: View {
    @Query private var cards: [MemoryCard]
    @Binding private var sortOption: CardSortOption
    @State private var isSelectionMode = false
    @State private var selectedCardIDs: Set<UUID> = []

    let scope: LibraryScope
    let title: String
    let searchText: String
    let selectedCardID: UUID?
    let decks: [Deck]
    let onSelectCard: (UUID) -> Void
    let onCreateCard: () -> Void
    let onStartStudy: () -> Void
    let onMoveCard: (UUID, UUID) -> Void
    let onMoveCards: ([UUID], UUID) -> Void
    let onRequestDeleteCard: (UUID) -> Void
    let onRequestDeleteCards: ([UUID]) -> Void

    init(
        scope: LibraryScope,
        title: String,
        searchText: String,
        sortOption: Binding<CardSortOption>,
        selectedCardID: UUID?,
        decks: [Deck],
        onSelectCard: @escaping (UUID) -> Void,
        onCreateCard: @escaping () -> Void,
        onStartStudy: @escaping () -> Void,
        onMoveCard: @escaping (UUID, UUID) -> Void,
        onMoveCards: @escaping ([UUID], UUID) -> Void,
        onRequestDeleteCard: @escaping (UUID) -> Void,
        onRequestDeleteCards: @escaping ([UUID]) -> Void
    ) {
        self.scope = scope
        self.title = title
        self.searchText = searchText
        _sortOption = sortOption
        self.selectedCardID = selectedCardID
        self.decks = decks
        self.onSelectCard = onSelectCard
        self.onCreateCard = onCreateCard
        self.onStartStudy = onStartStudy
        self.onMoveCard = onMoveCard
        self.onMoveCards = onMoveCards
        self.onRequestDeleteCard = onRequestDeleteCard
        self.onRequestDeleteCards = onRequestDeleteCards

        let sort = sortOption.wrappedValue.descriptors
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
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
            case .favorites:
                _cards = Query(
                    filter: #Predicate<MemoryCard> { card in
                        card.isFavorite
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
                sortOption: $sortOption,
                showsReviewAction: searchText.isEmpty,
                onStartStudy: onStartStudy,
                isSelectionMode: $isSelectionMode,
                canSelect: !cards.isEmpty,
                onCancelSelection: clearSelection
            )

            if cards.isEmpty {
                CardListEmptyState(
                    isSearching: !searchText.isEmpty,
                    scope: scope,
                    onCreateCard: onCreateCard
                )
            } else {
                if isSelectionMode {
                    BatchSelectionBar(
                        selectedCount: selectedCardIDs.count,
                        visibleCount: cards.count,
                        decks: decks,
                        selectedDeckID: selectedSingleDeckID,
                        onSelectAll: selectAllVisibleCards,
                        onClearSelection: clearSelectedCards,
                        onMove: moveSelectedCards,
                        onDelete: requestSelectedCardDeletion
                    )
                }

                List {
                    ForEach(cards, id: \.id) { card in
                        CardListRow(
                            card: card,
                            isSelected: selectedCardID == card.id,
                            isSelectionMode: isSelectionMode,
                            isMarkedForBatch: selectedCardIDs.contains(card.id),
                            showsDeckName: !searchText.isEmpty || scope == .allCards || scope == .favorites,
                            decks: decks,
                            onSelect: { handleCardSelection(card.id) },
                            onMove: { onMoveCard(card.id, $0) },
                            onDelete: { onRequestDeleteCard(card.id) }
                        )
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .contentMargins(.vertical, 6, for: .scrollContent)
            }
        }
        .background(MnemeTheme.canvasBackground)
        .onChange(of: cards.map(\.id)) { _, visibleCardIDs in
            selectedCardIDs.formIntersection(Set(visibleCardIDs))
            if visibleCardIDs.isEmpty {
                isSelectionMode = false
            }
        }
        .onChange(of: isSelectionMode) { _, isSelectionMode in
            if !isSelectionMode {
                selectedCardIDs.removeAll()
            }
        }
    }

    private var selectedSingleDeckID: UUID? {
        let selectedDeckIDs = Set(cards.filter { selectedCardIDs.contains($0.id) }.map { $0.deck.id })
        guard selectedDeckIDs.count == 1 else {
            return nil
        }
        return selectedDeckIDs.first
    }

    private func handleCardSelection(_ cardID: UUID) {
        if isSelectionMode {
            toggleBatchSelection(for: cardID)
        } else {
            onSelectCard(cardID)
        }
    }

    private func toggleBatchSelection(for cardID: UUID) {
        if selectedCardIDs.contains(cardID) {
            selectedCardIDs.remove(cardID)
        } else {
            selectedCardIDs.insert(cardID)
        }
    }

    private func selectAllVisibleCards() {
        selectedCardIDs = Set(cards.map(\.id))
    }

    private func clearSelection() {
        clearSelectedCards()
        isSelectionMode = false
    }

    private func clearSelectedCards() {
        selectedCardIDs.removeAll()
    }

    private func orderedSelectedCardIDs() -> [UUID] {
        cards.map(\.id).filter { selectedCardIDs.contains($0) }
    }

    private func moveSelectedCards(to deckID: UUID) {
        let cardIDs = orderedSelectedCardIDs()
        guard !cardIDs.isEmpty else {
            return
        }
        onMoveCards(cardIDs, deckID)
        clearSelection()
    }

    private func requestSelectedCardDeletion() {
        let cardIDs = orderedSelectedCardIDs()
        guard !cardIDs.isEmpty else {
            return
        }
        onRequestDeleteCards(cardIDs)
    }
}

private struct CardListHeader: View {
    let title: String
    let count: Int
    @Binding var sortOption: CardSortOption
    let showsReviewAction: Bool
    let onStartStudy: () -> Void
    @Binding var isSelectionMode: Bool
    let canSelect: Bool
    let onCancelSelection: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(MnemeTheme.Typography.pageTitle)
                    Text("\(count) 张卡片")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 12)

                sortControl
                    .controlSize(.small)
                    .accessibilityLabel("卡片排序方式")

                Button(isSelectionMode ? "完成选择" : "选择", systemImage: isSelectionMode ? "checkmark.circle" : "checklist") {
                    if isSelectionMode {
                        onCancelSelection()
                    } else {
                        isSelectionMode = true
                    }
                }
                .cardListHeaderControlLabelStyle()
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(!canSelect)
                .accessibilityLabel(isSelectionMode ? "完成批量选择" : "批量选择卡片")

                // 新建卡片入口已由窗口主工具栏（Cmd+N）、侧边栏右键菜单与空状态提供。
                if showsReviewAction {
                    Button("开始学习", systemImage: "play.fill", action: onStartStudy)
                        .cardListHeaderControlLabelStyle()
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                        .keyboardShortcut("r", modifiers: .command)
                        .disabled(count == 0)
                        .accessibilityLabel("设置并开始学习当前列表")
                }
            }
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 14)

            MnemeHairline()
        }
        .background(MnemeTheme.canvasBackground)
    }

    private var horizontalPadding: CGFloat {
#if os(macOS)
        20
#else
        16
#endif
    }

    @ViewBuilder
    private var sortControl: some View {
#if os(macOS)
        Picker(selection: $sortOption) {
            ForEach(CardSortOption.allCases) { option in
                Text(option.title).tag(option)
            }
        } label: {
            Label("排序", systemImage: "arrow.up.arrow.down")
        }
        .pickerStyle(.menu)
#else
        Menu {
            ForEach(CardSortOption.allCases) { option in
                Button(option.title) {
                    sortOption = option
                }
            }
        } label: {
            Label("排序", systemImage: "arrow.up.arrow.down")
                .labelStyle(.iconOnly)
        }
#endif
    }
}

private extension View {
    @ViewBuilder
    func cardListHeaderControlLabelStyle() -> some View {
#if os(macOS)
        labelStyle(.titleAndIcon)
#else
        labelStyle(.iconOnly)
#endif
    }
}

private struct BatchSelectionBar: View {
    let selectedCount: Int
    let visibleCount: Int
    let decks: [Deck]
    let selectedDeckID: UUID?
    let onSelectAll: () -> Void
    let onClearSelection: () -> Void
    let onMove: (UUID) -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text("\(selectedCount) 张已选择")
                    .font(.callout.weight(.medium).monospacedDigit())
                    .foregroundStyle(.secondary)

                Spacer()

                Button("全选", systemImage: "checkmark.circle") {
                    onSelectAll()
                }
                .disabled(selectedCount == visibleCount)
                .accessibilityLabel("选择当前列表中的全部卡片")

                Button("清除", systemImage: "xmark.circle") {
                    onClearSelection()
                }
                .disabled(selectedCount == 0)
                .accessibilityLabel("清除批量选择")

                Menu {
                    ForEach(decks, id: \.id) { deck in
                        Button(deck.name) {
                            onMove(deck.id)
                        }
                        .disabled(selectedCount == 0 || selectedDeckID == deck.id)
                    }
                } label: {
                    Label("移动到", systemImage: "folder")
                }
                .disabled(selectedCount == 0)
                .accessibilityLabel("将已选择卡片移动到另一个卡组")

                Button("删除", systemImage: "trash", role: .destructive) {
                    onDelete()
                }
                .disabled(selectedCount == 0)
                .accessibilityLabel("删除已选择卡片")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 10)

            MnemeHairline()
        }
        .background(MnemeTheme.accentSoft)
    }

    private var horizontalPadding: CGFloat {
#if os(macOS)
        20
#else
        16
#endif
    }
}

private struct CardListEmptyState: View {
    let isSearching: Bool
    let scope: LibraryScope
    let onCreateCard: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(MnemeTheme.accentSoft)
                    .frame(width: 56, height: 56)

                Image(systemName: isSearching ? "magnifyingglass" : "rectangle.stack.badge.plus")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(MnemeTheme.accent)
            }
            .accessibilityHidden(true)

            VStack(spacing: 6) {
                Text(emptyTitle)
                    .font(MnemeTheme.Typography.sheetTitle)
                Text(emptyMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            if !isSearching {
                Button("新建卡片", action: onCreateCard)
                    .buttonStyle(.borderedProminent)
                    .padding(.top, 4)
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
        switch scope {
        case .favorites:
            return "还没有收藏的卡片"
        case .allCards:
            return "还没有卡片"
        case .deck:
            return "这个卡组还没有卡片"
        }
    }

    private var emptyMessage: String {
        if isSearching {
            return "换一个关键词试试。"
        }
        if scope == .favorites {
            return "在学习时收藏较难的卡片，然后集中学习。"
        }
        return "创建第一张卡片，然后开始学习。"
    }
}

private struct CardListRow: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var isHovered = false

    let card: MemoryCard
    let isSelected: Bool
    let isSelectionMode: Bool
    let isMarkedForBatch: Bool
    let showsDeckName: Bool
    let decks: [Deck]
    let onSelect: () -> Void
    let onMove: (UUID) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            cardButton
                .frame(maxWidth: 820)
            Spacer(minLength: 0)
        }
        .listRowInsets(rowInsets)
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
    }

    private var cardButton: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return Button(action: onSelect) {
            HStack(spacing: 14) {
                if isSelectionMode {
                    Image(systemName: isMarkedForBatch ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isMarkedForBatch ? MnemeTheme.accent : .secondary)
                        .accessibilityHidden(true)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(card.question)
                        .font(MnemeTheme.Typography.listQuestion)
                        .foregroundStyle(.primary)
                        .lineSpacing(3)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)

                    if showsDeckName {
                        Label(card.deck.name, systemImage: "folder")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 8)

                if card.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.caption)
                        .foregroundStyle(MnemeTheme.favorite)
                        .accessibilityLabel("已收藏")
                }

                if !isSelectionMode {
                    Image(systemName: "chevron.forward")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .opacity(isHovered ? 1 : 0.55)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 13)
            .contentShape(shape)
        }
        .buttonStyle(CardRowButtonStyle(reducesMotion: accessibilityReduceMotion))
        .background(cardBackground, in: shape)
        .overlay {
            shape.strokeBorder(cardBorder, lineWidth: isSelected || isMarkedForBatch ? 1.5 : 1)
        }
        .shadow(color: cardShadow, radius: 4, y: 1)
        .contentShape(shape)
        .onHover { isHovered = $0 }
        .animation(accessibilityReduceMotion ? nil : .easeOut(duration: 0.15), value: isHovered)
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
        .accessibilityLabel(accessibilityTitle)
        .accessibilityHint(isSelectionMode ? "切换批量选择状态" : "打开卡片详情")
        .accessibilityAddTraits(accessibilityTraits)
    }

    private var rowInsets: EdgeInsets {
#if os(macOS)
        EdgeInsets(top: 5, leading: 20, bottom: 5, trailing: 20)
#else
        EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16)
#endif
    }

    private var cardBackground: Color {
        if isMarkedForBatch || isSelected {
            return MnemeTheme.accentSoft
        }
        return isHovered ? MnemeTheme.surfaceHover : MnemeTheme.surface
    }

    private var cardBorder: Color {
        if isMarkedForBatch || isSelected {
            return MnemeTheme.accentBorder
        }
        return isHovered ? MnemeTheme.borderStrong : MnemeTheme.border
    }

    private var cardShadow: Color {
        colorScheme == .light ? Color.black.opacity(isHovered ? 0.05 : 0.025) : .clear
    }

    private var accessibilityTraits: AccessibilityTraits {
        isSelected || isMarkedForBatch ? .isSelected : []
    }

    private var accessibilityTitle: String {
        let favoriteText = card.isFavorite ? "，已收藏" : ""
        if showsDeckName {
            return "\(card.question)，卡组 \(card.deck.name)\(favoriteText)"
        }
        return "\(card.question)\(favoriteText)"
    }
}

private struct CardRowButtonStyle: ButtonStyle {
    let reducesMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed ? 0.995 : 1)
            .animation(
                reducesMotion ? nil : .easeOut(duration: 0.08),
                value: configuration.isPressed
            )
    }
}
