import SwiftUI

struct LibrarySidebar: View {
    let selectedScope: LibraryScope
    let systemDeck: Deck?
    let userDecks: [Deck]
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
                    systemImage: "rectangle.stack",
                    count: nil,
                    isSelected: selectedScope == .allCards,
                    action: { onSelectScope(.allCards) }
                )

                SidebarRow(
                    title: "收藏",
                    systemImage: "star",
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
                Button("新建卡组", systemImage: "folder.badge.plus") {
                    onCreateDeck()
                }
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
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .listRowBackground(isSelected ? Color.accentColor.opacity(0.16) : Color.clear)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
            systemImage: deck.isSystemDeck ? "tray" : "books.vertical",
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
}
