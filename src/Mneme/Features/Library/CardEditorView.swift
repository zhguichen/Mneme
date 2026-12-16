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

    // 问题和答案均为必填普通文本；保存按钮在两者均非空时启用（Cmd+Return 快捷保存）。
    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)

                    VStack(alignment: .leading, spacing: 22) {
                        questionSection
                        answerSection
                        deckSection
                    }
                    .frame(maxWidth: 720, alignment: .leading)

                    Spacer(minLength: 0)
                }
                .padding(editorPadding)
            }
        }
        .background(MnemeTheme.canvasBackground)
        .defaultFocus($focusedField, .question)
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text(isCreating ? "新建卡片" : "编辑卡片")
                    .font(MnemeTheme.Typography.pageTitle)

                Spacer()

                Button("取消", action: onCancel)
                    .buttonStyle(.bordered)
                Button("保存", action: onSave)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!draft.normalized.isValid)
            }
            .padding(.horizontal, topBarHorizontalPadding)
            .padding(.vertical, 12)

            MnemeHairline()
        }
        .background(MnemeTheme.canvasBackground)
    }

    private var questionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("问题")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            MnemeInputContainer(isFocused: focusedField == .question) {
                TextField("输入你想记住的问题", text: $draft.question, axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(MnemeTheme.Typography.detailQuestion)
                    .lineSpacing(4)
                    .lineLimit(2...6)
                    .focused($focusedField, equals: .question)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
            }
        }
    }

    private var answerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("答案")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            MnemeInputContainer(isFocused: focusedField == .answer) {
                ZStack(alignment: .topLeading) {
                    if draft.answer.isEmpty {
                        Text("输入答案")
                            .font(MnemeTheme.Typography.detailAnswer)
                            .foregroundStyle(.tertiary)
                            .padding(.horizontal, 15)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $draft.answer)
                        .font(MnemeTheme.Typography.detailAnswer)
                        .lineSpacing(5)
                        .focused($focusedField, equals: .answer)
                        .scrollContentBackground(.hidden)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                }
                .frame(minHeight: 210)
            }
        }
    }

    private var deckSection: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return HStack(spacing: 12) {
            Text("卡组")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)

            Spacer()

            Picker("卡组", selection: $draft.deckID) {
                ForEach(decks, id: \.id) { deck in
                    Text(deck.name).tag(deck.id)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .accessibilityLabel("所属卡组")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(MnemeTheme.surface, in: shape)
        .overlay {
            shape.strokeBorder(MnemeTheme.border, lineWidth: 1)
        }
    }

    private var topBarHorizontalPadding: CGFloat {
#if os(macOS)
        20
#else
        16
#endif
    }

    private var editorPadding: CGFloat {
#if os(macOS)
        32
#else
        16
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
                .font(MnemeTheme.Typography.sheetTitle)

            MnemeInputContainer(isFocused: isNameFocused) {
                TextField("卡组名称", text: $name)
                    .textFieldStyle(.plain)
                    .focused($isNameFocused)
                    .onSubmit(save)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            }

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button("保存", action: save)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(24)
        .frame(width: editorWidth)
        .background(MnemeTheme.canvasBackground)
        .tint(MnemeTheme.accent)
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
