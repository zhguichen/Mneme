import SwiftUI

struct CardDetailView: View {
    let card: MemoryCard
    let onBack: () -> Void
    let onEdit: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                HStack {
                    Button("返回卡片列表", systemImage: "chevron.backward", action: onBack)
                        .buttonStyle(.borderless)
                        .accessibilityHint("返回当前卡组的卡片列表")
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
            .padding(contentPadding)
        }
    }

    private var contentPadding: CGFloat {
#if os(macOS)
        36
#else
        20
#endif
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
