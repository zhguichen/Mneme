import SwiftData
import SwiftUI

struct ReviewPresentation: Identifiable {
    let id: UUID
    let title: String
    let sourceDeckID: UUID?
    let cards: [ReviewCardSnapshot]

    init(title: String, sourceDeckID: UUID? = nil, cards: [ReviewCardSnapshot]) {
        id = UUID()
        self.title = title
        self.sourceDeckID = sourceDeckID
        self.cards = cards
    }
}

struct ReviewFlowView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var persistedCards: [MemoryCard]

    @State private var session: ReviewSession
    @State private var phase: ReviewPhase = .question
    @State private var showsExitConfirmation = false
    @State private var persistenceError: String?

    let presentation: ReviewPresentation
    let onExit: () -> Void
    let onReviewStillLearning: ([UUID]) -> Void

    init(
        presentation: ReviewPresentation,
        onExit: @escaping () -> Void,
        onReviewStillLearning: @escaping ([UUID]) -> Void
    ) {
        self.presentation = presentation
        self.onExit = onExit
        self.onReviewStillLearning = onReviewStillLearning
        _session = State(
            initialValue: ReviewSession(
                cards: presentation.cards,
                sourceDeckID: presentation.sourceDeckID
            )
        )
    }

    var body: some View {
        Group {
            if session.isComplete {
                ReviewResultView(
                    session: session,
                    onReviewStillLearning: {
                        onReviewStillLearning(session.stillLearningCardIDs)
                    },
                    onDone: onExit
                )
            } else if let item = session.currentItem {
                ReviewCardView(
                    title: presentation.title,
                    progressText: session.progressText,
                    card: item.card,
                    phase: phase,
                    onExit: { showsExitConfirmation = true },
                    onRevealAnswer: revealAnswer,
                    onForgotten: { evaluate(as: .forgotten) },
                    onRemembered: { evaluate(as: .remembered) }
                )
            }
        }
        .frame(minWidth: 760, minHeight: 560)
        .confirmationDialog("退出本次复习？", isPresented: $showsExitConfirmation) {
            Button("继续复习", role: .cancel) {}
            Button("退出", role: .destructive, action: onExit)
        } message: {
            Text("未完成的部分不会保留；已经作出的评价会保留。")
        }
        .alert("无法保存复习记录", isPresented: errorBinding) {
            Button("好") {
                persistenceError = nil
            }
        } message: {
            Text(persistenceError ?? "")
        }
        .onKeyPress(.space) {
            guard phase == .question, !session.isComplete else {
                return .ignored
            }
            revealAnswer()
            return .handled
        }
        .onKeyPress("1") {
            guard phase == .answer, !session.isComplete else {
                return .ignored
            }
            evaluate(as: .forgotten)
            return .handled
        }
        .onKeyPress("2") {
            guard phase == .answer, !session.isComplete else {
                return .ignored
            }
            evaluate(as: .remembered)
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard phase == .answer, !session.isComplete else {
                return .ignored
            }
            evaluate(as: .forgotten)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard phase == .answer, !session.isComplete else {
                return .ignored
            }
            evaluate(as: .remembered)
            return .handled
        }
        .onKeyPress(.escape) {
            guard !session.isComplete else {
                return .ignored
            }
            showsExitConfirmation = true
            return .handled
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { persistenceError != nil },
            set: { isPresented in
                if !isPresented {
                    persistenceError = nil
                }
            }
        )
    }

    private func revealAnswer() {
        withAnimation(.easeInOut(duration: 0.18)) {
            phase = .answer
        }
    }

    private func evaluate(as result: ReviewResult) {
        let evaluation: ReviewEvaluation?
        switch result {
        case .remembered:
            evaluation = session.markRemembered()
        case .forgotten:
            evaluation = session.markForgotten()
        }

        guard let evaluation else {
            return
        }

        switch evaluation {
        case let .remembered(cardID, _), let .forgottenAndScheduledForRetry(cardID), let .stillLearning(cardID):
            record(result, for: cardID)
        }

        withAnimation(.easeInOut(duration: 0.16)) {
            phase = .question
        }
    }

    private func record(_ result: ReviewResult, for cardID: UUID) {
        guard let card = persistedCards.first(where: { $0.id == cardID }) else {
            persistenceError = "找不到需要写入复习记录的卡片。"
            return
        }

        card.reviewCount += 1
        switch result {
        case .remembered:
            card.rememberedCount += 1
        case .forgotten:
            card.forgottenCount += 1
        }
        card.lastReviewedAt = .now
        card.lastReviewResult = result

        do {
            try modelContext.save()
        } catch {
            persistenceError = error.localizedDescription
        }
    }
}

private enum ReviewPhase: Equatable {
    case question
    case answer
}

private struct ReviewCardView: View {
    let title: String
    let progressText: String
    let card: ReviewCardSnapshot
    let phase: ReviewPhase
    let onExit: () -> Void
    let onRevealAnswer: () -> Void
    let onForgotten: () -> Void
    let onRemembered: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("退出复习", systemImage: "xmark") {
                    onExit()
                }
                .labelStyle(.titleAndIcon)
                .buttonStyle(.borderless)
                .accessibilityLabel("退出本次复习")

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(progressText)
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .accessibilityLabel("复习进度 \(progressText)")
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 24)

            Spacer(minLength: 36)

            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    Text(card.question)
                        .font(.system(.title, design: .serif, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if phase == .answer {
                        Divider()
                        Text(card.answer)
                            .font(.system(.title3, design: .serif))
                            .foregroundStyle(.secondary)
                            .lineSpacing(5)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .transition(.opacity)
                    }
                }
                .textSelection(.enabled)
                .frame(maxWidth: 680, alignment: .leading)
                .padding(.horizontal, 48)
                .padding(.vertical, 24)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(phase == .question ? "问题" : "问题与答案")

            Spacer(minLength: 24)

            if phase == .question {
                Button("显示答案") {
                    onRevealAnswer()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityHint("也可以按空格键显示答案")

                Text("Space 显示答案")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 12)
            } else {
                HStack(spacing: 16) {
                    Button("忘记") {
                        onForgotten()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .frame(minWidth: 136)
                    .accessibilityHint("也可以按 1 或左方向键")

                    Button("记得") {
                        onRemembered()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .frame(minWidth: 136)
                    .accessibilityHint("也可以按 2 或右方向键")
                }

                Text("1 忘记     2 记得")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .padding(.top, 12)
            }

            Spacer(minLength: 34)
        }
        .tint(.indigo)
    }
}

private struct ReviewResultView: View {
    let session: ReviewSession
    let onReviewStillLearning: () -> Void
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer()

            VStack(alignment: .leading, spacing: 28) {
                Text("本轮完成")
                    .font(.system(.largeTitle, design: .serif, weight: .medium))

                VStack(spacing: 14) {
                    ReviewResultRow(title: "首次记得", count: session.rememberedOnFirstAttempt)
                    ReviewResultRow(title: "再次出现后记得", count: session.rememberedAfterRetry)
                    ReviewResultRow(title: "仍需学习", count: session.stillLearning)
                }

                Text("共复习 \(session.originalCardCount) 张卡片")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: 420, alignment: .leading)

            Spacer().frame(height: 42)

            HStack(spacing: 16) {
                if session.stillLearning > 0 {
                    Button("复习仍需学习的卡片") {
                        onReviewStillLearning()
                    }
                    .buttonStyle(.bordered)
                }

                Button("完成") {
                    onDone()
                }
                .buttonStyle(.borderedProminent)
            }

            Spacer()
        }
        .padding(48)
        .tint(.indigo)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("本轮复习结果")
    }
}

private struct ReviewResultRow: View {
    let title: String
    let count: Int

    var body: some View {
        HStack {
            Text(title)
                .foregroundStyle(.secondary)
            Spacer()
            Text(count, format: .number)
                .font(.title3.monospacedDigit())
                .foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }
}
