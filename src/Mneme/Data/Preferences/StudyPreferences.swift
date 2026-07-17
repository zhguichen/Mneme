import Foundation

struct StudyPreferences {
    private enum Key {
        static let mode = "study.mode"
        static let order = "study.order"
        static let questionDuration = "study.questionDuration"
        static let answerDuration = "study.answerDuration"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.mode: StudyConfiguration.defaultValue.mode.rawValue,
            Key.order: StudyConfiguration.defaultValue.order.rawValue,
            Key.questionDuration: StudyConfiguration.defaultQuestionDuration,
            Key.answerDuration: StudyConfiguration.defaultAnswerDuration
        ])
    }

    func load() -> StudyConfiguration {
        guard let modeRawValue = defaults.string(forKey: Key.mode),
              let mode = StudyMode(rawValue: modeRawValue),
              let orderRawValue = defaults.string(forKey: Key.order),
              let order = StudyOrder(rawValue: orderRawValue) else {
            preconditionFailure("已保存的学习模式或顺序无效。")
        }

        let configuration = StudyConfiguration(
            mode: mode,
            order: order,
            questionDuration: defaults.integer(forKey: Key.questionDuration),
            answerDuration: defaults.integer(forKey: Key.answerDuration)
        )
        precondition(configuration.isValid, "已保存的自动记忆时间无效。")
        return configuration
    }

    func save(_ configuration: StudyConfiguration) {
        precondition(configuration.isValid, "不能保存无效的自动记忆时间。")
        defaults.set(configuration.mode.rawValue, forKey: Key.mode)
        defaults.set(configuration.order.rawValue, forKey: Key.order)
        defaults.set(configuration.questionDuration, forKey: Key.questionDuration)
        defaults.set(configuration.answerDuration, forKey: Key.answerDuration)
    }
}
