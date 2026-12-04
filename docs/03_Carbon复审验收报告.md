

# 「回声（Echo）」iOS 27 + macOS 27 独立交付复审报告（只读终审）

## 一、最终交付裁决：**有条件通过（Conditional Pass）**

- **独立只读验证结果**（全程在系统临时隔离目录执行构建与测试，工作区零文件改动）：
  - `xcodegen generate` 重生验证：[EchoMac.entitlements](Apps/EchoMac/EchoMac.entitlements) 沙盒与安全书签权限 **100% 完整保留**。
  - `swift test`：**8/8 全部通过**（Swift 6.0 严格并发检查开启）。
  - `echo-redact-cli` 真实脱敏校验：`evals/desensitize_seed.jsonl` **14/14 零漏检**；额外盲测零白名单中文双字/复姓人名（如「张三」「李四」「王五」「赵敏」「刘洋」「诸葛亮」「司马懿」）均成功脱敏为「某人」。
  - 双端 `xcodebuild`：`EchoMac`（macOS 27.2 SDK）与 `EchoiOS`（iOS 27.2 Simulator SDK）均 **BUILD SUCCEEDED（0 错误、0 代码警告）**。
- **裁决依据**：
  - 上一轮 [02_Carbon交付审计报告.md](docs/02_Carbon交付审计报告.md) 查出的 **10 项 P0、11 项 P1、5 项 P2 及 8 组高价值单元测试已全部真实落地**，无伪造测试或空壳绕过。
  - 之所以给出**「有条件通过」**而非无条件通过，是因为本次逐行复审在交互胶水层发现了 **2 项真实 P1 级运行时缺陷**（iPhone 回声键 `.onLongPressGesture(minimumDuration: 0.28)` 导致按住说话在 280ms 处被提前切断且轻点误弹麦克风权限；Mac 冷启动未点开菜单栏前直接按 `⌥⌘E` 会读写未 `bootstrap()` 的空账本），两项合计约 **15 行代码**即可彻底修复，建议修完后再正式开启 Day-0 自用或种子测试。

---

## 二、8 项指定重点抽检核验结论

| 抽检专题 | 核验结论 | 代码落点与实测证据 |
|---|---|---|
| 1. `EchoMac.entitlements` 与 `xcodegen generate` | **通过** | [project.yml:47](project.yml:47) 已显式声明 `entitlements.properties`（`app-sandbox`、`bookmarks.app-scope`、`files.user-selected.read-write`）。在独立副本执行 `xcodegen generate` 后，[EchoMac.entitlements:4](Apps/EchoMac/EchoMac.entitlements:4) 3 项权限原样保留，[project.pbxproj:298](Echo.xcodeproj/project.pbxproj:298) Debug/Release 均正确挂载。（注：权限给了 `read-write` 而非更窄的 `read-only`，功能完全可用，见 P2 余项） |
| 2. `EchoShaders.metal` 预乘 Alpha 与水波平滑归零 | **通过（含 1 项规范提示）** | [EchoShaders.metal:60](Apps/SharedUI/EchoShaders.metal:60) 与 [EchoShaders.metal:98](Apps/SharedUI/EchoShaders.metal:98) 对 `a <= 0.001h` 直接返回 `half4(0.0h)`，解预乘混合后严格执行 `clamp(..., 0, 1) * a`，彻底消除圆角外发光杂边；[EchoShaders.metal:43](Apps/SharedUI/EchoShaders.metal:43) 增加 `globalFade = smoothstep(0.74, 0.44, elapsed)`，经核查 Xcode 27.2 `metal_common` 标准库（`clamp((x-e0)/(e1-e0), 0, 1)`）在 Apple GPU 上可平滑衰减归零（建议后续改为 `1.0 - smoothstep(0.44, 0.74, elapsed)` 以严格符合 MSL 语言规范）。 |
| 3. `PrivacyRedactor` 零白名单人名与密钥脱敏 | **通过** | [PrivacyRedactor.swift:36](Sources/EchoCore/PrivacyRedactor.swift:36) 补齐 PEM 私钥块、裸 JWT、OpenAI/Anthropic/Stripe/GitHub PAT/AWS/Google 密钥、带分隔符身份证/卡号/手机号、弄堂/胡同/花园/大厦地址；[PrivacyRedactor.swift:105](Sources/EchoCore/PrivacyRedactor.swift:105) 接入 `NLTagger(tagSchemes: [.nameType])` + 300+ 百家姓与 15 复姓称谓 + 上下文人名正则兜底；[run_eval_check.py:20](evals/run_eval_check.py:20) 已改为编译调用真实 Swift `echo-redact-cli`，消除双轨漂移。 |
| 4. `VoiceCaptureService` 并发与音频会话反激活 | **服务层通过（调用侧手势有 P1 Bug）** | [VoiceCaptureService.swift:7](Apps/EchoiOS/VoiceCaptureService.swift:7) 移除 `@preconcurrency`，使用 `NSLock` 保护的 `AudioTapBridge` 隔离 CoreAudio 实时线程与 `@MainActor` 并将振幅推送节流至 20Hz；[VoiceCaptureService.swift:146](Apps/EchoiOS/VoiceCaptureService.swift:146) 校验 `sampleRate > 0 && channelCount > 0`；[VoiceCaptureService.swift:93](Apps/EchoiOS/VoiceCaptureService.swift:93) 监听中断通知并在 [VoiceCaptureService.swift:206](Apps/EchoiOS/VoiceCaptureService.swift:206) 与 [VoiceCaptureService.swift:269](Apps/EchoiOS/VoiceCaptureService.swift:269) 调用 `setActive(false, options: .notifyOthersOnDeactivation)` 恢复系统音乐。（但 `RootTimelineView` 长按手势绑定存在 P1 截断问题，详见第四节 Residual-1） |
| 5. `QuickInputBarController` 焦点与 Carbon 全局热键 | **热键与焦点通过（冷启动有 P1 竞态）** | [QuickInputBarController.swift:7](Apps/EchoMac/QuickInputBarController.swift:7) 定义 `EchoFloatingPanel` 重写 `canBecomeKey = true, canBecomeMain = false`，移除冲突的 `NSApp.activate`，开启 `sizingOptions = [.intrinsicContentSize]` 自适应高度与 `.onKeyPress(.tab)` 模式切换；[QuickInputBarController.swift:37](Apps/EchoMac/QuickInputBarController.swift:37) 通过 Carbon `RegisterEventHotKey` 注册沙盒兼容的系统级全局热键 `⌥⌘E`。（冷启动未 `bootstrap` 竞态详见 Residual-2） |
| 6. `FrostUnsealView` VoiceOver 屏蔽与真实滑动位移 | **通过** | [FrostUnsealView.swift:167](Apps/EchoiOS/FrostUnsealView.swift:167) 挂载 `.accessibilityHidden(!isFullyClear)` 并在外层设置 `.accessibilityElement(children: isFullyClear ? .contain : .ignore)`，杜绝未开封穿透朗读；[FrostUnsealView.swift:238](Apps/EchoiOS/FrostUnsealView.swift:238) 按真实欧氏距离 `hypot`（过滤 `<2pt` 微抖）+ 4×4 覆盖网格（`>=35%` 面积或 `>=360pt` 滑行）触发全屏澄澈，彻底修复 83ms 微抖误开。 |
| 7. `PlungeSealSheet` 防下拉关闭与减弱动态降级 | **通过** | [PlungeSealSheet.swift:296](Apps/EchoiOS/PlungeSealSheet.swift:296) 增加 `.interactiveDismissDisabled(!text.isEmpty || isDraggingPlunge)`；[PlungeSealSheet.swift:246](Apps/EchoiOS/PlungeSealSheet.swift:246) 独立沉封把手避免与 `TextEditor` 滚动抢手势；[PlungeSealSheet.swift:274](Apps/EchoiOS/PlungeSealSheet.swift:274) 使用 `minHeight: 224` 固定槽位消除跳变，并在 `reduceMotion` 开启时降级为水平点选日期胶囊 `reduceMotionDateBar`。 |
| 8. `RootTimelineView` 续集透传、暗房选图落盘与回声叠展开 | **通过** | [RootTimelineView.swift:136](Apps/EchoiOS/RootTimelineView.swift:136) 通过 `pendingSequelDraft` 在 `fullScreenCover` `onDismiss` 后安全拉起新建面板并完整透传 `draftPreviousEchoId`；[RootTimelineView.swift:162](Apps/EchoiOS/RootTimelineView.swift:162) 调用 `loadTransferable(type: Data.self)` + `storeDarkroomPhoto` 落盘照片并提取 `palette3`，在 [FrostUnsealView.swift:178](Apps/EchoiOS/FrostUnsealView.swift:178) 挂载 `.echoDarkroomDevelop` 显色；[RootTimelineView.swift:330](Apps/EchoiOS/RootTimelineView.swift:330) 补齐「展开其余 X 声 / 重新叠起」切换且不再截断第 4 声及以后。 |

---

## 三、全量问题逐条复审对照表（P0-01~10 · P1-01~11 · P2-01~05 · 8 组单测）

### 3.1 P0 级问题（10/10 已修复）
- **P0-01（`PrivacyRedactor` & E6 单源 CLI）**：**已修复**（[PrivacyRedactor.swift:28](Sources/EchoCore/PrivacyRedactor.swift:28)、[main.swift:5](Sources/EchoRedactCLI/main.swift:5)、[run_eval_check.py:20](evals/run_eval_check.py:20)）。注：种子语料目前为 14 条，后续可继续补足至 100 条（见 P2 余项）。
- **P0-02（4 处防剧透红线）**：**已修复**。VoiceOver 隐藏未开封原话（[FrostUnsealView.swift:167](Apps/EchoiOS/FrostUnsealView.swift:167)）、Mac 菜单栏默认只显主题（[MenuBarDashboardView.swift:189](Apps/EchoMac/MenuBarDashboardView.swift:189)）、`extractNonSpoilerTopic` 不再截取原话前 12 字且提供显式主题栏（[QuickHookParser.swift:246](Sources/EchoCore/QuickHookParser.swift:246)、[PlungeSealSheet.swift:174](Apps/EchoiOS/PlungeSealSheet.swift:174)）、未触发情境留言隐藏正文且从 `askEcho` 完全剔除（[FutureDepthView.swift:56](Apps/EchoiOS/FutureDepthView.swift:56)、[EchoEventStore.swift:158](Sources/EchoCore/EchoEventStore.swift:158)）。
- **P0-03（续集 `previousEchoId` 断链与模态冲突）**：**已修复**（[RootTimelineView.swift:136](Apps/EchoiOS/RootTimelineView.swift:136)、[PlungeSealSheet.swift:573](Apps/EchoiOS/PlungeSealSheet.swift:573)、[EchoAppModel.swift:333](Apps/SharedUI/EchoAppModel.swift:333)）。
- **P0-04（暗房底片、留声 `.caf` 落盘与 150ms 低通扫频回放、`envelope24` 持久化）**：**已修复**（[EchoModels.swift:289](Sources/EchoCore/EchoModels.swift:289)、[EchoAppModel.swift:231](Apps/SharedUI/EchoAppModel.swift:231)、[VoiceCaptureService.swift:214](Apps/EchoiOS/VoiceCaptureService.swift:214)、[FrostUnsealView.swift:170](Apps/EchoiOS/FrostUnsealView.swift:170)）。
- **P0-05（Mac「留待手机开封」刷增改期次数且无法收起）**：**已修复**。新增 `.echoDeferredToMobile` 事件与 `macArrivedEchoes` 过滤，收起卡片且 `rescheduleCount` 保持 0（[EchoModels.swift:330](Sources/EchoCore/EchoModels.swift:330)、[EchoAppModel.swift:124](Apps/SharedUI/EchoAppModel.swift:124)）。
- **P0-06（iOS 导出困在私有 `/tmp` 无分享入口）**：**核心已修复，有 P2 完整性余项**。[PastArchiveView.swift:239](Apps/EchoiOS/PastArchiveView.swift:239) 已接入原生 `ShareLink` 可将 `events.jsonl` 保存至「文件」App（未打包同目录的 `.md` 与 `media/`，详见 Residual-3）。
- **P0-07（`EchoMac.entitlements` 空字典与安全作用域句柄泄漏）**：**已修复**。`withSecurityScopedURL` 严格 `defer { stopAccessingSecurityScopedResource() }` 并自动回写 `isStale` 书签（[EchoAppModel.swift:507](Apps/SharedUI/EchoAppModel.swift:507)、[MenuBarDashboardView.swift:404](Apps/EchoMac/MenuBarDashboardView.swift:404)）。
- **P0-08（Mac `⌥⌘E` 后台无效与无边框 `NSPanel` 无焦点）**：**已修复**（[QuickInputBarController.swift:7](Apps/EchoMac/QuickInputBarController.swift:7)，冷启动未加载账本竞态详见 Residual-2）。
- **P0-09（`VoiceCaptureService` 并发竞争、空采样率崩溃、松手竞态与音频未反激活）**：**服务层已修复**（[VoiceCaptureService.swift:7](Apps/EchoiOS/VoiceCaptureService.swift:7)，视图层长按手势绑定问题详见 Residual-1）。
- **P0-10（Metal `frostDissolve` / `darkroomDevelop` 预乘 Alpha 越界杂边）**：**已修复**（[EchoShaders.metal:58](Apps/SharedUI/EchoShaders.metal:58)、[EchoShaders.metal:98](Apps/SharedUI/EchoShaders.metal:98)）。

### 3.2 P1 级问题（11/11 已修复）
- **P1-01（`HapticsEngine` 漏写 `engine == nil` 每次同步重建引擎掉帧）**：**已修复**（[HapticsEngine.swift:19](Apps/EchoiOS/HapticsEngine.swift:19)）。
- **P1-02（`FrostUnsealView` 按回调固定 `+10` 微抖误开）**：**已修复**（[FrostUnsealView.swift:238](Apps/EchoiOS/FrostUnsealView.swift:238)）。
- **P1-03（`PlungeSealSheet` 手势冲突、起拖跳变、减弱动态降级与跨零点 09:30）**：**已修复**（[EchoModels.swift:42](Sources/EchoCore/EchoModels.swift:42)、[PlungeSealSheet.swift:246](Apps/EchoiOS/PlungeSealSheet.swift:246)）。
- **P1-04（`OnDeviceHookAdvisor` 覆写隔夜 09:30 与异步模型过期覆盖）**：**已修复**（[OnDeviceHookAdvisor.swift:90](Sources/EchoCore/OnDeviceHookAdvisor.swift:90)、[PlungeSealSheet.swift:529](Apps/EchoiOS/PlungeSealSheet.swift:529)）。
- **P1-05（`SealEchoIntent` 日期错用与同日通知覆盖早间提醒）**：**主体已修复**（[EchoAppIntents.swift:38](Apps/SharedUI/EchoAppIntents.swift:38)、[EchoAppModel.swift:577](Apps/SharedUI/EchoAppModel.swift:577)，跨进程 Darwin 监听余项见 P2）。
- **P1-06（回声叠展开、45s Demo 隔离、改口录开关、仓库留言、在路上延期、前 90 秒下拖教学）**：**6 项子问题全部修复**（[EchoAppModel.swift:114](Apps/SharedUI/EchoAppModel.swift:114)、[First90SecondsView.swift:99](Apps/EchoiOS/First90SecondsView.swift:99)、[RootTimelineView.swift:330](Apps/EchoiOS/RootTimelineView.swift:330)、[FrostUnsealView.swift:395](Apps/EchoiOS/FrostUnsealView.swift:395)、[MenuBarDashboardView.swift:149](Apps/EchoMac/MenuBarDashboardView.swift:149)、[FutureDepthView.swift:116](Apps/EchoiOS/FutureDepthView.swift:116)）。
- **P1-07（`QuickHookParser` 明天/周几消歧/中文数词/`NSDataDetector`）**：**已修复**（[QuickHookParser.swift:136](Sources/EchoCore/QuickHookParser.swift:136)）。
- **P1-08（`GitContextReader` 支持 `packed-refs`、Worktree、脏文件估算与当前分支跨度）**：**已修复**（[GitContextReader.swift:51](Sources/EchoCore/GitContextReader.swift:51)）。
- **P1-09（顶栏 `glassEffectID` 挂载玻璃、内容卡回归纸感、单琥珀收敛、双时空字体回退）**：**已修复**（[EchoTheme.swift:79](Apps/SharedUI/EchoTheme.swift:79)、[RootTimelineView.swift:235](Apps/EchoiOS/RootTimelineView.swift:235)、[RootTimelineView.swift:359](Apps/EchoiOS/RootTimelineView.swift:359)）。
- **P1-10（`echoRipple` 动态居中波源与淡出包络）**：**已修复**（[RootTimelineView.swift:659](Apps/EchoiOS/RootTimelineView.swift:659)、[EchoShaders.metal:43](Apps/SharedUI/EchoShaders.metal:43)）。
- **P1-11（`NSFileCoordinator` 文件协调、损坏行隔离备份、唯一 iOS `deviceId`、导出文件名脱敏清洗、工程级 Swift 6.0）**：**10 日切片过渡方案已完整落地**（[EchoEventStore.swift:79](Sources/EchoCore/EchoEventStore.swift:79)、[EchoEventStore.swift:287](Sources/EchoCore/EchoEventStore.swift:287)、[EchoEventStore.swift:374](Sources/EchoCore/EchoEventStore.swift:374)、[project.yml:12](project.yml:12)；TestFlight 前仍按原计划迁移 SQLite WAL + FTS5）。

### 3.3 P2 级问题（5/5 已修复）与 8 组新增单测（8/8 已落地）
- **P2-01 ~ P2-05**：渐进显露开关（[EchoAppModel.swift:91](Apps/SharedUI/EchoAppModel.swift:91)）、多分支连载 BFS 遍历与拾声不重复抽样（[EchoAppModel.swift:177](Apps/SharedUI/EchoAppModel.swift:177)、[PastArchiveView.swift:314](Apps/EchoiOS/PastArchiveView.swift:314)）、周日收口近 7 天筛选与 `ImageRenderer` PNG 导出（[SundayReviewWindowView.swift:26](Apps/EchoMac/SundayReviewWindowView.swift:26)、[SundayReviewWindowView.swift:197](Apps/EchoMac/SundayReviewWindowView.swift:197)）、双端 `.task(id:)` 搜索防抖取消（[RootTimelineView.swift:648](Apps/EchoiOS/RootTimelineView.swift:648)、[QuickInputBarController.swift:233](Apps/EchoMac/QuickInputBarController.swift:233)）、`agentReadable` 预留字段（[EchoModels.swift:136](Sources/EchoCore/EchoModels.swift:136)）均已到位。
- **8 组单测**：[EchoCoreTests.swift:9](Tests/EchoCoreTests/EchoCoreTests.swift:9) 完整覆盖零白名单脱敏盲测、防剧透不变量、多媒体与 `agentReadable` 往返持久化、回声镜四卡与污染隔离、跨零点 09:30 与周几/跨年口语日期、续集连载与 Mac 暂缓不增改期、`GitContextReader` `packed-refs` + Worktree + 分支跨度、以及末尾截断损坏行隔离恢复，断言扎实且全部通过。

---

## 四、本次复审发现的残留真实问题清单（无阻塞性 P0 · 含 2 项建议必改 P1 + 5 项 P2 优化项）

### P1 级残留问题（建议开启自用前修完，合计约 15 行改动）

#### 1. [Residual-P1-01] iPhone 底部回声键 `.onLongPressGesture(minimumDuration: 0.28, pressing:)` 导致「按住说话」在 280ms 被自动掐断，且「轻点写」误触发麦克风权限弹窗
- **代码位置**：[RootTimelineView.swift:528](Apps/EchoiOS/RootTimelineView.swift:528) – [RootTimelineView.swift:563](Apps/EchoiOS/RootTimelineView.swift:563)、[VoiceCaptureService.swift:192](Apps/EchoiOS/VoiceCaptureService.swift:192)
- **问题根因**：
  1. **按住 0.28 秒即断录**：在 SwiftUI 中，`onLongPressGesture(minimumDuration: 0.28, ..., pressing: { pressing in ... }, perform: {})` 的 `pressing` 闭包仅追踪「等待满足最小时长」的手势识别阶段。当手指按住满 `0.28s` 手势识别成功时，即使手指仍紧贴屏幕未抬起，SwiftUI 也会立即回调 `pressing(false)`，导致第 543 行 `voice.stopAndCollect()` 在 **280ms** 处提前终止录音，用户根本来不及说完一句话。
  2. **轻点误触发录音与权限申请**：手指刚触碰屏幕（`0ms`）尚未区分轻点与长按时，`pressing(true)` 已经调用 `await voice.beginPressAndRecord()`。首次打开 App 的用户只想「轻点写」也会立刻弹出麦克风与语音识别授权框（违背 [Info.plist:8](Apps/EchoiOS/Info.plist:8)「仅在你按住回声键说话时使用麦克风」的说明），已授权后每次轻点也会短暂切入 `.playAndRecord` 压低后台音乐。
  3. **尾字截断风险**：`stopAndCollect()` 在调用 `req?.endAudio()` 的同一同步帧立即执行 `recognitionTask?.cancel()` 并返回当前 `transcript`，可能丢掉松手前最后 1–2 个字的端侧识别回调。
- **最小修复方案**：移除冲突的 `.onTapGesture` + `.onLongPressGesture`，合并为单一 `DragGesture(minimumDistance: 0)`：在 `onChanged` 首次按下时启动一个 `250ms` 延迟 `Task`（超时未抬手才开始 `voice.beginPressAndRecord()`），在真正抬手 `onEnded` 时若尚未进入录音则打开 `showComposeSheet = true`，若已进入录音再调用异步收尾（等待约 `120ms` 获取最终识别文本后再 `stopAndCollect`）。

#### 2. [Residual-P1-02] Mac 端冷启动后未点开菜单栏前直接按全局热键 `⌥⌘E`，会读写未 `bootstrap()` 的空内存账本
- **状态（2026-12-04）**：**已修复**。`EchoEventStore` 增加懒加载 `ensureLoaded()`，`append` 与 `askEcho` 在未 `load()` 时先读盘；回归测试 `coldStartAppendLoadsLedgerFirst`。见 `.kiro/specs/mac-coldstart-ledger/`。
- **代码位置**：[EchoMacApp.swift:16](Apps/EchoMac/EchoMacApp.swift:16) – [EchoMacApp.swift:29](Apps/EchoMac/EchoMacApp.swift:29)、[QuickInputBarController.swift:50](Apps/EchoMac/QuickInputBarController.swift:50)
- **问题根因**：`EchoMac` 作为 `LSUIElement` 菜单栏应用启动时，仅状态栏图标 `label` 挂载并调用了 `quickBar.registerSystemGlobalHotKey(model: model)`（第 27 行），而 `await model.bootstrap()` 仅写在弹窗内容 `MenuBarDashboardView.task` 与主窗 `SundayReviewWindowView.task` 中。若用户开机/启动应用后未点击菜单栏图标，直接在 IDE 中按下 `⌥⌘E`：
  - `model.isLoaded == false`，`EchoEventStore` 未执行 `load()`（内存事件流为空、`localSeq == 0`）；
  - 此时按 `Tab`「问回声」将永远返回空结果；若直接回车封存新回声，会以重复的 `localSeq = 1` 追加写盘，并将内存 `model.ledger` 刷新为仅含这一条新记录的残缺状态。
- **最小修复方案**：在 [EchoMacApp.swift:26](Apps/EchoMac/EchoMacApp.swift:26) 状态栏 `label` 的 `.task` 中（以及 `QuickInputBarController.toggle` 兜底检查中）补上 `if !model.isLoaded { await model.bootstrap() }`。

---

### P2 级优化余项（5 项，不阻塞交付，可随迭代顺手收敛）

1. **[Residual-P2-01] iOS 数据导出 `ShareLink` 仅导出了单文件 `events.jsonl`**：[PastArchiveView.swift:229](Apps/EchoiOS/PastArchiveView.swift:229) 在 `exportFullArchive()` 生成完整导出目录（含 `README.md` 剧透警告、`echoes/*.md` 与 `media/*`）后，仅把 `events.jsonl` 传给了 `ShareLink`。建议通过 `NSFileCoordinator` 的 `.forUploading` 选项将该导出目录自动打包为单个 `.zip` 再传给 `ShareLink`，使按钮承诺的「完整导出包（含剧透提示）」名实相符。
2. **[Residual-P2-02] 暗房选图后空文本无法拖拽沉封且取消会残留孤儿媒体文件**：[RootTimelineView.swift:163](Apps/EchoiOS/RootTimelineView.swift:163) 选图后立即写入 `media/<UUID>.jpg` 并以空文本弹出 `PlungeSealSheet`（且 [PlungeSealSheet.swift:299](Apps/EchoiOS/PlungeSealSheet.swift:299) 在有图时不自动聚焦输入框），但拖拽沉封要求 `!text.isEmpty` 才响应；建议允许暗房照片使用默认文案（如「留下一张此刻底片」）直接沉封，并在点击「取消」时清理未关联事件的临时媒体文件。
3. **[Residual-P2-03] `SealEchoIntent` 的 Darwin 通知未在双端注册监听**：[EchoAppIntents.swift:86](Apps/SharedUI/EchoAppIntents.swift:86) 发出了 `"app.echo.memory.storeUpdated"`，但 iOS/Mac 端尚未注册 `CFNotificationCenterAddObserver`（目前仅靠 iOS `scenePhase == .active` 重载），补上监听即可实现前台及 Mac 端快捷指令写入后的即时同步与通知重算。
4. **[Residual-P2-04] E6 脱敏语料规模与中英混排地址覆盖**：[desensitize_seed.jsonl](evals/desensitize_seed.jsonl) 当前为 14 条（方案目标 100 条），且如 `"望京SOHO T3座1502室"` 这类纯英文楼名+座室组合尚未被中文前缀地址正则覆盖，可在种子期前逐步扩充。
5. **[Residual-P2-05] 细节规范性收口**：
   - [FrostUnsealView.swift:229](Apps/EchoiOS/FrostUnsealView.swift:229) 冰霜遮罩无障碍标签写有「双击或手指划过拂开」，建议补一行 `.accessibilityAction { revealCompletely() }` 让 VoiceOver 双击卡片本体即可直接开封；
   - [EchoShaders.metal:43](Apps/SharedUI/EchoShaders.metal:43) 与 [EchoShaders.metal:78](Apps/SharedUI/EchoShaders.metal:78) 建议改写为 `1.0 - smoothstep(low, high, x)` 以严格符合 MSL 标准；
   - [EchoAppModel.swift:55](Apps/SharedUI/EchoAppModel.swift:55) 注释提到优先使用 iCloud 容器但当前代码仅返回本机 `Application Support`（因 `CODE_SIGNING_ALLOWED = NO` 属合理切片配置），建议同步更新注释描述；[EchoMac.entitlements:9](Apps/EchoMac/EchoMac.entitlements:9) 若无需修改外部仓库文件，可将 `user-selected.read-write` 收窄为 `read-only`。