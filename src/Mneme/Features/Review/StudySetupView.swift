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

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text("开始学习")
                    .font(.system(.title2, design: .serif, weight: .semibold))
                Text("\(request.title) · \(request.cards.count) 张卡片")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("模式")
                    .font(.headline)
                Picker("学习模式", selection: $configuration.mode) {
                    ForEach(StudyMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(modeDescription)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if configuration.mode == .automaticMemory {
                AutomaticMemoryTimingFields(configuration: $configuration)
            }

            VStack(alignment: .leading, spacing: 10) {
                Text("卡片顺序")
                    .font(.headline)
                Picker("卡片顺序", selection: $configuration.order) {
                    ForEach(StudyOrder.allCases) { order in
                        Text(order.title).tag(order)
                    }
                }
                .pickerStyle(.segmented)

                Text(configuration.order == .shuffled ? "每次开始时重新打乱卡片。" : "按照当前卡片列表从上到下学习。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
        }
        .padding(28)
        .frame(width: setupWidth)
        .tint(.indigo)
    }

    private var setupWidth: CGFloat? {
#if os(macOS)
        460
#else
        nil
#endif
    }

    private var modeDescription: String {
        switch configuration.mode {
        case .selfReview:
            return "主动显示答案，并判断是否记住；还没记住的卡片会在本轮稍后再出现一次。"
        case .automaticMemory:
            return "按照设定时间自动显示答案并进入下一张，不记录记住或忘记。"
        }
    }
}

private struct AutomaticMemoryTimingFields: View {
    @Binding var configuration: StudyConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("自动时间")
                .font(.headline)

            DurationField(
                title: "问题显示时间",
                value: $configuration.questionDuration
            )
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
        HStack(spacing: 8) {
            Text(title)
            Spacer()
            TextField("秒数", value: $value, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 72)
                .accessibilityLabel(title)
            Text("秒")
                .foregroundStyle(.secondary)
        }
    }
}
