import SwiftData
import SwiftUI

struct CardBatchImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var selectedDeckID: UUID?
    @State private var notice: CardBatchImportNotice?
    @State private var isImporting = false

    let batch: CardBatchImport
    let decks: [Deck]

    init(batch: CardBatchImport, decks: [Deck], defaultDeckID: UUID?) {
        self.batch = batch
        self.decks = decks
        _selectedDeckID = State(initialValue: defaultDeckID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("文件内容") {
                    LabeledContent("卡片", value: batch.cards.count, format: .number)
                    Picker("目标卡组", selection: $selectedDeckID) {
                        Text("请选择").tag(nil as UUID?)
                        ForEach(decks, id: \.id) { deck in
                            Text(deck.name).tag(deck.id as UUID?)
                        }
                    }
                }

                CardBatchPreviewSection(cards: batch.cards)
            }
            .formStyle(.grouped)
            .navigationTitle("确认批量导入")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                    .disabled(isImporting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        beginImport()
                    } label: {
                        if isImporting {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("正在导入…")
                            }
                        } else {
                            Text("导入 \(batch.cards.count) 张卡片")
                        }
                    }
                    .disabled(selectedDeck == nil || isImporting)
                }
            }
        }
        .frame(minWidth: platformMinimumWidth, minHeight: platformMinimumHeight)
        .tint(MnemeTheme.accent)
        .interactiveDismissDisabled(isImporting)
        .alert(notice?.title ?? "", isPresented: noticeBinding) {
            Button("好") {
                let shouldDismiss = notice?.dismissesView == true
                notice = nil
                if shouldDismiss {
                    dismiss()
                }
            }
        } message: {
            Text(notice?.message ?? "")
        }
    }

    private var selectedDeck: Deck? {
        guard let selectedDeckID else {
            return nil
        }
        return decks.first(where: { $0.id == selectedDeckID })
    }

    private var noticeBinding: Binding<Bool> {
        Binding(
            get: { notice != nil },
            set: { isPresented in
                if !isPresented {
                    notice = nil
                }
            }
        )
    }

    private var platformMinimumWidth: CGFloat? {
#if os(macOS)
        520
#else
        nil
#endif
    }

    private var platformMinimumHeight: CGFloat? {
#if os(macOS)
        480
#else
        nil
#endif
    }

    private func beginImport() {
        guard let selectedDeck else {
            notice = CardBatchImportNotice(
                title: "请选择卡组",
                message: "需要先选择这些卡片要放入的卡组。",
                dismissesView: false
            )
            return
        }

        isImporting = true
        Task {
            await Task.yield()
            importCards(to: selectedDeck)
        }
    }

    private func importCards(to selectedDeck: Deck) {
        do {
            let importedCount = try CardBatchImportService.apply(
                batch,
                to: selectedDeck,
                in: modelContext
            )
            notice = CardBatchImportNotice(
                title: "导入完成",
                message: "已向“\(selectedDeck.name)”导入 \(importedCount) 张卡片。",
                dismissesView: true
            )
        } catch {
            notice = CardBatchImportNotice(
                title: "无法导入",
                message: error.localizedDescription,
                dismissesView: false
            )
        }
        isImporting = false
    }
}

private struct CardBatchPreviewSection: View {
    let cards: [CardBatchImport.CardRecord]

    var body: some View {
        Section {
            ForEach(cards) { card in
                VStack(alignment: .leading, spacing: 6) {
                    Text(card.question)
                        .font(MnemeTheme.Typography.listQuestion)
                        .lineSpacing(3)
                    Text(card.answer)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .lineSpacing(2)
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("卡片预览")
        } footer: {
            Text("所有内容都会作为新卡片导入；相同问答不会自动合并。")
        }
    }
}

private struct CardBatchImportNotice {
    let title: String
    let message: String
    let dismissesView: Bool
}
