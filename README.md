# Mneme

Mneme 是一款原生记忆卡片应用：将知识写成问题与答案，按卡组学习，并由用户自行判断或按定时自动浏览。

当前仓库已实现 V1 的可用闭环：两栏卡组与卡片管理、全局搜索、显式保存编辑、自主复习、自动记忆、通过 `.mneme` 文件迁移资料库，以及通过 JSON 批量导入问答卡片。应用保持 SwiftUI、SwiftData 与系统 API 的轻量实现，不引入第三方依赖。

## 开始

1. 使用 Xcode 15 或更新版本打开 [Mneme.xcodeproj](Mneme.xcodeproj)。
2. 选择 `Mneme` scheme 与 `My Mac`。
3. 运行应用。

命令行验证（需要完整 Xcode，而不只是 Command Line Tools）：

```sh
xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build
xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test
```

也可以通过 Swift Package 启动应用：

```sh
swift run Mneme
```

首次使用前，请在终端接受本机 Xcode 许可；SwiftData 与 macOS 应用构建均需要完整 Xcode。

## 项目结构

- `src/Mneme/`：应用、领域模型、数据层、功能模块与共享界面。
- `tests/MnemeTests/`：单元测试。
- `docs/`：产品需求、技术方案、测试策略、工作记录与架构决策。
- `scripts/`：维护或自动化脚本；不放业务代码。

## V1 边界

V1 支持本地卡组、普通文本卡片、全局搜索、自主复习、自动记忆、文件式资料库交换和 JSON 问答批量导入。暂不包含 Markdown、附件、标签、多卡组归属、网络同步、云同步、AI 功能与间隔重复算法。完整定义见 [docs/prd.md](docs/prd.md)。
