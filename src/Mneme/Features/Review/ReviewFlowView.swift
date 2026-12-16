import SwiftData
import SwiftUI

struct StudyPresentation: Identifiable {
    let id = UUID()
    let title: String
    let cards: [ReviewCardSnapshot]
    let showsDeckName: Bool
    let configuration: StudyConfiguration

    init(
        title: String,
        cards: [ReviewCardSnapshot],
        showsDeckName: Bool,
        configuration: StudyConfiguration
    ) {
        self.title = title
        self.cards = configuration.orderedCards(cards)
        self.showsDeckName = showsDeckName
        self.configuration = configuration
    }
}

struct ReviewFlowView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var persistedCards: [MemoryCard]

    @State private var persistenceError = ""
    @State private var showsPersistenceError = false

    let presentation: StudyPresentation
    let onExit: () -> Void

    var body: some View {
        Group {
            switch presentation.configuration.mode {
            case .selfReview:
                SelfReviewFlowView(
                    presentation: presentation,
                    onExit: onExit,
                    onCardCompleted: recordCompletion,
                    onCardEdited: saveCardEdit,
                    onFavoriteChanged: saveFavoriteChange
                )
            case .automaticMemory:
                AutomaticMemoryFlowView(
                    presentation: presentation,
                    onExit: onExit,
                    onCardCompleted: recordCompletion,
                    onCardEdited: saveCardEdit,
                    onFavoriteChanged: saveFavoriteChange
                )
            }
        }
        .alert("无法保存卡片更改", isPresented: $showsPersistenceError) {
            Button("好") {
                persistenceError = ""
            }
        } message: {
            Text(persistenceError)
        }
    }

    private func recordCompletion(for cardID: UUID) -> Bool {
        guard let card = persistedCards.first(where: { $0.id == cardID }) else {
            persistenceError = "找不到需要更新时间的卡片。"
            showsPersistenceError = true
            return false
        }

        card.lastReviewedAt = .now

        do {
            try modelContext.saveOrRollback()
            return true
        } catch {
            persistenceError = error.localizedDescription
            showsPersistenceError = true
            return false
        }
    }

    private func saveCardEdit(_ editedCard: ReviewCardSnapshot) throws {
        guard let card = persistedCards.first(where: { $0.id == editedCard.id }) else {
            throw ReviewPersistenceError.cardNotFound
        }

        guard card.question != editedCard.question || card.answer != editedCard.answer else {
            return
        }
        card.question = editedCard.question
        card.answer = editedCard.answer
        card.updatedAt = .now

        try modelContext.saveOrRollback()
    }

    private func saveFavoriteChange(for cardID: UUID, isFavorite: Bool) -> Bool {
        guard let card = persistedCards.first(where: { $0.id == cardID }) else {
            persistenceError = "找不到需要更新收藏状态的卡片。"
            showsPersistenceError = true
            return false
        }

        card.setFavorite(isFavorite)

        do {
            try modelContext.saveOrRollback()
            return true
        } catch {
            persistenceError = error.localizedDescription
            showsPersistenceError = true
            return false
        }
    }
}

private enum ReviewPersistenceError: LocalizedError {
    case cardNotFound

    var errorDescription: String? {
        switch self {
        case .cardNotFound:
            return "找不到需要保存的卡片。"
        }
    }
}

private enum SelfReviewChoice {
    case remembered
    case forgotten
}

private enum SelfReviewPhase: Equatable {
    case question
    case answer
}

private struct SelfReviewFlowView: View {
    @State private var session: ReviewSession
    @State private var phase: SelfReviewPhase = .question
    @State private var showsExitConfirmation = false
    @State private var editingCard: ReviewCardSnapshot?
    @FocusState private var isReviewFocused: Bool

    let presentation: StudyPresentation
    let onExit: () -> Void
    let onCardCompleted: (UUID) -> Bool
    let onCardEdited: (ReviewCardSnapshot) throws -> Void
    let onFavoriteChanged: (UUID, Bool) -> Bool

    init(
        presentation: StudyPresentation,
        onExit: @escaping () -> Void,
        onCardCompleted: @escaping (UUID) -> Bool,
        onCardEdited: @escaping (ReviewCardSnapshot) throws -> Void,
        onFavoriteChanged: @escaping (UUID, Bool) -> Bool
    ) {
        self.presentation = presentation
        self.onExit = onExit
        self.onCardCompleted = onCardCompleted
        self.onCardEdited = onCardEdited
        self.onFavoriteChanged = onFavoriteChanged
        _session = State(
            initialValue: ReviewSession(
                cards: presentation.cards,
                shuffle: false
            )
        )
    }

    var body: some View {
        Group {
            if session.isComplete {
                StudyCompletionView(
                    title: "自主复习完成",
                    cardCount: session.originalCardCount,
                    onDone: onExit
                )
            } else if let item = session.currentItem {
                StudyCardView(
                    title: presentation.title,
                    progressText: session.progressText,
                    card: item.card,
                    showsDeckName: presentation.showsDeckName,
                    showsAnswer: phase == .answer,
                    canReturnToPreviousCard: session.canReturnToPreviousCard,
                    onPreviousCard: returnToPreviousCard,
                    onEditCard: { editingCard = item.card },
                    onFavoriteChange: { setFavorite(for: item.card, isFavorite: $0) },
                    onExit: { showsExitConfirmation = true }
                ) {
                    SelfReviewActionBar(
                        phase: phase,
                        onRevealAnswer: revealAnswer,
                        onForgotten: { evaluate(as: .forgotten) },
                        onRemembered: { evaluate(as: .remembered) }
                    )
                }
                .id(item.id)
            }
        }
        .frame(minWidth: StudyLayout.minimumWidth, minHeight: StudyLayout.minimumHeight)
        .focusable(interactions: .edit)
        .focused($isReviewFocused)
        .defaultFocus($isReviewFocused, true)
        .confirmationDialog("退出本次自主复习？", isPresented: $showsExitConfirmation) {
            Button("继续复习", role: .cancel) {}
            Button("退出", role: .destructive, action: onExit)
        } message: {
            Text("本轮进度不会保留；已经完成卡片的上次复习日期会保留。")
        }
        .sheet(item: $editingCard) { card in
            ReviewCardEditorSheet(card: card, onSave: saveEditedCard)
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

    private func revealAnswer() {
        guard phase == .question else {
            return
        }
        phase = .answer
    }

    private func evaluate(as choice: SelfReviewChoice) {
        let completedCardID: UUID?
        switch choice {
        case .remembered:
            completedCardID = session.markRemembered()
        case .forgotten:
            completedCardID = session.markForgotten()
        }
        phase = .question

        if let completedCardID {
            _ = onCardCompleted(completedCardID)
        }
    }

    private func returnToPreviousCard() {
        guard session.returnToPreviousCard() else {
            return
        }
        phase = .question
    }

    private func saveEditedCard(_ card: ReviewCardSnapshot) throws {
        try onCardEdited(card)
        session.updateCard(card)
    }

    private func setFavorite(for card: ReviewCardSnapshot, isFavorite: Bool) {
        guard onFavoriteChanged(card.id, isFavorite) else {
            return
        }
        session.updateFavorite(for: card.id, isFavorite: isFavorite)
    }
}

private struct AutomaticMemoryFlowView: View {
    @Environment(\.scenePhase) private var scenePhase

    @State private var session: AutomaticMemorySession
    @State private var isPaused = false
    @State private var hasStarted = false
    @State private var showsExitConfirmation = false
    @State private var editingCard: ReviewCardSnapshot?
    @State private var resumesAfterEditing = false
    @State private var resumesAfterExitConfirmation = false
    @State private var remainingDuration: Duration
    @State private var countdownStartedAt: ContinuousClock.Instant?
    @State private var visualDeadline: Date?
    @State private var timerGeneration = 0
    @FocusState private var isReviewFocused: Bool

    let presentation: StudyPresentation
    let onExit: () -> Void
    let onCardCompleted: (UUID) -> Bool
    let onCardEdited: (ReviewCardSnapshot) throws -> Void
    let onFavoriteChanged: (UUID, Bool) -> Bool

    init(
        presentation: StudyPresentation,
        onExit: @escaping () -> Void,
        onCardCompleted: @escaping (UUID) -> Bool,
        onCardEdited: @escaping (ReviewCardSnapshot) throws -> Void,
        onFavoriteChanged: @escaping (UUID, Bool) -> Bool
    ) {
        self.presentation = presentation
        self.onExit = onExit
        self.onCardCompleted = onCardCompleted
        self.onCardEdited = onCardEdited
        self.onFavoriteChanged = onFavoriteChanged
        _session = State(initialValue: AutomaticMemorySession(cards: presentation.cards))
        _remainingDuration = State(
            initialValue: .seconds(presentation.configuration.questionDuration)
        )
    }

    var body: some View {
        Group {
            if session.isComplete {
                StudyCompletionView(
                    title: "自动记忆完成",
                    cardCount: presentation.cards.count,
                    onDone: onExit
                )
            } else if let card = session.currentCard {
                StudyCardView(
                    title: presentation.title,
                    progressText: session.progressText,
                    card: card,
                    showsDeckName: presentation.showsDeckName,
                    showsAnswer: session.phase == .answer,
                    canReturnToPreviousCard: session.canReturnToPreviousCard,
                    onPreviousCard: returnToPreviousCard,
                    onEditCard: { requestEdit(card) },
                    onFavoriteChange: { setFavorite(for: card, isFavorite: $0) },
                    onExit: requestExit
                ) {
                    AutomaticMemoryActionBar(
                        phase: session.phase,
                        isPaused: isPaused,
                        visualDeadline: visualDeadline,
                        pausedRemainingSeconds: remainingDuration.timeInterval,
                        onTogglePause: togglePause,
                        onAdvance: performPhaseAction
                    )
                }
                .id(card.id)
            }
        }
        .frame(minWidth: StudyLayout.minimumWidth, minHeight: StudyLayout.minimumHeight)
        .focusable(interactions: .edit)
        .focused($isReviewFocused)
        .defaultFocus($isReviewFocused, true)
        .confirmationDialog("退出本次自动记忆？", isPresented: $showsExitConfirmation) {
            Button("继续记忆", role: .cancel) {}
            Button("退出", role: .destructive) {
                resumesAfterExitConfirmation = false
                onExit()
            }
        } message: {
            Text("当前位置不会保留；已经完成卡片的上次复习日期会保留。")
        }
        .sheet(item: $editingCard, onDismiss: finishEditing) { card in
            ReviewCardEditorSheet(card: card, onSave: saveEditedCard)
        }
        .onKeyPress(.escape) {
            guard !session.isComplete else {
                return .ignored
            }
            requestExit()
            return .handled
        }
        .onAppear {
            guard !hasStarted else {
                return
            }
            hasStarted = true
            scheduleCountdown()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                pauseCountdown()
            }
        }
        .onChange(of: showsExitConfirmation) { wasPresented, isPresented in
            guard wasPresented, !isPresented, resumesAfterExitConfirmation else {
                return
            }
            resumesAfterExitConfirmation = false
            resumeCountdown()
        }
        .task(id: timerGeneration) {
            await waitForCountdown()
        }
    }

    private var phaseDuration: Duration {
        switch session.phase {
        case .question:
            return .seconds(presentation.configuration.questionDuration)
        case .answer:
            return .seconds(presentation.configuration.answerDuration)
        }
    }

    private func waitForCountdown() async {
        guard hasStarted, !isPaused, !session.isComplete else {
            return
        }

        let scheduledGeneration = timerGeneration
        let scheduledCardID = session.currentCard?.id
        let scheduledPhase = session.phase
        let delay = remainingDuration

        do {
            try await ContinuousClock().sleep(for: delay)
        } catch {
            return
        }

        guard scheduledGeneration == timerGeneration,
              scheduledCardID == session.currentCard?.id,
              scheduledPhase == session.phase,
              !isPaused else {
            return
        }
        performPhaseAction()
    }

    private func performPhaseAction() {
        guard !session.isComplete else {
            return
        }

        let wasPaused = isPaused
        timerGeneration += 1
        countdownStartedAt = nil
        visualDeadline = nil

        let completedCardID = session.advance()
        var canContinue = true
        if let completedCardID {
            canContinue = onCardCompleted(completedCardID)
        }

        guard !session.isComplete else {
            isPaused = true
            remainingDuration = .zero
            return
        }

        remainingDuration = phaseDuration
        if wasPaused || !canContinue {
            isPaused = true
        } else {
            isPaused = false
            scheduleCountdown()
        }
    }

    private func togglePause() {
        if isPaused {
            resumeCountdown()
        } else {
            pauseCountdown()
        }
    }

    private func pauseCountdown() {
        guard !isPaused, !session.isComplete else {
            return
        }

        if let countdownStartedAt {
            let elapsed = countdownStartedAt.duration(to: ContinuousClock().now)
            remainingDuration = elapsed < remainingDuration ? remainingDuration - elapsed : .zero
        }
        isPaused = true
        countdownStartedAt = nil
        visualDeadline = nil
        timerGeneration += 1
    }

    private func resumeCountdown() {
        guard isPaused, !session.isComplete else {
            return
        }
        isPaused = false
        scheduleCountdown()
    }

    private func scheduleCountdown() {
        guard !isPaused, !session.isComplete else {
            return
        }
        countdownStartedAt = ContinuousClock().now
        visualDeadline = Date().addingTimeInterval(remainingDuration.timeInterval)
        timerGeneration += 1
    }

    private func requestExit() {
        resumesAfterExitConfirmation = !isPaused
        pauseCountdown()
        showsExitConfirmation = true
    }

    private func returnToPreviousCard() {
        guard session.returnToPreviousCard() else {
            return
        }
        remainingDuration = phaseDuration
        countdownStartedAt = nil
        visualDeadline = nil
        timerGeneration += 1
        if !isPaused {
            scheduleCountdown()
        }
    }

    private func requestEdit(_ card: ReviewCardSnapshot) {
        resumesAfterEditing = !isPaused
        pauseCountdown()
        editingCard = card
    }

    private func saveEditedCard(_ card: ReviewCardSnapshot) throws {
        try onCardEdited(card)
        session.updateCard(card)
    }

    private func setFavorite(for card: ReviewCardSnapshot, isFavorite: Bool) {
        guard onFavoriteChanged(card.id, isFavorite) else {
            return
        }
        session.updateFavorite(for: card.id, isFavorite: isFavorite)
    }

    private func finishEditing() {
        guard resumesAfterEditing else {
            return
        }
        resumesAfterEditing = false
        resumeCountdown()
    }
}

private struct StudyCardView<Actions: View>: View {
    let title: String
    let progressText: String
    let card: ReviewCardSnapshot
    let showsDeckName: Bool
    let showsAnswer: Bool
    let canReturnToPreviousCard: Bool
    let onPreviousCard: () -> Void
    let onEditCard: () -> Void
    let onFavoriteChange: (Bool) -> Void
    let onExit: () -> Void
    @ViewBuilder let actions: Actions

    init(
        title: String,
        progressText: String,
        card: ReviewCardSnapshot,
        showsDeckName: Bool,
        showsAnswer: Bool,
        canReturnToPreviousCard: Bool,
        onPreviousCard: @escaping () -> Void,
        onEditCard: @escaping () -> Void,
        onFavoriteChange: @escaping (Bool) -> Void,
        onExit: @escaping () -> Void,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.progressText = progressText
        self.card = card
        self.showsDeckName = showsDeckName
        self.showsAnswer = showsAnswer
        self.canReturnToPreviousCard = canReturnToPreviousCard
        self.onPreviousCard = onPreviousCard
        self.onEditCard = onEditCard
        self.onFavoriteChange = onFavoriteChange
        self.onExit = onExit
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar

            Spacer(minLength: 24)

            ScrollView {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)

                    readingFolio
                        .frame(maxWidth: 700)

                    Spacer(minLength: 0)
                }
                .padding(.horizontal, StudyLayout.contentHorizontalPadding)
                .padding(.vertical, 16)
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(showsAnswer ? "问题与答案" : "问题")

            Spacer(minLength: 20)

            bottomDock
        }
        .background(MnemeTheme.canvasBackground)
        .tint(MnemeTheme.accent)
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button("退出学习", systemImage: "xmark", action: onExit)
                .studyControlLabelStyle()
                .buttonStyle(.borderless)
                .frame(minWidth: StudyLayout.sideControlMinWidth, alignment: .leading)
                .accessibilityLabel("退出本次学习")

            Spacer(minLength: 8)

            VStack(alignment: .center, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Text(progressText)
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("学习进度 \(progressText)")
            }

            Spacer(minLength: 8)

            Button(
                card.isFavorite ? "取消收藏" : "收藏",
                systemImage: card.isFavorite ? "star.fill" : "star"
            ) {
                onFavoriteChange(!card.isFavorite)
            }
            .studyControlLabelStyle()
            .buttonStyle(.borderless)
            .foregroundStyle(card.isFavorite ? MnemeTheme.favorite : .secondary)
            .frame(minWidth: StudyLayout.sideControlMinWidth, alignment: .trailing)
            .accessibilityLabel(card.isFavorite ? "取消收藏当前卡片" : "收藏当前卡片")
        }
        .padding(.horizontal, StudyLayout.outerHorizontalPadding)
        .padding(.top, StudyLayout.topPadding)
    }

    private var readingFolio: some View {
        VStack(alignment: .leading, spacing: 28) {
            if showsDeckName {
                Label(card.deckName, systemImage: "folder")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("所属卡组：\(card.deckName)")
            }

            Text(card.question)
                .font(MnemeTheme.Typography.studyQuestion)
                .foregroundStyle(.primary)
                .lineSpacing(6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel("问题：\(card.question)")

            if showsAnswer {
                MnemeAnswerDivider()

                Text(card.answer)
                    .font(MnemeTheme.Typography.studyAnswer)
                    .foregroundStyle(.primary)
                    .lineSpacing(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("答案：\(card.answer)")
            }
        }
        .textSelection(.enabled)
        .padding(StudyLayout.folioPadding)
        .mnemeFolioSurface(cornerRadius: 16)
    }

    private var bottomDock: some View {
        HStack(alignment: .center, spacing: 12) {
            Button("上一卡片", systemImage: "chevron.left", action: onPreviousCard)
                .studyControlLabelStyle()
                .buttonStyle(.borderless)
                .disabled(!canReturnToPreviousCard)
                .frame(minWidth: StudyLayout.sideControlMinWidth, alignment: .leading)
                .accessibilityLabel("返回上一卡片")
                .accessibilitySortPriority(1)
                .studyPreviousKeyboardShortcut()

            Spacer(minLength: 8)

            actions

            Spacer(minLength: 8)

            Button("编辑卡片", systemImage: "pencil", action: onEditCard)
                .studyControlLabelStyle()
                .buttonStyle(.borderless)
                .frame(minWidth: StudyLayout.sideControlMinWidth, alignment: .trailing)
                .keyboardShortcut("e", modifiers: .command)
                .accessibilityLabel("编辑当前卡片")
                .accessibilitySortPriority(-1)
        }
        .padding(.horizontal, StudyLayout.outerHorizontalPadding)
        .padding(.bottom, StudyLayout.bottomPadding)
    }
}

private struct ReviewCardEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var question: String
    @State private var answer: String
    @State private var saveError = ""
    @State private var showsSaveError = false
    @FocusState private var focusedField: ReviewEditorField?

    let card: ReviewCardSnapshot
    let onSave: (ReviewCardSnapshot) throws -> Void

    init(
        card: ReviewCardSnapshot,
        onSave: @escaping (ReviewCardSnapshot) throws -> Void
    ) {
        self.card = card
        self.onSave = onSave
        _question = State(initialValue: card.question)
        _answer = State(initialValue: card.answer)
    }

    // 问题和答案均为必填；修改只在点击保存（Cmd+Return）后写入资料库并更新当前会话快照。
    var body: some View {
        NavigationStack {
            Form {
                Section("问题") {
                    TextField("输入你想记住的问题", text: $question, axis: .vertical)
                        .font(MnemeTheme.Typography.detailQuestion)
                        .lineLimit(2...6)
                        .focused($focusedField, equals: .question)
                }

                Section("答案") {
                    TextEditor(text: $answer)
                        .font(MnemeTheme.Typography.detailAnswer)
                        .frame(minHeight: 180)
                        .focused($focusedField, equals: .answer)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("编辑卡片")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .keyboardShortcut(.return, modifiers: .command)
                        .disabled(!isValid)
                }
            }
        }
        .frame(minWidth: editorMinimumWidth, minHeight: editorMinimumHeight)
        .tint(MnemeTheme.accent)
        .defaultFocus($focusedField, .question)
        .alert("无法保存卡片", isPresented: $showsSaveError) {
            Button("好") {
                saveError = ""
            }
        } message: {
            Text(saveError)
        }
    }

    private var normalizedQuestion: String {
        question.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var normalizedAnswer: String {
        answer.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isValid: Bool {
        !normalizedQuestion.isEmpty && !normalizedAnswer.isEmpty
    }

    private var editorMinimumWidth: CGFloat? {
#if os(macOS)
        520
#else
        nil
#endif
    }

    private var editorMinimumHeight: CGFloat? {
#if os(macOS)
        420
#else
        nil
#endif
    }

    private func save() {
        guard isValid else {
            return
        }

        let editedCard = ReviewCardSnapshot(
            cardID: card.id,
            question: normalizedQuestion,
            answer: normalizedAnswer,
            deckName: card.deckName,
            isFavorite: card.isFavorite
        )
        do {
            try onSave(editedCard)
            dismiss()
        } catch {
            saveError = error.localizedDescription
            showsSaveError = true
        }
    }
}

private enum ReviewEditorField {
    case question
    case answer
}

// 自主复习快捷键：Space 显示答案；1 或左方向键标为还没记住；2 或右方向键标为记住了并进入下一张；Esc 请求退出。
private struct SelfReviewActionBar: View {
    let phase: SelfReviewPhase
    let onRevealAnswer: () -> Void
    let onForgotten: () -> Void
    let onRemembered: () -> Void

    var body: some View {
        Group {
            if phase == .question {
                Button(action: onRevealAnswer) {
                    Label("显示答案", systemImage: "eye")
                        .studyActionFrame(minWidth: 150)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .studyControlLabelStyle()
                .accessibilityHint("也可以按空格键显示答案")
            } else {
                HStack(spacing: 16) {
                    Button(action: onForgotten) {
                        Label("还没记住", systemImage: "questionmark.circle")
                            .studyActionFrame(minWidth: 140)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .studyControlLabelStyle()
                    .accessibilityHint("本轮稍后再显示一次；也可以按 1 或左方向键")

                    Button(action: onRemembered) {
                        Label("记住了，下一张", systemImage: "checkmark")
                            .studyActionFrame(minWidth: 160)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .studyControlLabelStyle()
                    .accessibilityHint("进入下一张；也可以按 2 或右方向键")
                }
            }
        }
        .frame(minHeight: 52, alignment: .center)
    }
}

// 自动记忆快捷键：Space 立即推进当前阶段；P 暂停或继续；Esc 请求退出。倒计时仅保留文字状态，不显示进度条。
private struct AutomaticMemoryActionBar: View {
    let phase: AutomaticMemoryPhase
    let isPaused: Bool
    let visualDeadline: Date?
    let pausedRemainingSeconds: TimeInterval
    let onTogglePause: () -> Void
    let onAdvance: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            AutomaticMemoryCountdown(
                phase: phase,
                isPaused: isPaused,
                visualDeadline: visualDeadline,
                pausedRemainingSeconds: pausedRemainingSeconds
            )
            .frame(height: 28, alignment: .bottom)

            HStack(spacing: 14) {
                Button(isPaused ? "继续" : "暂停", systemImage: isPaused ? "play.fill" : "pause.fill", action: onTogglePause)
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .studyControlLabelStyle()
                    .keyboardShortcut("p", modifiers: [])
                    .accessibilityHint("也可以按 P 键")

                Button(action: onAdvance) {
                    Label(
                        phase == .question ? "立即显示答案" : "立即下一张",
                        systemImage: phase == .question ? "eye" : "arrow.right"
                    )
                    .studyActionFrame(minWidth: 160)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .studyControlLabelStyle()
                .keyboardShortcut(.space, modifiers: [])
                .accessibilityHint("也可以按空格键")
            }
        }
        .frame(minHeight: 90, alignment: .top)
    }
}

private struct AutomaticMemoryCountdown: View {
    let phase: AutomaticMemoryPhase
    let isPaused: Bool
    let visualDeadline: Date?
    let pausedRemainingSeconds: TimeInterval

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let remainingSeconds = currentRemainingSeconds(at: context.date)
            Text(statusText(for: remainingSeconds))
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityLabel(statusText(for: remainingSeconds))
        }
    }

    private func currentRemainingSeconds(at date: Date) -> TimeInterval {
        if isPaused {
            return max(0, pausedRemainingSeconds)
        }
        guard let visualDeadline else {
            return 0
        }
        return max(0, visualDeadline.timeIntervalSince(date))
    }

    private func statusText(for remainingSeconds: TimeInterval) -> String {
        let seconds = Int(ceil(remainingSeconds))
        if isPaused {
            return "已暂停 · 剩余 \(seconds) 秒"
        }
        switch phase {
        case .question:
            return "\(seconds) 秒后显示答案"
        case .answer:
            return "\(seconds) 秒后进入下一张"
        }
    }
}

private struct StudyCompletionView: View {
    let title: String
    let cardCount: Int
    let onDone: () -> Void

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            ZStack {
                Circle()
                    .fill(MnemeTheme.accentSoft)
                    .frame(width: 64, height: 64)

                Image(systemName: "checkmark")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(MnemeTheme.accent)
            }
            .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text(title)
                    .font(MnemeTheme.Typography.completionTitle)
                Text("共学习 \(cardCount) 张卡片")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button("完成", action: onDone)
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .keyboardShortcut(.defaultAction)
                .padding(.top, 4)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(48)
        .background(MnemeTheme.canvasBackground)
        .tint(MnemeTheme.accent)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(title)，共学习 \(cardCount) 张卡片")
    }
}

private extension View {
    @ViewBuilder
    func studyControlLabelStyle() -> some View {
#if os(macOS)
        labelStyle(.titleAndIcon)
#else
        labelStyle(.iconOnly)
#endif
    }

    @ViewBuilder
    func studyActionFrame(minWidth: CGFloat) -> some View {
#if os(macOS)
        frame(minWidth: minWidth)
#else
        frame(width: 44, height: 44)
#endif
    }

    @ViewBuilder
    func studyPreviousKeyboardShortcut() -> some View {
#if os(macOS)
        keyboardShortcut(.leftArrow, modifiers: .command)
#else
        self
#endif
    }
}

private enum StudyLayout {
    static var minimumWidth: CGFloat? {
#if os(macOS)
        760
#else
        nil
#endif
    }

    static var minimumHeight: CGFloat? {
#if os(macOS)
        560
#else
        nil
#endif
    }

    static var outerHorizontalPadding: CGFloat {
#if os(macOS)
        28
#else
        20
#endif
    }

    static var contentHorizontalPadding: CGFloat {
#if os(macOS)
        32
#else
        20
#endif
    }

    static var folioPadding: CGFloat {
#if os(macOS)
        36
#else
        24
#endif
    }

    static var topPadding: CGFloat {
#if os(macOS)
        24
#else
        16
#endif
    }

    static var bottomPadding: CGFloat {
#if os(macOS)
        32
#else
        24
#endif
    }

    static var sideControlMinWidth: CGFloat {
#if os(macOS)
        104
#else
        44
#endif
    }
}

private extension Duration {
    var timeInterval: TimeInterval {
        let components = components
        return Double(components.seconds) + Double(components.attoseconds) / 1_000_000_000_000_000_000
    }
}
