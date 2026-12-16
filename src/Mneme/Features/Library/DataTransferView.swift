import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DataTransferToolbarButton: View {
    @State private var showsDataTransfer = false

    let defaultDeckID: UUID?

    init(defaultDeckID: UUID? = nil) {
        self.defaultDeckID = defaultDeckID
    }

    var body: some View {
        Button("导入或导出", systemImage: "arrow.up.arrow.down") {
            showsDataTransfer = true
        }
        .accessibilityLabel("导入或导出数据")
        .sheet(isPresented: $showsDataTransfer) {
            DataTransferView(defaultDeckID: defaultDeckID)
        }
    }
}

private enum PendingImportSheet: Identifiable {
    case archive(id: UUID, archive: MnemeArchive)
    case cardBatch(id: UUID, batch: CardBatchImport)

    var id: UUID {
        switch self {
        case let .archive(id, _), let .cardBatch(id, _):
            id
        }
    }
}

private struct TransferNotice: Identifiable {
    let id = UUID()
    let title: String
    let message: String
}

private enum FileImportKind {
    case archive
    case cardBatch

    var allowedContentTypes: [UTType] {
        switch self {
        case .archive:
            [.mnemeArchive]
        case .cardBatch:
            [.json]
        }
    }
}

struct DataTransferView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: [SortDescriptor(\Deck.sortOrder), SortDescriptor(\Deck.createdAt)]) private var decks: [Deck]
    @Query(sort: [SortDescriptor(\MemoryCard.createdAt)]) private var cards: [MemoryCard]
    @Query(sort: [SortDescriptor(\SyncTombstone.deletedAt)]) private var tombstones: [SyncTombstone]

    @State private var exportDocument: MnemeArchiveDocument?
    @State private var showsExporter = false
    @State private var fileImportKind = FileImportKind.archive
    @State private var showsFileImporter = false
    @State private var pendingImportSheet: PendingImportSheet?
    @State private var notice: TransferNotice?
    @State private var isReadingArchive = false
    @State private var isReadingCardBatch = false

    let defaultDeckID: UUID?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(action: prepareExport) {
                        Label("导出资料库", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                } header: {
                    Text("导出")
                } footer: {
                    Text("生成一个包含全部已保存卡组、卡片和上次复习时间的 .mneme 文件；编辑器中尚未保存的草稿不会导出。")
                }

                Section {
                    Button {
                        beginFileImport(.archive)
                    } label: {
                        Label("选择 Mneme 文件", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(isReadingArchive)

                    if isReadingArchive {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在读取文件…")
                                .foregroundStyle(.secondary)
                        }
                    }
                } header: {
                    Text("导入资料库")
                } footer: {
                    Text("读取完成后，可选择按卡片标识合并，或明确替换当前资料库。")
                }

                Section {
                    Button {
                        beginFileImport(.cardBatch)
                    } label: {
                        Label("选择问答 JSON", systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    }
                    .disabled(isReadingCardBatch)

                    if isReadingCardBatch {
                        HStack(spacing: 10) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在读取问答…")
                                .foregroundStyle(.secondary)
                        }
                    }

                    DisclosureGroup("查看 JSON 格式") {
                        let codeShape = RoundedRectangle(cornerRadius: 8, style: .continuous)
                        Text(verbatim: Self.cardBatchJSONExample)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(MnemeTheme.inputSurface, in: codeShape)
                            .overlay {
                                codeShape.strokeBorder(MnemeTheme.border, lineWidth: 1)
                            }
                            .padding(.vertical, 4)
                    }
                } header: {
                    Text("批量导入卡片")
                } footer: {
                    Text("读取并校验问答后，可选择一个目标卡组；所有内容都会作为新卡片导入。")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("资料库文件")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: platformMinimumWidth, minHeight: platformMinimumHeight)
        .tint(MnemeTheme.accent)
        .fileExporter(
            isPresented: $showsExporter,
            document: exportDocument,
            contentType: .mnemeArchive,
            defaultFilename: "Mneme资料库.mneme"
        ) { result in
            switch result {
            case .success:
                notice = TransferNotice(title: "导出完成", message: "Mneme 资料库文件已经保存。")
            case let .failure(error):
                notice = TransferNotice(title: "无法导出", message: error.localizedDescription)
            }
            exportDocument = nil
        }
        .fileImporter(
            isPresented: $showsFileImporter,
            allowedContentTypes: fileImportKind.allowedContentTypes,
            allowsMultipleSelection: false,
            onCompletion: handleFileImport
        )
        .sheet(item: $pendingImportSheet) { sheet in
            switch sheet {
            case let .archive(_, archive):
                ImportPreviewView(archive: archive, onImport: performArchiveImport)
            case let .cardBatch(_, batch):
                CardBatchImportView(
                    batch: batch,
                    decks: decks,
                    defaultDeckID: defaultDeckID
                )
            }
        }
        .alert(notice?.title ?? "", isPresented: noticeBinding) {
            Button("好") {
                notice = nil
            }
        } message: {
            Text(notice?.message ?? "")
        }
    }

    private var platformMinimumWidth: CGFloat? {
#if os(macOS)
        440
#else
        nil
#endif
    }

    private var platformMinimumHeight: CGFloat? {
#if os(macOS)
        360
#else
        nil
#endif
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

    private static let cardBatchJSONExample = """
    {
      "cards": [
        {"question": "问题", "answer": "答案"}
      ]
    }
    """

    private func prepareExport() {
        do {
            let archive = try MnemeArchiveService.makeArchive(
                decks: decks,
                cards: cards,
                tombstones: tombstones
            )
            exportDocument = MnemeArchiveDocument(archive: archive)
            showsExporter = true
        } catch {
            notice = TransferNotice(title: "无法导出", message: error.localizedDescription)
        }
    }

    private func beginFileImport(_ kind: FileImportKind) {
        fileImportKind = kind
        showsFileImporter = true
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch fileImportKind {
        case .archive:
            readArchiveImport(result)
        case .cardBatch:
            readCardBatchImport(result)
        }
    }

    private func readArchiveImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else {
                return
            }
            isReadingArchive = true
            Task {
                do {
                    let archive = try await Task.detached(priority: .userInitiated) {
                        let hasSecurityScope = url.startAccessingSecurityScopedResource()
                        defer {
                            if hasSecurityScope {
                                url.stopAccessingSecurityScopedResource()
                            }
                        }
                        let data = try Data(contentsOf: url, options: .mappedIfSafe)
                        return try MnemeArchive.decoded(from: data)
                    }.value
                    pendingImportSheet = .archive(id: UUID(), archive: archive)
                } catch {
                    notice = TransferNotice(title: "无法读取文件", message: error.localizedDescription)
                }
                isReadingArchive = false
            }
        case let .failure(error):
            notice = TransferNotice(title: "无法读取文件", message: error.localizedDescription)
        }
    }

    private func readCardBatchImport(_ result: Result<[URL], Error>) {
        switch result {
        case let .success(urls):
            guard let url = urls.first else {
                return
            }
            isReadingCardBatch = true
            Task {
                do {
                    let batch = try await Task.detached(priority: .userInitiated) {
                        let hasSecurityScope = url.startAccessingSecurityScopedResource()
                        defer {
                            if hasSecurityScope {
                                url.stopAccessingSecurityScopedResource()
                            }
                        }
                        let data = try Data(contentsOf: url, options: .mappedIfSafe)
                        return try CardBatchImport.decoded(from: data)
                    }.value
                    pendingImportSheet = .cardBatch(id: UUID(), batch: batch)
                } catch {
                    notice = TransferNotice(title: "无法读取问答", message: error.localizedDescription)
                }
                isReadingCardBatch = false
            }
        case let .failure(error):
            notice = TransferNotice(title: "无法读取问答", message: error.localizedDescription)
        }
    }

    private func performArchiveImport(_ archive: MnemeArchive, mode: MnemeImportMode) -> Bool {
        do {
            let result = try MnemeArchiveService.apply(archive, mode: mode, to: modelContext)
            let message: String
            switch mode {
            case .merge:
                message = result.summary
            case .replace:
                message = "已载入 \(result.insertedDecks) 个卡组和 \(result.insertedCards) 张卡片。"
            }
            pendingImportSheet = nil
            notice = TransferNotice(title: "导入完成", message: message)
            return true
        } catch {
            notice = TransferNotice(title: "无法导入", message: error.localizedDescription)
            return false
        }
    }
}

private struct ImportPreviewView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var showsReplaceConfirmation = false

    let archive: MnemeArchive
    let onImport: (MnemeArchive, MnemeImportMode) -> Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("文件内容") {
                    LabeledContent("卡组", value: archive.decks.count, format: .number)
                    LabeledContent("卡片", value: archive.cards.count, format: .number)
                    LabeledContent("导出时间") {
                        Text(archive.exportedAt, format: .dateTime.year().month().day().hour().minute())
                    }
                }

                Section {
                    Button("合并到当前资料库", systemImage: "arrow.triangle.merge") {
                        if onImport(archive, .merge) {
                            dismiss()
                        }
                    }
                    .frame(minHeight: 44)

                    Button("替换当前资料库", systemImage: "arrow.clockwise", role: .destructive) {
                        showsReplaceConfirmation = true
                    }
                    .frame(minHeight: 44)
                } footer: {
                    Text("合并会保留本机独有内容，并按更新时间更新相同标识的记录。")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("确认导入")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
            }
        }
        .frame(minWidth: platformMinimumWidth, minHeight: platformMinimumHeight)
        .tint(MnemeTheme.accent)
        .alert("替换当前资料库？", isPresented: $showsReplaceConfirmation) {
            Button("替换全部", role: .destructive) {
                if onImport(archive, .replace) {
                    dismiss()
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前全部卡组和卡片会被文件内容替换。此操作无法撤销。")
        }
    }

    private var platformMinimumWidth: CGFloat? {
#if os(macOS)
        440
#else
        nil
#endif
    }

    private var platformMinimumHeight: CGFloat? {
#if os(macOS)
        360
#else
        nil
#endif
    }
}
