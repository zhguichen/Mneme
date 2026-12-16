import SwiftUI

struct StudySetupRequest: Identifiable {
    let id = UUID()
    let title: String
    let cards: [ReviewCardSnapshot]
    let showsDeckName: Bool
}

struct StudySetupView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var configuration: StudyConfiguration

    let request: StudySetupRequest
    let preferences: StudyPreferences
    let onStart: (StudyConfiguration) -> Void

    init(
        request: StudySetupRequest,
        preferences: StudyPreferences,
        onStart: @escaping (StudyConfiguration) -> Void
    ) {
        self.request = request
        self.preferences = preferences
        self.onStart = onStart
        _configuration = State(initialValue: preferences.load())
    }

    // 自主复习：主动显示答案，还没记住的卡片会在本轮稍后再出现一次。
    // 自动记忆：按设定时间自动显示答案并进入下一张，不记录记住或忘记。
    // 卡片顺序：随机顺序在每次开始时打乱；列表顺序按当前卡片列表从上到下学习。
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                Text("开始学习")
                    .font(MnemeTheme.Typography.sheetTitle)
                HStack(spacing: 6) {
                    Text(request.title)
                        .lineLimit(1)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text("\(request.cards.count) 张卡片")
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)
            }

            StudySetupGroupCard(title: "模式") {
                Picker("学习模式", selection: $configuration.mode) {
                    ForEach(StudyMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            if configuration.mode == .automaticMemory {
                StudySetupGroupCard(title: "自动时间") {
                    AutomaticMemoryTimingFields(configuration: $configuration)
                }
            }

            StudySetupGroupCard(title: "卡片顺序") {
                Picker("卡片顺序", selection: $configuration.order) {
                    ForEach(StudyOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .pickerStyle(.segmented)
            }

            HStack {
                Button("取消", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Spacer()

                Button("开始") {
                    preferences.save(configuration)
                    dismiss()
                    onStart(configuration)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!configuration.isValid)
                .accessibilityHint("保存本次设置并进入\(configuration.mode.title)")
            }
            .padding(.top, 4)
        }
        .padding(24)
        .frame(width: setupWidth)
        .background(MnemeTheme.canvasBackground)
        .tint(MnemeTheme.accent)
    }

    private var setupWidth: CGFloat? {
#if os(macOS)
        440
#else
        nil
#endif
    }
}

private struct StudySetupGroupCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content

    init(title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(MnemeTheme.surface, in: shape)
        .overlay {
            shape.strokeBorder(MnemeTheme.border, lineWidth: 1)
        }
    }
}

private struct AutomaticMemoryTimingFields: View {
    @Binding var configuration: StudyConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DurationField(
                title: "问题显示时间",
                value: $configuration.questionDuration
            )
            MnemeHairline()
            DurationField(
                title: "答案显示时间",
                value: $configuration.answerDuration
            )

            if !configuration.isValid {
                Text("时间必须在 1～300 秒之间。")
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
    }
}

private struct DurationField: View {
    let title: String
    @Binding var value: Int

    var body: some View {
        HStack(spacing: 10) {
            Text(title)
            Spacer()
            TextField("秒数", value: $value, format: .number)
                .textFieldStyle(.roundedBorder)
                .font(.body.monospacedDigit())
                .multilineTextAlignment(.trailing)
                .frame(width: 68)
                .accessibilityLabel(title)
            Text("秒")
                .foregroundStyle(.secondary)
            Stepper(title, value: $value, in: StudyConfiguration.durationRange)
                .labelsHidden()
        }
    }
}
