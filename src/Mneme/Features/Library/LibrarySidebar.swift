import SwiftUI

struct LibrarySidebar: View {
    let selectedScope: LibraryScope
    let systemDeck: Deck?
    let userDecks: [Deck]
    let totalCardCount: Int
    let favoriteCount: Int
    let isSyncing: Bool
    let onSelectScope: (LibraryScope) -> Void
    let onSync: () -> Void
    let onCreateDeck: () -> Void
    let onRenameDeck: (Deck) -> Void
    let onDeleteDeck: (Deck) -> Void
    let onCreateCardInDeck: (Deck) -> Void
    let onStartStudy: (Deck) -> Void
    let onMoveDecks: (IndexSet, Int) -> Void

    init(
        decks: [Deck],
        totalCardCount: Int,
        favoriteCount: Int,
        selectedScope: LibraryScope,
        isSyncing: Bool,
        onSelectScope: @escaping (LibraryScope) -> Void,
        onSync: @escaping () -> Void,
        onCreateDeck: @escaping () -> Void,
        onRenameDeck: @escaping (Deck) -> Void,
        onDeleteDeck: @escaping (Deck) -> Void,
        onCreateCardInDeck: @escaping (Deck) -> Void,
        onStartStudy: @escaping (Deck) -> Void,
        onMoveDecks: @escaping (IndexSet, Int) -> Void
    ) {
        self.selectedScope = selectedScope
        systemDeck = decks.first(where: { $0.isSystemDeck })
        userDecks = decks.filter { !$0.isSystemDeck }
        self.totalCardCount = totalCardCount
        self.favoriteCount = favoriteCount
        self.isSyncing = isSyncing
        self.onSelectScope = onSelectScope
        self.onSync = onSync
        self.onCreateDeck = onCreateDeck
        self.onRenameDeck = onRenameDeck
        self.onDeleteDeck = onDeleteDeck
        self.onCreateCardInDeck = onCreateCardInDeck
        self.onStartStudy = onStartStudy
        self.onMoveDecks = onMoveDecks
    }

    var body: some View {
        List {
            Section("资料库") {
                SidebarRow(
                    title: "全部卡片",
                    systemImage: selectedScope == .allCards ? "rectangle.stack.fill" : "rectangle.stack",
                    count: totalCardCount,
                    isSelected: selectedScope == .allCards,
                    action: { onSelectScope(.allCards) }
                )

                SidebarRow(
                    title: "收藏",
                    systemImage: selectedScope == .favorites ? "star.fill" : "star",
                    count: favoriteCount,
                    isSelected: selectedScope == .favorites,
                    action: { onSelectScope(.favorites) }
                )
            }

            Section("卡组") {
                if let systemDeck {
                    DeckSidebarRow(
                        deck: systemDeck,
                        isSelected: selectedScope == .deck(systemDeck.id),
                        onSelect: { onSelectScope(.deck(systemDeck.id)) },
                        onCreateCard: { onCreateCardInDeck(systemDeck) },
                        onStartStudy: { onStartStudy(systemDeck) },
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
                        onStartStudy: { onStartStudy(deck) },
                        onRename: { onRenameDeck(deck) },
                        onDelete: { onDeleteDeck(deck) }
                    )
                }
                .onMove(perform: onMoveDecks)
            }

            Section {
                Button(action: onCreateDeck) {
                    HStack(spacing: 10) {
                        Image(systemName: "folder.badge.plus")
                            .font(.subheadline)
                            .foregroundStyle(MnemeTheme.accent)
                            .frame(width: 18, alignment: .center)

                        Text("新建卡组")
                            .font(.body)
                            .foregroundStyle(MnemeTheme.accent)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, sidebarRowVerticalPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
                .listRowBackground(Color.clear)
                .keyboardShortcut("n", modifiers: [.command, .shift])
                .accessibilityLabel("新建卡组")
            }

#if os(iOS)
            Section("云同步") {
                Button(action: onSync) {
                    HStack(spacing: 12) {
                        Label("同步手机和电脑", systemImage: "arrow.triangle.2.circlepath")
                        Spacer(minLength: 12)
                        if isSyncing {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                }
                .disabled(isSyncing)
                .accessibilityLabel(isSyncing ? "正在同步" : "同步手机和电脑资料库")
                .accessibilityHint("连接云服务器并合并已保存的资料库内容")
            }

            Section("资料库文件") {
                DataTransferToolbarButton(defaultDeckID: defaultDeckID)
            }
#endif
        }
        .listStyle(.sidebar)
    }

    private var defaultDeckID: UUID? {
        switch selectedScope {
        case let .deck(deckID):
            deckID
        case .allCards, .favorites:
            systemDeck?.id
        }
    }

    private var sidebarRowVerticalPadding: CGFloat {
#if os(macOS)
        6
#else
        8
#endif
    }
}

private struct SidebarRow: View {
    @Environment(\.accessibilityReduceMotion) private var accessibilityReduceMotion
    @State private var isHovered = false

    let title: String
    let systemImage: String
    let count: Int?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? MnemeTheme.accent : .secondary)
                    .frame(width: 18, alignment: .center)

                Text(title)
                    .font(.body.weight(isSelected ? .medium : .regular))
                    .foregroundStyle(isSelected ? MnemeTheme.accent : .primary)
                    .lineLimit(1)

                Spacer(minLength: 10)

                if let count {
                    Text(count, format: .number)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(isSelected ? MnemeTheme.accent.opacity(0.85) : .secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, verticalPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowBackground, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(accessibilityReduceMotion ? nil : .easeOut(duration: 0.14), value: isHovered)
        .listRowInsets(EdgeInsets(top: 2, leading: 10, bottom: 2, trailing: 10))
        .listRowBackground(Color.clear)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var rowBackground: Color {
        if isSelected {
            return MnemeTheme.accentSoft
        }
        return isHovered ? Color.primary.opacity(0.045) : .clear
    }

    private var verticalPadding: CGFloat {
#if os(macOS)
        6
#else
        8
#endif
    }
}

private struct DeckSidebarRow: View {
    let deck: Deck
    let isSelected: Bool
    let onSelect: () -> Void
    let onCreateCard: () -> Void
    let onStartStudy: () -> Void
    let onRename: () -> Void
    let onDelete: () -> Void

    var body: some View {
        SidebarRow(
            title: deck.name,
            systemImage: iconName,
            count: deck.cards.count,
            isSelected: isSelected,
            action: onSelect
        )
        .contextMenu {
            Button("开始学习", systemImage: "play.fill", action: onStartStudy)
                .disabled(deck.cards.isEmpty)
            Button("新建卡片", systemImage: "plus", action: onCreateCard)

            if !deck.isSystemDeck {
                Divider()
                Button("重命名", systemImage: "pencil", action: onRename)
                Button("删除", systemImage: "trash", role: .destructive, action: onDelete)
            }
        }
    }

    private var iconName: String {
        if deck.isSystemDeck {
            return isSelected ? "tray.fill" : "tray"
        }
        return isSelected ? "books.vertical.fill" : "books.vertical"
    }
}
