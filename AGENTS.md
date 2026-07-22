# AGENTS.md

## 结构与职责

- `src/Mneme/App/`：应用入口、窗口与全局命令。
- `src/Mneme/Domain/`：与界面无关的业务模型和复习规则。
- `src/Mneme/Data/`：SwiftData 容器与数据访问实现。
- `src/Mneme/Features/`：按功能划分的界面；不要跨功能直接依赖具体视图。
- `src/Mneme/Shared/`：可复用但不包含业务规则的组件与扩展。
- `tests/MnemeTests/`：单元测试，与 `src/` 的职责对应。
- `docs/`：设计、测试和决策记录；任何行为或架构变化都要同步更新。

## 架构约束

- 使用 SwiftUI、SwiftData 和系统 API，不新增第三方依赖，除非任务明确要求。
- 一张卡片在业务层必须只属于一个卡组；“未分类”是不可删除的系统卡组。
- 普通管理界面采用两栏；右侧内容区在卡片列表、详情与编辑器之间切换。复习采用全窗口专注模式。
- 编辑操作必须显式保存；不改成自动保存。
- 代码只放入相应职责目录；一次性脚本只能放在 `scripts/`。
- 不实现未被需求确认的回退路径；若确有必要，先在工作记录中说明原因和范围。

## SwiftUI 规则

- 视图自有状态一律使用 `private @State`；注入的可观察对象使用 `@Bindable`。
- `ForEach` 使用稳定 ID，不使用数组下标作标识。
- 使用 `Button` 处理可点击操作，并提供清晰的辅助功能标签。
- 复杂页面拆分为职责清晰的子视图；视图 `body` 中不做排序、过滤或持久化工作。

## 验证

完整 Xcode 环境中执行：

```sh
xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build
xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test
```

每次有意义的改动后更新 `docs/working.md`，仅记录范围、设计决策和实现说明，不在其中记录构建、测试或手动验证结果；范围、设计或测试策略变化时，同步更新对应文档。
