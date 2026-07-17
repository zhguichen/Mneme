import SwiftUI

struct CardDraft: Equatable {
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

enum DeckEditorKind: Equatable {
    case create
    case rename
}

struct DeckEditorRequest: Identifiable {
    let id = UUID()
    let kind: DeckEditorKind
    let deckID: UUID?
    let initialName: String

    static let create = DeckEditorRequest(kind: .create, deckID: nil, initialName: "")

    static func rename(_ deck: Deck) -> DeckEditorRequest {
        DeckEditorRequest(kind: .rename, deckID: deck.id, initialName: deck.name)
    }
}

struct CardEditorView: View {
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
            .padding(editorPadding)
        }
        .defaultFocus($focusedField, .question)
        .tint(.indigo)
    }

    private var editorPadding: CGFloat {
#if os(macOS)
        36
#else
        20
#endif
    }
}

private enum EditorField {
    case question
    case answer
}

struct DeckEditorSheet: View {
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
        .frame(width: editorWidth)
        .defaultFocus($isNameFocused, true)
    }

    private var editorWidth: CGFloat? {
#if os(macOS)
        360
#else
        nil
#endif
    }

    private func save() {
        if onSave(name) {
            dismiss()
        }
    }
}
