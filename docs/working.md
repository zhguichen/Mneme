# 工作记录

## 2026-12-14：自主复习与保存失败处理

- 自主复习按首轮顺序保留一份卡片数组，重试列表只记录卡片位置。返回首轮时撤销对应评价，编辑与收藏直接更新同一份卡片内容。
- 资料库和学习操作保存失败时回滚待写入变更并报告错误。删除操作包含同步删除记录，档案导入由最外层统一回滚。

## 2026-07-28：支持学习全部卡片

- “全部卡片”列表增加与收藏、单个卡组一致的“开始学习”入口；启动时按照当前列表排序收集资料库中的全部卡片，再进入既有的模式与顺序设置面板。
- “全部卡片”学习时，卡片问题上方显示所属卡组；卡组名作为学习快照的一部分，在编辑、收藏、重试与返回上一张时保持不变。搜索结果仍作为临时浏览范围，不提供独立学习入口；空资料库会禁用开始操作。复习会话、卡片归属与保存规则保持不变，没有新增回退逻辑。

## 2026-07-22：增加手机与电脑手动云同步

- Mac 资料库工具栏增加单一“同步”按钮，iPhone 与 iPad 在侧边栏增加明确可见的“云同步”区域；只在用户点击且没有未保存草稿时执行，执行期间按钮禁用并显示进度，成功给出合并摘要，失败提供明确原因和重试操作。
- 新增 Tailscale 私网直连同步客户端和 Python 标准库服务端。客户端使用 Network.framework 连接固定 Tailscale 地址，服务端按记录及字段更新时间双向合并，并通过锁、临时文件和原子替换串行保存完整资料库；没有应用内账户、自动同步或后台同步路径。
- `.mneme` 档案升级为格式 3，增加卡组与卡片删除记录。删除标记同时用于文件合并与云同步，避免旧设备恢复已删除内容；卡组删除与并发卡片冲突时保留卡片并移入“未分类”。格式 1、2 的既有读取兼容范围保持不变。
- SwiftData 容器增加 `SyncTombstone`，macOS App Sandbox 增加出站网络权限；服务端以非特权 systemd 服务运行，只监听 `100.65.115.59` 的 Tailscale 私网地址。同步地址固定为当前私有节点，没有新增未说明的回退服务器，也没有放宽 App Transport Security。

## 2026-07-20：修复资料库文件导入面板

- 资料库与问答导入改为共享一个 SwiftUI `fileImporter`，由当前导入类型决定允许选择 `.mneme` 或 `.json`，并把结果交给对应读取流程，避免同一视图叠加两个文件选择器导致其中一个无法呈现。
- macOS、iOS 与 iPadOS 现在使用同一实现；读取、校验、合并与替换资料库的流程不变，没有新增回退逻辑。

## 2026-07-18：增加学习收藏与调整学习控制位置

- `MemoryCard` 新增默认值为 `false` 的收藏状态及独立更新时间；该默认值也是现有 SwiftData 存储原地迁移时为历史卡片补充的“未收藏”值。学习中的“收藏／取消收藏”会立即保存，且不改写题面、答案的修改时间。
- 侧边栏新增“收藏”筛选入口和计数，可显示原卡组并像普通卡组一样开始学习；收藏不会创建第二个卡组关系，保持每张卡片只属于一个卡组的约束。
- 学习界面将“退出学习”放在左上角、“上一卡片”放在左下角、“编辑卡片”放在右下角；收藏、退出与进度信息仍保留清晰的辅助功能标签。
- `.mneme` 档案升级为格式 2，记录收藏状态与更新时间。为避免已有备份无法导入，格式 1 中缺失的收藏字段不会覆盖本机收藏状态；作为全新卡片导入时维持未收藏。该兼容范围仅限档案字段升级。

验证结果：`swift test` 通过 29 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过。标准 Xcode 测试仍受本机测试宿主签名问题影响：默认 DerivedData 下测试 bundle 与宿主 Team ID 不一致，隔离的无签名运行则在测试连接建立前退出；未更改工程签名配置。

## 2026-07-18：修复打包文件选择器并支持学习中编辑卡片

- 为 macOS App Sandbox 增加用户选择文件的读写权限，使 Xcode 编译签名后的 App 能使用资料库导入、问答 JSON 导入和文件导出；`swift run` 不进入签名 App 沙盒，因此此前只有命令行启动表现正常。
- 自主复习和自动记忆顶部增加“编辑卡片”；编辑器只在显式保存后写入问题与答案，并同步更新本轮队列、重试队列与可返回的历史状态。
- 自动记忆打开编辑器时暂停倒计时；关闭后只在进入编辑前处于运行状态时恢复。没有新增回退逻辑。

验证结果：`swift test` 通过 26 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 与 iOS Simulator 通用目标构建均通过。macOS 构建产物的签名权限已确认包含 `com.apple.security.files.user-selected.read-write`。标准 Xcode 测试仍被本机旧 DerivedData 中测试 bundle 与宿主 Team ID 不一致阻断；改用隔离 DerivedData、独立 Bundle ID 与一致开发签名后，Xcode 工程测试通过 26 项测试。

## 2026-07-18：移除手机端卡片列表工具栏文字

- 卡片列表标题栏在 iOS / iPadOS 上只显示排序、开始学习、选择和新建的图标，不再显示“修改时间”“开始学习”“选择”等文字。
- 排序控件在 iOS / iPadOS 上改为图标菜单；macOS 仍保留原有菜单 Picker 和文字按钮。辅助功能标签继续保留，没有新增回退逻辑。

验证结果：`swift build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'generic/platform=iOS Simulator' build` 通过。

## 2026-07-18：学习界面增加上一卡片并简化手机端按钮文字

- 自主复习会话在评价前保存队列快照，支持从下一张返回上一卡片；返回后回到题面阶段，并恢复主进度和忘记后延后重现队列。
- 自动记忆支持按卡片索引返回上一卡片；返回后重新从题面阶段开始，并按当前暂停状态重置倒计时。
- 学习界面顶部增加上一卡片按钮；iOS / iPadOS 编译分支的学习操作按钮改为只显示图标，并移除手机端键盘提示文字，辅助功能标签继续保留。没有新增回退逻辑。

验证结果：`swift test` 通过 23 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'generic/platform=iOS Simulator' build` 通过。标准 `xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 被本机旧 DerivedData 中测试 bundle 与宿主 Team ID 不一致阻断；改用隔离 DerivedData、独立 Bundle ID 与一致开发签名后，Xcode 工程测试通过 23 项测试。

## 2026-07-18：增加卡片批量移动与删除

- 卡片列表标题栏增加“选择”入口；进入批量选择后，点击卡片行切换勾选状态，不再进入详情。
- 批量工具条支持全选当前列表、清除勾选、移动到指定卡组和删除已选卡片；移动继续保持单卡组归属规则，若所选卡片都已在同一卡组，则该卡组在移动菜单中不可选。
- 批量删除复用根视图的确认流程，确认后一次删除所选卡片；批量移动和删除都沿用现有 SwiftData 保存通道，没有新增回退逻辑。

验证结果：`swift build` 通过；`swift test` 通过 19 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过。标准 `xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 被本机现有 `com.jason.Mneme` 沙盒容器授权拒绝阻断，测试宿主未能启动；改用隔离 Bundle ID、独立 DerivedData 与一致开发签名后，Xcode 工程测试通过 19 项测试。

## 2026-07-17：增加卡片列表排序

- 卡片列表标题栏增加排序菜单，可在“修改时间”和“名称”之间切换浏览顺序。
- SwiftData 查询根据当前排序重建排序描述符；搜索和卡组过滤规则保持不变。
- “当前列表顺序”的学习入口沿用同一排序规则，避免浏览顺序与学习顺序不一致。

验证结果：`swift test` 通过 19 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 通过 19 项测试。

## 2026-07-17：创建工程骨架

- 建立 L2 文档集、`src/`、`tests/`、`scripts/` 与原生 macOS Xcode 工程。
- 以 SwiftUI、SwiftData、领域层／数据层／功能层的边界作为初始架构。
- 将产品规则“单卡组归属、显式保存、三栏管理、专注复习”写入需求和技术文档，作为后续实现约束。
- 将 `MemoryCard` 到 `Deck` 的持久化关系设为必填，避免出现与产品规则冲突的无归属卡片状态。

结论：先稳定模块边界和数据模型，再实现界面功能，能避免复习状态、持久化和三栏选择状态在早期交织。

## 2026-07-17：完成 V1 的首个可用界面与复习闭环

- 实现三栏资料库：系统入口、单归属卡组、仅展示问题的卡片列表，以及查看／编辑详情栏。
- 卡片创建和编辑均经过明确的“保存”操作；离开含修改的编辑器会要求保存、放弃或取消。
- 实现卡组创建、重命名、排序、删除，删除时可将卡片移入“未分类”或二次确认后一起删除。
- 实现全局问题／答案搜索；搜索结果仅展示问题和所属卡组。
- 实现全窗口复习：问题、揭示答案、记得／忘记评价、首次忘记后延后重现、结果页和“继续复习仍需学习内容”。
- 视觉上以系统衬线字体承载问题、答案和关键标题，搭配默认材质、低饱和靛蓝强调色和大面积留白，保持原生而有书卷气。
- 增加复习会话规则与卡片移动不改复习记录的单元测试；工程项目文件已纳入复习界面与测试源文件。

验证说明：本机当前只安装 Command Line Tools，缺少完整 Xcode，因此无法运行 `xcodebuild`。已完成项目文件格式检查、全部 Swift 文件的语法检查、不依赖 SwiftData 宏的领域层类型检查，以及复习队列的手动断言；完整构建与测试留待完整 Xcode 环境执行。

## 2026-07-17：增加 Swift Package 启动入口

- 新增 `Package.swift`，将 macOS 14+ 应用和单元测试声明为 Swift Package target。
- 完整 Xcode 环境中可通过 `swift run Mneme` 启动应用。
- 初次验证时本机 Xcode 许可尚未接受，`swift run` 和 Git 命令均被系统阻止；用户接受许可后，Swift Package 已可正常构建、测试与启动。

后续验证中发现 macOS 不支持 iOS 的全屏弹层，已改为在同一窗口直接替换三栏资料库为复习界面；这保持了既定的全窗口专注体验。按键操作也已调整为 macOS 当前 API 签名。

启动时发现 SwiftData 无法同时满足卡组 UUID 的数据库唯一约束、卡片必填归属与卡组卡片关系的 `.nullify` 删除规则。已移除卡组 UUID 的数据库唯一约束；UUID 仍在应用创建时生成，单卡组归属规则不变。

验证结果：`swift test` 已实际执行并通过 6 项测试；`swift run Mneme` 已成功构建并启动应用。`xcodebuild` 仍被本机缺失的 `DVTDownloads.framework` 插件阻断，未对系统 Xcode 配置作修改。

## 2026-07-17：整理资料库视图并修复命令行启动的文本输入

- 确认既有 `App`、`Domain`、`Data`、`Features`、`Shared` 分层符合原生 SwiftUI 应用的职责划分，不调整顶层边界。
- 将原本集中在 `LibraryRootView.swift` 的侧边栏、卡片列表、详情、编辑器和局部类型拆分到 `Features/Library/` 下的独立文件，根视图保留流程协调和持久化操作。
- 定位到 `swift run Mneme` 生成的无包可执行文件被 macOS 登记为 `BackgroundOnly`，窗口无法可靠成为前台第一响应者；新增应用代理，在启动阶段设置普通应用激活策略并激活窗口。
- 将编辑器和卡组弹窗的初始焦点从 `onAppear` 写状态改为 SwiftUI 的 `defaultFocus`，避免视图重算时重复争抢焦点。

验证结果：`swift test` 完成构建并通过 6 项测试；`swift run Mneme` 启动后的进程类型已由 `BackgroundOnly` 变为 `Foreground`。在临时应用包中实际验证搜索框、问题输入框和多行答案输入框，连续输入及换行均正常，测试草稿已放弃且未写入数据。`xcodebuild` 仍被本机缺失的 `DVTDownloads.framework` 阻断。

## 2026-07-17：收敛为两栏管理并优化沉浸复习

- 将资料库从三栏调整为两栏：左侧保留资料库与卡组导航，右侧单一工作区在卡片列表、详情与编辑器之间切换。
- 卡片详情增加明确的“返回卡片列表”操作；返回后保留原卡组与搜索状态，减少上下文丢失。
- “开始复习”继续直接替换整个资料库；题面出现时只提供“显示答案”，答案揭示后再出现“还没记住”和“记住了，下一张”。
- 复习内容切换采用 200ms 左右的轻量淡入与位移动效，并在系统开启“减少动态效果”时停用动画。
- 继续使用系统颜色、SF Symbols、原生按钮和系统衬线字体，不新增第三方依赖或未确认的回退路径。

验证结果：`swift test` 完成构建并通过 6 项测试。使用临时应用包实际检查了两栏列表、两栏编辑器、全窗口题面、答案揭示后的下一张操作及辅助功能标签；检查期间未提交卡片编辑或复习评价，没有改写用户数据。两条 `xcodebuild` 命令均已尝试，仍被本机缺失的 `DVTDownloads.framework` 阻断。

## 2026-07-17：扩大列表命中区域并增加卡片边框

- 卡片列表改为完整圆角卡片样式，边框内的全部区域都由同一个 `Button` 接收点击，不再要求精确点击文字。
- 卡片使用语义色区分默认、悬停和按下状态，并通过右侧箭头强化“可进入详情”的视觉提示。
- 侧边栏的资料库与卡组入口扩展为整行命中区域，避免图标、计数和行内留白无法点击。
- 悬停与按压反馈保持轻量，并继续遵循系统“减少动态效果”设置；没有新增回退逻辑。

验证结果：`swift test` 完成构建并通过 6 项测试。临时应用包中卡片边框正常显示；实际点击卡片右侧大面积空白可直接进入详情，点击侧边栏卡组行靠近计数的空白区域也能切换卡组。验证过程未修改卡片内容或复习记录。

## 2026-07-17：修复复习快捷键焦点

- 修复复习界面按 Space 无法显示答案的问题：复习根容器现在作为编辑型焦点目标，并在进入复习时通过系统默认焦点机制自动获得焦点。
- 同一焦点链上的 1、2、左右方向键与 Esc 快捷键也因此可以正常接收；未增加回退逻辑。

验证结果：`swift test` 与 Xcode 项目测试均通过 6 项测试，Xcode 项目构建成功。使用 Xcode 构建的应用包创建一张临时卡片，进入复习后仅按一次 Space，界面从问题切换为问题与答案并出现评价按钮；随后未提交评价便退出复习，并删除了临时卡片。

## 2026-07-17：取消复习操作动画延迟

- 移除显示答案、评价后切换卡片时的 200ms 显式动画，以及对应的淡入和位移过渡。
- Space、评价按钮和复习快捷键现在直接切换到最终界面状态；未增加回退逻辑。

验证结果：`swift test` 与 Xcode 项目测试均通过 6 项测试，Xcode 项目构建成功；复习视图中已不存在显式动画或过渡配置。

## 2026-07-17：增加自主复习与自动记忆模式

- 将原“开始复习”入口调整为“开始学习”，先通过设置面板选择自主复习或自动记忆；两种模式都可选择随机顺序或当前列表顺序。
- 自动记忆可分别设置 1～300 秒的问题和答案时间，按单调时钟自动揭示答案并前往下一张；支持 Space 提前执行、P 暂停／继续、Esc 退出，并在应用失焦或退出确认时暂停。Space 与 P 直接绑定对应按钮，不依赖父视图焦点。完成全部卡片后停止，不循环播放。
- 删除“最近忘记”、记住／忘记累计次数、上次评价和结果页统计；自主复习的“还没记住”仅控制本轮重现一次，不再持久化评价。卡片继续保存上次复习日期。
- 新增显式学习配置存储、自动记忆会话测试，并同步产品需求、技术架构、测试策略、功能说明和 Xcode 工程文件。没有新增回退逻辑；首次设置的 10 秒默认值属于产品初始配置。

验证结果：`swift test`、Xcode 工程构建与 Xcode 工程测试均通过，共 8 项测试。使用独立 Bundle ID 和隔离数据实际检查了设置记忆、自动揭示答案、自动进入下一阶段、一轮后停止、暂停期间不推进，以及 P／Space 快捷键；隔离测试数据随后已移除，未改写正式应用数据。

## 2026-07-17：增加文件式资料库交换

- 增加 `.mneme` 资料库文件格式：版本化 JSON，包含卡组、卡片、卡片归属、内容更新时间、卡组移动时间和上次复习时间。
- 增加资料库文件面板：可导出全部已保存内容；导入前先预览卡组和卡片数量，再选择合并或替换。替换需要二次确认。
- 合并按 UUID 匹配记录，相同内容按更新时间取较新值，本机独有内容保留；系统“未分类”卡组保持单一，不直接复制另一台设备的系统卡组身份。
- 工程目标扩展为 iOS、iPadOS、macOS，并允许 Apple silicon Mac 运行 iPhone/iPad 版本；Info.plist 注册 `.mneme` 文档类型。
- 同步产品需求、技术架构、测试策略和 README。没有新增网络同步，也没有引入第三方依赖或未说明的回退路径。

验证结果：`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 通过，共 11 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'generic/platform=iOS Simulator' build` 通过。

## 2026-07-17：修复应用根视图条件编译语法

- 删除 `AppRootView` 中多余的 `#endif`，恢复 macOS 与 iOS 分支的正确条件编译结构；没有改变界面行为，也没有新增回退逻辑。

验证结果：macOS 构建与 `iPhone 17 / iOS 26.5` 模拟器构建均通过。

## 2026-07-17：增加问答 JSON 批量导入

- 在资料库文件面板中增加独立的“批量导入卡片”入口，与用于整库迁移的 `.mneme` 导入明确分开。
- 定义问答 JSON：顶层包含 `cards`，每张卡片只接受非空的 `question` 与 `answer`；没有增加其他输入格式或回退解析路径。
- 文件读取后先完整校验并预览全部问答，再选择单一目标卡组并显式导入；任一记录无效时不会写入部分内容。
- 导入的每条问答都会生成新的卡片标识和当前时间，保留相同问答为不同卡片，上次复习时间为空。
- 交互继续使用原生表单、文件选择器、按钮和 SF Symbols；预览使用稳定标识，并为读取和保存提供明确状态。

验证结果：`swift test` 与 Xcode 工程测试均通过 17 项测试，其中新增 6 项问答 JSON 解码、空内容校验、批量写入测试；macOS 工程构建与 iOS 模拟器通用目标构建均通过。

## 2026-07-17：接入应用图标

- 使用根目录 `icon.png` 生成 `AppIcon.appiconset`，覆盖 iPhone、iPad、macOS 与 App Store 所需尺寸。
- 原图略非正方形，生成时采用透明边距居中后缩放，避免图标被拉伸。
- Xcode 工程 Debug 与 Release 配置均指定 `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon`。

验证结果：`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；生成的应用包包含 `AppIcon.icns`，Info.plist 中的图标名为 `AppIcon`。

## 2026-07-17：简化问答 JSON 批量导入格式

- 问答 JSON 批量导入不再要求 `formatVersion` 字段；顶层只要求 `cards`。
- 删除批量导入的版本校验错误，界面示例和测试用例同步改为无版本字段格式。
- `.mneme` 资料库档案仍保持版本化 JSON；本次只影响问答批量录入文件。

验证结果：`swift test` 通过 17 项测试；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 通过 17 项测试。

## 2026-07-17：移除自动记忆进度线

- 自动记忆操作区不再显示随时间增长的线性进度条，只保留简洁的剩余时间文字、暂停／继续和立即执行按钮。
- 移除倒计时组件中不再需要的总时长参数；自动揭示答案、进入下一张、暂停和快捷键行为不变。没有新增回退逻辑。

验证结果：`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 通过，共 19 项测试。

## 2026-07-17：下移自动记忆操作按钮

- 自动记忆倒计时文字保留固定高度，使“继续／暂停”和“立即显示答案／立即下一张”按钮整体更靠下。
- 继续不显示线性进度条；自动推进、暂停和快捷键行为不变。没有新增回退逻辑。

验证结果：`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' build` 通过；`xcodebuild -project Mneme.xcodeproj -scheme Mneme -destination 'platform=macOS' test` 通过，共 19 项测试。
