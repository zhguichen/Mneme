import SwiftUI

struct CardDetailView: View {
    let card: MemoryCard
    let onBack: () -> Void
    let onEdit: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            topBar

            ScrollView {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)

                    VStack(alignment: .leading, spacing: 18) {
                        readingFolio
                        metadataStrip
                    }
                    .frame(maxWidth: 720, alignment: .leading)

                    Spacer(minLength: 0)
                }
                .padding(contentPadding)
            }
        }
        .background(MnemeTheme.canvasBackground)
    }

    private var topBar: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button("返回卡片列表", systemImage: "chevron.backward", action: onBack)
                    .buttonStyle(.borderless)
                    .accessibilityHint("返回当前卡组的卡片列表")

                Spacer()

                if card.isFavorite {
                    Image(systemName: "star.fill")
                        .font(.subheadline)
                        .foregroundStyle(MnemeTheme.favorite)
                        .accessibilityLabel("已收藏")
                }

                Button("编辑", systemImage: "pencil", action: onEdit)
                    .buttonStyle(.bordered)
                    .detailEditControlSize()
                    .keyboardShortcut("e", modifiers: .command)
                    .accessibilityLabel("编辑当前卡片")
            }
            .padding(.horizontal, topBarHorizontalPadding)
            .padding(.vertical, 12)

            MnemeHairline()
        }
        .background(MnemeTheme.canvasBackground)
    }

    private var readingFolio: some View {
        VStack(alignment: .leading, spacing: 24) {
            Text(card.question)
                .font(MnemeTheme.Typography.detailQuestion)
                .foregroundStyle(.primary)
                .lineSpacing(5)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("问题：\(card.question)")

            MnemeAnswerDivider()

            Text(card.answer)
                .font(MnemeTheme.Typography.detailAnswer)
                .foregroundStyle(.primary)
                .lineSpacing(7)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("答案：\(card.answer)")
        }
        .padding(folioPadding)
        .mnemeFolioSurface(cornerRadius: 14)
    }

    private var metadataStrip: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 20) {
                deckMetadataLabel
                reviewedMetadataLabel
            }

            VStack(alignment: .leading, spacing: 8) {
                deckMetadataLabel
                reviewedMetadataLabel
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    private var deckMetadataLabel: some View {
        Label(card.deck.name, systemImage: "folder")
            .accessibilityLabel("所属卡组：\(card.deck.name)")
    }

    private var reviewedMetadataLabel: some View {
        Label(lastReviewedText, systemImage: "clock")
            .accessibilityLabel("上次复习：\(lastReviewedText)")
    }

    private var topBarHorizontalPadding: CGFloat {
#if os(macOS)
        20
#else
        16
#endif
    }

    private var folioPadding: CGFloat {
#if os(macOS)
        32
#else
        22
#endif
    }

    private var contentPadding: CGFloat {
#if os(macOS)
        32
#else
        16
#endif
    }

    private var lastReviewedText: String {
        guard let date = card.lastReviewedAt else {
            return "尚未复习"
        }
        return date.formatted(date: .abbreviated, time: .omitted)
    }
}

private extension View {
    @ViewBuilder
    func detailEditControlSize() -> some View {
#if os(macOS)
        controlSize(.small)
#else
        self
#endif
    }
}
