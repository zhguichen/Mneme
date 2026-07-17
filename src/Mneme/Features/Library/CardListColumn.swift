import SwiftData
import SwiftUI

struct CardListColumn: View {
    @Query private var cards: [MemoryCard]
    @Binding private var sortOption: CardSortOption

    let scope: LibraryScope
    let title: String
    let searchText: String
    let selectedCardID: UUID?
    let decks: [Deck]
    let onSelectCard: (UUID) -> Void
    let onCreateCard: () -> Void
    let onStartStudy: () -> Void
    let onMoveCard: (UUID, UUID) -> Void
    let onRequestDeleteCard: (UUID) -> Void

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
        onRequestDeleteCard: @escaping (UUID) -> Void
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
        self.onRequestDeleteCard = onRequestDeleteCard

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
                showsReviewAction: searchText.isEmpty && scope.canReview,
                onCreateCard: onCreateCard,
                onStartStudy: onStartStudy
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
                .listStyle(.plain)
            }
        }
    }
}

private struct CardListHeader: View {
    let title: String
    let count: Int
    @Binding var sortOption: CardSortOption
    let showsReviewAction: Bool
    let onCreateCard: () -> Void
    let onStartStudy: () -> Void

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

            Picker(selection: $sortOption) {
                ForEach(CardSortOption.allCases) { option in
                    Text(option.title).tag(option)
                }
            } label: {
                Label("排序", systemImage: "arrow.up.arrow.down")
            }
            .pickerStyle(.menu)
            .controlSize(.small)
            .accessibilityLabel("卡片排序方式")

            if showsReviewAction {
                Button("开始学习", systemImage: "play.fill", action: onStartStudy)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                    .keyboardShortcut("r", modifiers: .command)
                    .disabled(count == 0)
                    .accessibilityLabel("设置并开始学习当前卡组")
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
        return "这个卡组还没有卡片"
    }

    private var emptyMessage: String {
        if isSearching {
            return "换一个关键词试试。"
        }
        return "创建第一张卡片，然后开始学习。"
    }
}

private struct CardListRow: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @State private var isHovered = false

    let card: MemoryCard
    let isSelected: Bool
    let showsDeckName: Bool
    let decks: [Deck]
    let onSelect: () -> Void
    let onMove: (UUID) -> Void
    let onDelete: () -> Void

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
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

                Spacer(minLength: 8)

                Image(systemName: "chevron.forward")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .opacity(isHovered ? 1 : 0.55)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .contentShape(.rect(cornerRadius: 10))
        }
        .buttonStyle(CardRowButtonStyle(reducesMotion: accessibilityReduceMotion))
        .background(cardBackground, in: .rect(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(cardBorder, lineWidth: isSelected ? 1.5 : 1)
        }
        .contentShape(.rect(cornerRadius: 10))
        .onHover { isHovered = $0 }
        .animation(accessibilityReduceMotion ? nil : .easeOut(duration: 0.15), value: isHovered)
        .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14))
        .listRowSeparator(.hidden)
        .listRowBackground(Color.clear)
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
        .accessibilityHint("打开卡片详情")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var cardBackground: Color {
        if isSelected {
            return Color.accentColor.opacity(0.14)
        }
        return Color.primary.opacity(isHovered ? 0.065 : 0.025)
    }

    private var cardBorder: Color {
        if isSelected {
            return Color.accentColor.opacity(0.65)
        }
        return Color.primary.opacity(isHovered ? 0.28 : 0.14)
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
