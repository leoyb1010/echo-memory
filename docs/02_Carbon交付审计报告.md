# 「回声（Echo）」iOS 27 + macOS 27 原生工程独立终审审计报告

- **审计基准**：[回声_产品方案_v3.3_终审定稿版.md](file:///Users/leoyuan/Desktop/回声_产品方案_v3.3_终审定稿版.md)
- **审计范围**：只读全量审查 [Package.swift](file:///Users/leoyuan/.t3/projects/project/Package.swift)、[project.yml](file:///Users/leoyuan/.t3/projects/project/project.yml)、`Sources/EchoCore/` 下全部 **9** 个文件（注：任务说明写 8 个，仓库实际含 `OnDeviceHookAdvisor.swift` 共 9 个文件，已全量覆盖）、`Apps/SharedUI/` 下全部 8 个文件、`Apps/EchoiOS/` 下全部 9 个源码文件 + `Info.plist`、`Apps/EchoMac/` 下全部 5 个源码文件 + `EchoMac.entitlements`、[EchoCoreTests.swift](file:///Users/leoyuan/.t3/projects/project/Tests/EchoCoreTests/EchoCoreTests.swift) 及 `evals/` 下全部 2 个文件。
- **总体结论**：**不通过（存在多项 P0 阻断性缺陷，不可直接进入种子测试或交付）**。当前工程骨架清晰、视觉克制感较好，但在**核心链路闭环、防剧透与 E6 脱敏红线、macOS 沙盒与全局面板焦点、Metal 预乘 Alpha 渲染、CoreHaptics 与 AVAudioEngine 生命周期**上存在真实功能断链、假实现与资源泄漏。

---

## 一、P0 级问题（必须修复才可交付 · 共 10 项）

### P0-01｜[脱敏红线 / E6] `PrivacyRedactor` 缺失自然语言人名识别且规则残缺，E6 校验脚本与真实 Swift 实现脱节
- **文件与行号**：
  - [PrivacyRedactor.swift:20-83](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/PrivacyRedactor.swift#L20-L83)
  - [FutureDepthView.swift:77-78](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FutureDepthView.swift#L77-L78)、[SundayReviewWindowView.swift:27-30](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/SundayReviewWindowView.swift#L27-L30)、[OnDeviceHookAdvisor.swift:85](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/OnDeviceHookAdvisor.swift#L85)
  - [desensitize_seed.jsonl:1-6](file:///Users/leoyuan/.t3/projects/project/evals/desensitize_seed.jsonl#L1-L6)、[run_eval_check.py:23-54](file:///Users/leoyuan/.t3/projects/project/evals/run_eval_check.py#L23-L54)
- **问题根因**：
  1. **真实姓名大面积漏检**：方案 v3.3 §11.2 强制要求接入 `NLTagScheme.nameType` 识别人名，但 `PrivacyRedactor` 仅硬编码了 19 个姓氏的称谓正则（`老[陈张...]|[陈张...][总哥姐...]`）。任何 2–3 字中文全名（如「和林晓峰谈并购」「陈伟」）、前 19 姓以外的称谓（如「苏总」「郑经理」「欧阳老师」「小张」）在未手动注入名单时 **100% 漏检**。单测 `EchoCoreTests` 之所以通过，是因为手动传入了 `knownPersonNames: ["林晓峰", "苏敏"]`；而双端 UI 全部调用空参 `EchoShareContentBuilder()`（`knownPersonNames = []`）。
  2. **高危凭证、电话与地址漏检**：密钥正则漏掉 PEM 私钥片段（`-----BEGIN ... PRIVATE KEY-----`）、不带 `Bearer ` 前缀的裸 JWT（`eyJ...`）、GitHub 细粒度 PAT（`github_pat_`）、AWS `AKIA...`、Google `AIza...`、Stripe `sk_test_`；手机号正则不支持常见空格/短横线分隔（如 `138-1234-5678`、`138 1234 5678`）且缺少前向数字边界 `(?<!\d)`；地址正则强制要求 `路|街|大道|巷` + `号`，漏掉上海 `弄`、北京 `胡同` 及纯楼盘名（如 `阳光花园3栋1202室`）；图像人脸遮挡（`VNDetectFaceRectanglesRequest`）完全缺失。
  3. **E6 评测脚本造假式双轨**：`run_eval_check.py` 未调用 Swift `PrivacyRedactor`，而是在 Python 里重写了 6 条简陋正则，且 `desensitize_seed.jsonl` 仅有 6 条样本（v3.3 §12.3 要求 100 条全表面脱敏样本）。
- **具体修复方案**：
  1. 在 `PrivacyRedactor.redact(_:)` 中接入 `NaturalLanguage` 的 `NLTagger(tagSchemes: [.nameType])` 识别 `.personalName` / `.organizationName`（可选），将姓氏称谓表扩充至百家姓 + `小X/X工/X董/X主任/X博`；补齐 PEM、裸 JWT、AWS/Google/GitHub PAT、带分隔符手机号与楼宇地址正则。
  2. 在 `EchoCore` 增加可执行 target（如 `echo-redact-cli`）或在 `swift test` 中直接读取 `evals/desensitize_seed.jsonl` 校验真实 `PrivacyRedactor`，删除 Python 端重复正则，并将种子集扩充至覆盖全表面的 100 条红线用例。

---

### P0-02｜[隐私与防剧透] 4 处严重剧透漏洞：VoiceOver 朗读未开封原话、Mac 菜单栏裸奔原话、`topic` 截断泄密、情境留言提前暴露
- **文件与行号**：
  - [FrostUnsealView.swift:154-160](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FrostUnsealView.swift#L154-L160)
  - [MenuBarDashboardView.swift:146-159](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/MenuBarDashboardView.swift#L146-L159)
  - [FutureDepthView.swift:48-70](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FutureDepthView.swift#L48-L70)、[EchoEventStore.swift:140-142](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoEventStore.swift#L140-L142)
  - [QuickHookParser.swift:169-175](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/QuickHookParser.swift#L169-L175)、[EchoAppModel.swift:237-239](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L237-L239)
- **问题根因**：
  1. **VoiceOver 违规直读未开封正文**：`FrostUnsealView` 在冰霜遮盖阶段直接渲染 `Text("「\(echo.rawText)」")`，仅靠 `.blur(radius: 5)`、`.opacity(0.25)` 和 `.layerEffect(frostDissolve)` 做视觉遮挡。VoiceOver 会穿透 GPU 着色器直接朗读原话，直接违反 v3.3 §9「VoiceOver 严禁朗读未开封正文」红线。
  2. **Mac 菜单栏未开封先剧透**：`MenuBarDashboardView` 对 `arrivedEchoes.first` 未经「先答」或开封确认，直接展示 `Text("「\(arrived.rawText)」")`；哪怕用户想点旁边的「手机开」留到下班沉浸拂霜，原话已被当场剧透。
  3. **`topic` 默认截取原话前 12 字导致开封前与预告卡全剧透**：`extractTopic` 与 `sealEcho` 默认取 `String(clean.prefix(12))` 作为 `topic`。对于短句预言（如「我猜周五前某部门肯定裁员」），`topic` 在「今天」归来卡、「先答」页以及外发的「封缄预告卡」上把核心预言一字不漏地提前剧透。
  4. **未触发情境留言泄漏**：`FutureDepthView` 将等待触发的 `contextNotes` 原话全文挂在「未来」屏公开展示，且 `EchoEventStore.askEcho` 第 141 行写有 `if echo.isSealedInTransit && echo.kind != .note { continue }`，导致未到情境的留言可被直接搜出。
- **具体修复方案**：
  1. 在 `FrostUnsealView.swift:160` 增加 `.accessibilityHidden(!isFullyClear)`，并为外层冰霜容器补充 `.accessibilityLabel("冰霜覆盖的回声，双击或滑动拂开")`。
  2. `MenuBarDashboardView` 默认仅展示 `arrived.topic` 与时间，点击「当场开封」才展开 `rawText` 与四态判定。
  3. 重构 `extractTopic`：仅提取名词宾语或生成「`\(kind.rawValue) · \(日期)`」中性摘要，并在 `PlungeSealSheet` 提供显式可编辑的主题栏（提示「开封前可见」）。
  4. `FutureDepthView` 对未触发 `contextNotes` 仅显示触发条件（如「回到 X 仓库时」），隐藏 `rawText`；`askEcho` 统一改为 `if echo.isSealedInTransit { continue }`。

---

### P0-03｜[功能断链] 续集连载（`previousEchoId`）完全丢弃，「连载」模块在真实使用中永远为空
- **文件与行号**：
  - [RootTimelineView.swift:109-121](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L109-L121)
  - [FrostUnsealView.swift:418-436](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FrostUnsealView.swift#L418-L436)
  - [PlungeSealSheet.swift:8-15](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L8-L15)、[PlungeSealSheet.swift:432-453](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L432-L453)
- **问题根因**：
  1. `RootTimelineView` 在 `onRequestSequel` 回调中直接写了 `_ = prevId` 丢弃前驱 ID，且 `PlungeSealSheet` 根本没有 `previousEchoId: UUID?` 入参，`commitSeal` 调用 `model.sealEcho` 时未传 `previousEchoId`，导致 `.echoContinued` 事件在全工程 UI 中永远不会被写入，`PastArchiveView` 的「连载」区块永远为空。
  2. `FrostUnsealView.saveReflectionAndClose` 在 `fullScreenCover` 尚未完成关闭动画时同一帧同步调用 `dismiss()` 与 `showComposeSheet = true`，在 iOS UIKit/SwiftUI 模态栈中极易触发转场冲突导致新建面板无法弹出。
- **具体修复方案**：
  1. 在 `RootTimelineView` 新增 `@State private var pendingSequelPrevId: UUID? = nil`，在 `fullScreenCover` 的 `onDismiss` 中检查若有待续集任务再拉起 `showComposeSheet = true`。
  2. 为 `PlungeSealSheet` 增加 `let previousEchoId: UUID?` 并透传至 `model.sealEcho(..., previousEchoId: previousEchoId)`，关闭面板时重置 `pendingSequelPrevId = nil`。

---

### P0-04｜[假实现与数据黑洞] 暗房拍照、历史留声回放与 24 段声纹包络全链路断裂，`darkroomDevelop` 着色器为死代码
- **文件与行号**：
  - [RootTimelineView.swift:122-128](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L122-L128)
  - [EchoModels.swift:151-178](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoModels.swift#L151-L178)、[EchoModels.swift:202-230](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoModels.swift#L202-L230)
  - [VoiceCaptureService.swift:6-104](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/VoiceCaptureService.swift#L6-L104)
  - [EchoShaderModifiers.swift:40-45](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoShaderModifiers.swift#L40-L45)
- **问题根因**：
  1. **暗房拍照假实现**：`pickedPhotoItem` 回调完全没有调用 `loadTransferable(type: Data.self)` 读取图片字节、未落盘加密图像资产、未提取 `palette3` 三主色，仅仅把 `draftText` 改成一句固定文案后清空 `pickedPhotoItem = nil`。`echoDarkroomDevelop` 修饰器在全工程 **0 次调用**。
  2. **留声无录音落盘与回放**：`VoiceCaptureService` 注释宣称支持「150ms 柔和浮出回放服务」，实际既未创建 `AVAudioFile` 保存 `.m4a`，也无任何 `AVAudioPlayerNode` / 低通滤波回放实现。
  3. **24 段声纹包络写入即丢弃**：`EchoLedgerState.apply` 第 202 行 `case let .momentCreated(momentId, rawText, _, _, _):` 用下划线直接丢弃了 `palette3` 与 `envelope24`，且 `EchoProjection` 结构体根本没有声明 `palette3`、`envelope24`、`mediaAssetPath` 字段！所有录音提取的真实声纹包络一落盘重放即彻底蒸发，全应用声纹退化为纯文本哈希。
- **具体修复方案**：
  1. 在 `EchoLedgerState.rawMoments` 与 `EchoProjection` 中补齐 `palette3: [String]?`、`envelope24: [Float]?`、`mediaRelativePath: String?` 字段并在各视图 `AcousticGlyphView` 中传入 `echo.envelope24`。
  2. 在 `RootTimelineView` 选图后用 `CoreImage` / `CGContext` 提取 3 个主色 Hex 存入 `palette3` 并将照片写入本地 `media/` 目录；在 `FutureDepthView` 渲染 3 色弥散光斑，在 `FrostUnsealView` 挂载 `.echoDarkroomDevelop(progress: frostProgress, reduceMotion: reduceMotion)` 实现 900ms 显色。
  3. 在 `VoiceCaptureService` 中同步将麦克风 tap 流写入本地 `.m4a` 文件，并在 `FrostUnsealView` 开封澄澈时用 `AVAudioEngine` + `AVAudioUnitEQ`（150ms 低通扫频打开）回放历史原声。

---

### P0-05｜[功能错误] Mac 端「手机开」按钮逻辑写反：不仅无法隐藏/移交，还会原地刷增改期次数
- **文件与行号**：
  - [MenuBarDashboardView.swift:175-180](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/MenuBarDashboardView.swift#L175-L180)
  - [EchoAppModel.swift:87-98](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L87-L98)、[EchoAppModel.swift:310-317](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L310-L317)
- **问题根因**：
  「手机开」调用了 `model.rescheduleEcho(echoId: arrived.id, addDays: 0)`，将 `trigger` 改为 `.onDate(Date())` 并令 `rescheduleCount += 1`。紧接着下一帧计算 `arrivedEchoes` 时，`target <= Date()` **依然成立**！结果卡片在 Mac 菜单栏纹丝不动、无法收起，每点一次还污染一次拖延改期计数 `rescheduleCount`；同时 `defaultSharedDirectory()` 仅指向本机 `Application Support`，并未接入切片排期要求的 iCloud Drive 共享目录或 CloudKit，手机端根本收不到。
- **具体修复方案**：
  1. 新增专门事件 `.echoDeferredToMobile(echoId: UUID, until: Date)`（或在 Mac 本机记录 `handedOffEchoIds: Set<UUID>`，亦可顺延至当晚 `20:30` 且不计入 `rescheduleCount`），点击后立即从 Mac 菜单栏收起并提示「已留待今晚在 iPhone 开封」。
  2. 若处于 10 日切片期，支持在设置中选择或自动挂载 `FileManager.default.url(forUbiquityContainerIdentifier:)` / iCloud Drive 共享文件夹以打通双端 `events.jsonl`。

---

### P0-06｜[功能假死] iOS「一键无损导出」仅写入沙盒私有 `/tmp` 且不拉起分享/文件保存器，用户根本拿不到导出文件
- **文件与行号**：
  - [PastArchiveView.swift:220-233](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PastArchiveView.swift#L220-L233)
  - [EchoAppModel.swift:338-346](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L338-L346)
- **问题根因**：
  `model.exportFullArchive()` 将导出目录生成在 `FileManager.default.temporaryDirectory`。Mac 端用 `NSWorkspace.shared.activateFileViewerSelecting` 打开了 Finder，但 iOS 端 `PastArchiveView` 只显示了一行文字 `"已无损导出至：Echo_Export_..."`，未弹出 `ShareLink`、`.fileExporter` 或 `UIActivityViewController`。在 iOS 沙盒机制下，应用私有 `tmp/` 目录对用户和系统「文件」App 完全不可见且随时会被系统清理，导致「数据主权永久免费导出」在 iOS 上形同虚设。
- **具体修复方案**：
  在 `PastArchiveView` 导出完成后通过 `.fileExporter`（导出文件夹 `FileWrapper`）或打包/传入 `ShareLink(item: url)` 调起系统分享面板，让用户可真实保存到「文件」App 或 AirDrop 到 Mac。

---

### P0-07｜[macOS 沙盒合规 & 资源泄漏] `EchoMac.entitlements` 为空字典，且 `Security-Scoped Resource` 每次刷新永久泄漏内核句柄
- **文件与行号**：
  - [EchoMac.entitlements:1-5](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/EchoMac.entitlements#L1-L5)
  - [EchoAppModel.swift:350-411](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L350-L411)
  - [MenuBarDashboardView.swift:295-315](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/MenuBarDashboardView.swift#L295-L315)
- **问题根因**：
  1. `EchoMac.entitlements` 是空 `<dict/>`，既未开启 `com.apple.security.app-sandbox`，也未声明 `com.apple.security.files.user-selected.read-only`。在无该 entitlement 时调用 `url.bookmarkData(options: [.withSecurityScope])` 会抛出错误被 `try?` 静默吞成 `nil`，重启后一旦开启真实沙盒立即失去所有目录权限。
  2. `EchoAppModel.resolveURL(for:)` 第 405 行调用 `_ = resolved.startAccessingSecurityScopedResource()` 后，**全工程没有任何一处调用 `stopAccessingSecurityScopedResource()`**！每次 `refreshRepos()` 都会泄漏一个内核安全作用域句柄，直至耗尽 macOS 单进程上限导致后续所有文件读取静默失败。
  3. `bookmarkDataIsStale`（第 398 行）被忽略未回写更新；`openRepoInEditor`（第 308 行）直接用裸路径 `URL(fileURLWithPath: status.repo.path)` 而非解析后的安全作用域 URL。
- **具体修复方案**：
  1. 在 `EchoMac.entitlements` 中补齐：
     - `com.apple.security.app-sandbox` = `true`
     - `com.apple.security.files.user-selected.read-only` = `true`
  2. 将安全作用域访问收敛为作用域闭包 `withSecurityScopedURL(for: repo) { url in defer { url.stopAccessingSecurityScopedResource() }; return gitReader.readSnapshot(at: url) }`，并在 `isStale == true` 时重新生成 `bookmarkData` 写回 `repos.json`。

---

### P0-08｜[macOS 系统表面] `⌥⌘E` 并非全局快捷键（后台完全失效），且无边框 `NSPanel` 无法成为 Key Window 导致无法打字
- **文件与行号**：
  - [EchoMacApp.swift:43-50](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/EchoMacApp.swift#L43-L50)、[project.yml:54](file:///Users/leoyuan/.t3/projects/project/project.yml#L54)
  - [QuickInputBarController.swift:24-51](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/QuickInputBarController.swift#L24-L51)
- **问题根因**：
  1. **假全局快捷键**：`EchoMac` 设置了 `LSUIElement = YES`（无 Dock 图标菜单栏常驻应用），而 `⌥⌘E` 仅绑定在 `Window("sunday-studio")` 的 SwiftUI `.commands` 上。当用户在 Cursor / Xcode / 浏览器中工作时，`EchoMac` 不处于前台且主窗口未打开，按 `⌥⌘E` **完全无响应**。
  2. **无边框 `NSPanel` 拒绝键盘焦点**：`makePanel` 使用了 `styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView]`。在 AppKit 中，不含 `.titled` 的原生 `NSPanel` 默认 `canBecomeKey == false`！调用 `panel.makeKeyAndOrderFront(nil)` 后，面板里的 `TextField` 根本拿不到键盘焦点、也无法唤起中文输入法候选框；同时第 25 行调用已废弃的 `NSApp.activate(ignoringOtherApps: true)` 又与 `.nonactivatingPanel` 自相矛盾，强行抢走底层 IDE 焦点。
  3. 固定高度 `150pt`（第 34 行）在展开「+ 小注」或展示 3 条「问回声」结果时直接裁切底部按钮；注释承诺的「Tab 瞬切问回声」也未绑定 `.onKeyPress(.tab)`。
- **具体修复方案**：
  1. 自定义子类 `final class EchoFloatingPanel: NSPanel { override var canBecomeKey: Bool { true }; override var canBecomeMain: Bool { false } }`，配合 `.titled` + `titleVisibility = .hidden` + `titlebarAppearsTransparent = true`（或重写 `canBecomeKey`），移除与 `.nonactivatingPanel` 冲突的 `NSApp.activate`，启用 `panel.isMovableByWindowBackground = true` 与自适应内容高度（`NSHostingController` `sizingOptions = .intrinsicContentSize`）。
  2. 使用 Carbon `RegisterEventHotKey`（App Sandbox 兼容，无需辅助功能权限）注册真正的系统级全局热键 `⌥⌘E`，并在 `QuickInputBarView` 补上 `.onKeyPress(.tab)` 切换记录/问回声模式。

---

### P0-09｜[并发安全与音频生命周期] `VoiceCaptureService` 存在实时音频线程竞争、模拟器/蓝牙空采样率崩溃、长按松手竞态永不停止录音、以及打断系统音乐不恢复
- **文件与行号**：
  - [VoiceCaptureService.swift:1-104](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/VoiceCaptureService.swift#L1-L104)
  - [RootTimelineView.swift:471-483](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L471-L483)
- **问题根因**：
  1. **`@preconcurrency` 掩盖真实多线程竞争**：第 1、4 行用 `@preconcurrency import` 压制了 Swift 6 并发检查；第 57 行 `installTap` 回调运行在 CoreAudio 实时 IO 线程，直接跨线程访问非线程安全的 `SFSpeechAudioBufferRecognitionRequest`，与 `@MainActor` 上的 `stopAndCollect()`（`request.endAudio()`）形成数据竞争；且在实时音频线程以 ~43Hz 频率不断创建非结构化 `Task { @MainActor in ... }`。
  2. **无效音频格式闪退**：当模拟器无音频输入设备或蓝牙耳机切换路由瞬间，`inputNode.outputFormat(forBus: 0)` 的 `sampleRate == 0` 或 `channelCount == 0`，调用 `installTap` 会直接抛出 Swift `do/catch` 无法捕获的 Objective-C `NSException` 导致闪退。
  3. **长按快速松手导致麦克风永久挂起录音**：`RootTimelineView.swift:474` 中 `pressing: true` 异步启动 `Task { await voice.startRecording() }`；若用户在权限弹窗或引擎启动完成前松手，`pressing: false` 看到 `voice.isRecording == false` 不执行停止，几十毫秒后 `startRecording()` 完成启动，麦克风将**一直后台录音且界面无法关闭**！
  4. **音频会话未反激活**：`startRecording()` 设置 `.duckOthers` 压低了用户正在听的音乐音量，`stopAndCollect()` 却从未调用 `AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)`，导致系统音乐音量一直被压低，且未监听 `AVAudioSession.interruptionNotification`（来电中断）。
- **具体修复方案**：
  1. 增加 `private var wantsRecording = false` 状态位：按下置 `true`、松手置 `false`；`startRecording()` 在每个 `await` 返回后检查 `guard wantsRecording else { stopAndCollect(); return }`。
  2. `installTap` 前严格校验 `format.sampleRate > 0 && format.channelCount > 0`；使用线程安全锁或 `AsyncStream` 节流（如每 50ms 推送一次振幅）替代 43Hz `Task` 分配。
  3. `stopAndCollect()` 末尾调用 `try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)`，并注册来电/路由中断通知自动安全收尾。

---

### P0-10｜[Metal 着色器渲染 Bug] `frostDissolve` 与 `darkroomDevelop` 违反预乘 Alpha（Premultiplied Alpha）约束，圆角卡片四角会出现发光方框杂边
- **文件与行号**：
  - [EchoShaders.metal:49-104](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoShaders.metal#L49-L104)
- **问题根因**：
  SwiftUI `.layerEffect` 与 `.colorEffect` 传入/传出的像素均为**预乘 Alpha（Premultiplied Alpha，要求 `rgb <= a`）**。在 `FrostUnsealView` 的 `28pt` 圆角卡片外侧四个透明角落，`original = layer.sample(position)` 的 `original.a == 0.0`。然而 `frostDissolve` 第 79–84 行直接将不透明的 `frostTint` 与 `amberEdge` 混入 `blended` 并返回 `half4(blended, original.a)`（即 `rgb > 0, a == 0`）！在 Metal Porter-Duff `source-over` 合成（`dst = src.rgb + dst.rgb * (1 - src.a)`）下，`a == 0` 但 `rgb > 0` 的像素会变成**纯加法发光矩形**，导致圆角卡片四个外角出现明显的亮斑/灰块方框伪影。`darkroomDevelop` 第 99–103 行对 `grain` 的叠加存在完全相同的预乘越界问题。
- **具体修复方案**：
  在 `frostDissolve` 开头对 `original.a < 0.001h` 直接 `return half4(0.0h);`，或者在解预乘/混合后严格按 `original.a` 重新预乘：
  ```metal
  if (original.a <= 0.001h) { return half4(0.0h); }
  half3 unpremul = original.rgb / original.a;
  // ...基于 unpremul 计算 frosted 与 blended...
  return half4(clamp(blended, 0.0h, 1.0h) * original.a, original.a);
  ```
  `darkroomDevelop` 同理将 `developed` 乘回 `color.a`。

---

## 二、P1 级问题（强烈建议修复以提升品质 · 共 11 项）

### P1-01｜[性能与触感硬伤] `HapticsEngine.prepareEngineIfNeeded()` 漏写判空守卫，每次棘轮/擦霜微震都在主线程重建并同步启动 `CHHapticEngine`！
- **文件与行号**：[HapticsEngine.swift:18-34](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/HapticsEngine.swift#L18-L34)、[HapticsEngine.swift:146-162](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/HapticsEngine.swift#L146-L162)
- **问题根因**：`prepareEngineIfNeeded()` 仅检查了 `guard supportsHaptics else { return }`，**漏写了 `guard engine == nil else { return }`**！导致沉封拖拽每过一档、拂霜每滑过 5%（连续 20 次 `playFrostGrainTick`）、拾声拨盘每次跳格，都会在 `@MainActor` 上新建 `CHHapticEngine()` 并同步调用阻塞式的 `try eng.start()`（跨进程连接 `hapticd` 耗时 15–40ms），不仅直接把 120fps 拖成掉帧卡顿，还因旧 `engine` 被释放而瞬间掐断正在播放的连续水波尾音或三连回声触感。
- **具体修复方案**：第 19 行后立即加上 `guard engine == nil else { return }`；并在应用进入后台时允许系统自动挂起，回前台由 `resetHandler` 或惰性 `engine == nil` 恢复。

---

### P1-02｜[交互手感 Bug] `FrostUnsealView` 拂霜进度按回调次数固定 `+10`（120Hz 屏幕轻触微抖 83ms 即瞬间炸开），且无真实擦除轨迹记忆
- **文件与行号**：[FrostUnsealView.swift:193-209](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FrostUnsealView.swift#L193-L209)
- **问题根因**：`DragGesture(minimumDistance: 0).onChanged` 中直接写了 `scrubDistance += 10`，未计算真实手指位移距离 `hypot(dx, dy)`！在 120Hz ProMotion 屏幕上手指按住不动产生微米级采样抖动，10 帧（仅 **0.083 秒**）就会累加 `scrubDistance = 100`（`100 / 280 = 35.7% >= 35%`）瞬间触发 `revealCompletely()`，完全丧失「亲手拂散冰霜」的阻尼仪式感；同时着色器只接收单点 `touchPoint`，手指移向另一侧时原处又重新结霜。
- **具体修复方案**：记录 `@State private var lastDragPoint: CGPoint?`，仅按真实欧氏距离累加 `hypot(loc.x - prev.x, loc.y - prev.y)`（并在 `onEnded` 清空 `lastDragPoint`），将全屏擦除阈值设为约 `320pt` 真实滑动路程；可通过 4×4 网格命中集合统计真实擦除覆盖面积比例（≥35% 格被划过即澄澈）。

---

### P1-03｜[交互人体工学冲突] `PlungeSealSheet` 下拖沉封与系统下拉关闭 Sheet、`TextEditor` 滚动三方抢手势，且起拖瞬间布局跳变、缺少「减弱动态效果」降级
- **文件与行号**：
  - [RootTimelineView.swift:91-103](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L91-L103)
  - [PlungeSealSheet.swift:217-289](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L217-L289)、[PlungeSealSheet.swift:334-377](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L334-L377)
- **问题根因**：
  1. `PlungeSealSheet` 作为 `.sheet` 弹出且开启了 `.presentationDragIndicator(.visible)`、未加 `.interactiveDismissDisabled()`。用户在卡片上向下轻拖选归来日时，极易直接触发系统下拉关闭 Sheet，导致写好的内容未保存直接丢失！
  2. 起拖瞬间（`isDraggingPlunge = true`），`hookProposal` 建议条从 `VStack` 移除（上移约 `64pt`），下方 5 档刻度尺又突然插入 `VStack`，造成视觉跳变。
  3. 完全未读取 `@Environment(\.accessibilityReduceMotion)`，违反 v3.3 §9「减弱动态效果开启时自动切换为水平日期点选胶囊」的无障碍规范。
  4. 第 46–51 行第 1 档「明早 09:30」无条件执行 `byAdding: .day, value: 1`：当用户在深夜 `00:30`（仍处于 `22:00–03:00` 夜航窗口）拖动第 1 档时，会被错误封存到**后天早上 09:30**（33 小时后），与 `QuickHookParser.nextMorningNineThirty` 逻辑不一致！
- **具体修复方案**：
  1. 在 `PlungeSealSheet` 挂载 `.interactiveDismissDisabled(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isDraggingPlunge)`（仅通过左上角「取消」关闭）。
  2. 预留固定高度槽位或用 `ZStack` 原地叠换顺手钩与 5 档刻度尺消除高度跳变；当 `reduceMotion == true` 时直接常驻渲染 5 枚水平点选日期胶囊。
  3. 抽离共用 `EchoDateCalculator.nextMorningNineThirty(from:calendar:)`（`hour < 9` 取当天 `09:30`，否则取次日 `09:30`），统一 `QuickHookParser` 与 `PlungeSealSheet`。

---

### P1-04｜[端侧模型与竞态 Bug] `OnDeviceHookAdvisor` 篡改隔夜回声「明早 09:30」时间，且 `PlungeSealSheet` 未取消旧推理任务导致过期结果回写覆盖
- **文件与行号**：
  - [OnDeviceHookAdvisor.swift:78-94](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/OnDeviceHookAdvisor.swift#L78-L94)
  - [PlungeSealSheet.swift:412-430](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L412-L430)
- **问题根因**：
  1. 夜里 23:30 用户输入焦虑句，第 1 层 `QuickHookParser` 正确算出 `returnDate = 明早 09:30`、`isOvernightSuggestion = true`。550ms 后第 2 层 `FoundationModels` 返回 `suggestedDays = 1`，第 81 行将其覆写为 `calendar.date(byAdding: .day, value: 1, to: now)`（即**次日深夜 23:30**），却在第 90 行保留了 `isOvernightSuggestion = true`！界面上写着「☾ 隔夜回声 · 留到明早再看？」，点封存却封到了明晚 23:30。
  2. `PlungeSealSheet.refreshHook` 每次按键都新建非结构化 `Task` 且不取消上一个 `Task`；在 `await model.enhancedHookProposal(for: captured)` 耗时 1–3 秒返回后（第 423 行），**未再次检查 `guard captured == text, !Task.isCancelled`**，导致旧句子的慢速模型结果直接覆盖用户刚改完的新文本类型和日期。
- **具体修复方案**：
  1. 在 `OnDeviceHookAdvisor` 中若 `fallback?.isOvernightSuggestion == true`（或处于夜航时段且 `clampedDays == 1`），保留 `fallback.returnDate`（明早 `09:30`）与 `fallback.displayDateLabel`，仅用端侧大模型增强 `kind` 与脱敏 `topic`。
  2. 在 `PlungeSealSheet` 保存 `@State private var hookTask: Task<Void, Never>?`，每次 `refreshHook` 先 `hookTask?.cancel()`，并在 `await` 返回后二次校验 `guard !Task.isCancelled, captured == text else { return }`。

---

### P1-05｜[AppIntents & 通知调度] 快捷指令封存忽略非估时日期、多实例状态分裂且漏发通知；同日多回声通知互相覆盖吞没早间提醒
- **文件与行号**：
  - [EchoAppIntents.swift:24-58](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppIntents.swift#L24-L58)
  - [EchoAppModel.swift:469-482](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L469-L482)
- **问题根因**：
  1. `SealEchoIntent.perform()` 第 30 行写为 `let resolvedDays = daysLater ?? Int(proposal?.estimatedDays ?? 3)`。但 `proposal?.estimatedDays` **仅在 `kind == .estimate` 时非空**！用户通过 Siri/操作按钮说「我赌两周后发布」（`kind == .prediction`，`estimatedDays == nil`）会被强制改成 3 天后；说「明早再看」（`estimatedDays == 0.5`，`Int(0.5) == 0`，`max(1, 0) == 1`）会被封到 24 小时后的深夜而非明早 09:30。
  2. `SealEchoIntent` 自建独立 `EchoEventStore` 直接写盘：既未调用通知调度，也不会通知正在内存驻留的 `EchoAppModel` 重新 `load()`（导致主 App 内存 `localSeq` 与 `ledger` 陈旧），且无 `NSFileCoordinator` 协调跨进程文件追加。
  3. `scheduleRespectfulNotification` 用固定 `"echo-daily-\(dayKey)"` 作为请求 ID。`UNUserNotificationCenter.add` 遇到同 ID 会直接**覆盖旧请求**：若已有明早 `09:30` 到期的隔夜回声，后封存一条明晚 `22:00` 到期的回声会把 `09:30` 的提醒覆盖掉，导致早间零提醒；此外在提前开封、延期（`rescheduleEcho`）或已判定后从未清理/更新对应挂起通知。
- **具体修复方案**：
  1. `SealEchoIntent` 若 `daysLater == nil` 直接优先采用 `proposal?.returnDate`；通过进程内共享单例或 `CFNotificationCenterGetDarwinNotifyCenter` + `scenePhase == .active` 触发 `model.bootstrap()` 重载并统一重算挂起通知。
  2. 将通知同步改为幂等重算函数 `reconcileNotifications(for: inTransitEchoes)`：按日聚合所有未开封到期回声，每日仅对**当天最早到期时刻**（或统一晨间 09:30）注册 1 条通知，开封或改期后自动重算移除失效通知。

---

### P1-06｜[功能残缺] 多项 v3.3 核心功能仅写了展示壳，缺少写入/交互入口（「回声叠」打不开、改口录零写入、情境留言零写入、在路上无法延期、前 90 秒无下拖、45 秒 Demo 残留）
- **文件与行号**：
  - [RootTimelineView.swift:19](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L19)、[RootTimelineView.swift:263-292](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L263-L292)
  - [EchoAppModel.swift:87-98](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L87-L98)、[First90SecondsView.swift:26-28](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/First90SecondsView.swift#L26-L28)、[First90SecondsView.swift:81-97](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/First90SecondsView.swift#L81-L97)
  - [EchoModels.swift:37-38](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoModels.swift#L37-L38)、[EchoModels.swift:124](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoModels.swift#L124)
- **问题根因**：
  1. **「回声叠」死锁**：`RootTimelineView` 定义了 `@State private var showStackExpanded = false`，但全文件没有任何按钮或手势将其置为 `true`；且展开分支写了 `arrived.prefix(3)`，第 4 声起被硬截断。
  2. **45 秒体验回声污染「今天」主屏**：`inTransitEchoes` 过滤了 `!echo.isOnboardingDemo`，但 `arrivedEchoes` **漏掉了 `!echo.isOnboardingDemo` 过滤**！只要用户在 `First90SecondsView` 未完成判定就点「直接进入」或点「稍后」关闭，那条 45 秒 Demo 回声就会永久卡在正式「今天」主屏上。且 `First90SecondsView` 第一步仅有一个普通按钮「沉封至三天后」，缺失 v3.3 §6 规定的首次 5 档下拖手感教学，连续快点还会开启多个未取消的 45 秒倒计时 `Task`。
  3. **「改口录」与「情境留言」无生产路径**：`EchoEventPayload.stanceFlipped` 与 `ReturnTrigger.onRepoReturn` / `.onPersonMeet` 在双端 UI 中没有任何触发或创建入口，导致回声镜第 4 张卡「改口录」与仓库情境留言在真实使用中永远无法产生数据。
  4. **「在路上」缺少延期入口**：`FutureDepthView` 只有长按提前开封，未挂载 `model.rescheduleEcho` 供承诺/估时无羞耻延期（v3.3 §3.3）。
- **具体修复方案**：
  1. `arrivedEchoes` 增加 `&& !echo.isOnboardingDemo`（`First90SecondsView` 直接通过 `demoEchoId` 读取即可）；为「回声叠」底部提示绑定点击切换 `showStackExpanded.toggle()` 并移除展开态 `.prefix(3)` 限制。
  2. 在 `FrostUnsealView` 判定 `.miss`（想法改变）时提供轻开关「记入改口录」写入 `.stanceFlipped`；在 Mac `MenuBarDashboardView` 仓库行与 `PlungeSealSheet` 增加「回到某仓库时留言」选项；在 `FutureDepthView` 为承诺/估时卡片提供快捷顺延菜单（+3天 / +7天）。

---

### P1-07｜[语法解析盲区] `QuickHookParser` 不支持「明天 / 下周X / 6天以上中文数字」，导致口语估时与消歧失效
- **文件与行号**：[QuickHookParser.swift:100-152](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/QuickHookParser.swift#L100-L152)
- **问题根因**：
  1. `parseDurationDays` 的中文词表仅写了「一天」到「五天」、「一周」、「两周」、「半个月」、「一个月」，未写「明天」「后天」「六天/七天/八天/十天」，更完全没有解析方案 v3.3 §3.1 与 §14.1 反复强调的「周几 / 下周三」及 `NSDataDetector`！
  2. 因为 `detectKind` 第 107 行要求 `if hasDuration && estimateCues.contains(...)`，用户输入「这个接口明天搞定」「下周三上线」「六天写完」时，`parsedDays` 为 `nil`，导致整条顺手钩直接返回 `nil` 彻底哑火。
- **具体修复方案**：
  补齐中文数词（一至十、半、两）通用转换、支持「明天/后天/大后天/本周末/下周[一二三四五六日天]」与 `NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)`，并在 `formatExplicitLabel` 中同时拼出星期几与几月几日（如 `下周三 · 12月2日`）。

---

### P1-08｜[Git 解析器缺陷] `GitContextReader` 不支持 `packed-refs` 与 Worktree、`dirtyFileCount` 永远为 0、`readCommitSpanDays` 错算成建仓总寿命
- **文件与行号**：[GitContextReader.swift:8-56](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/GitContextReader.swift#L8-L56)
- **问题根因**：
  1. 真实仓库执行过 `git gc` 或刚 `clone` 后，分支引用保存在 `.git/packed-refs` 中而非散落文件 `.git/refs/heads/<branch>`；且 `git worktree`（如 T3 Code 常用工作树）的 `.git` 是指向 `gitdir: ...` 的文本文件而非目录。当前代码遇到这两种常见情况直接拿不到 commit hash 或返回 `nil`。
  2. `dirtyFileCount` 硬编码为 `0`（第 43 行），未读取 `.git/index` 或工作区文件修改状态。
  3. `readCommitSpanDays` 直接取 `.git/logs/HEAD` 第一行与最后一行的时间差——`logs/HEAD` 记录的是本地仓库自克隆以来所有切分支与提交的历史，算出来的是仓库总年龄而非当前分支工期（且该方法在业务层尚未接入估时对账）。
- **具体修复方案**：
  1. 检测 `.git` 若为普通文件则解析 `gitdir:` 指向真实 Git 目录；当散落 ref 文件不存在时回退扫描 `packed-refs` 对应行。
  2. `readCommitSpanDays` 改为读取 `.git/logs/refs/heads/<branchName>` 的首尾记录以精确计算当前特性分支的实际开发天数，并在 Mac 估时回声收口时自动填入「可能相关的痕迹」。

---

### P1-09｜[Liquid Glass 与设计系统] 顶栏 `.glassEffectID` 挂载在非玻璃视图导致液态形变失效、内容卡片滥用 Liquid Glass、同屏琥珀色达 5–6 处违背「最多一处」铁律
- **文件与行号**：
  - [RootTimelineView.swift:135-143](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L135-L143)、[RootTimelineView.swift:179-198](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L179-L198)、[RootTimelineView.swift:294-362](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L294-L362)
  - [FutureDepthView.swift:146-151](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FutureDepthView.swift#L146-L151)
  - [EchoTheme.swift:71-85](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoTheme.swift#L71-L85)
- **问题根因**：
  1. **Liquid Glass 形变失效与层级错用**：`navPill` 中选中胶囊仅用了 `Capsule().fill(...).glassEffectID("activeNav", in: glassNamespace)`，未对该子视图本身施加 `.glassEffect(...)`，导致 `GlassEffectContainer` 内的原生玻璃流体过渡不生效；反之，`RootTimelineView` 的归来大卡与 `FutureDepthView` 滚动列表中的多张内容卡全部套用了 `.echoLiquidGlass(interactive: true)`，既违背 Apple HIG（Liquid Glass 仅用于悬浮导航/控制层，禁止堆叠于滚动内容卡），也违背 v3.3 §8「内容卡片 0.5pt 极细亮边浮于底上，操作层采用原生 Liquid Glass」且增加 GPU 离屏模糊开销。
  2. **琥珀色泛滥**：v3.3 §8 规定「全产品唯一彩色回声琥珀，同屏最多一处」，但 `arrivedHeroCard` 单张卡片内同时出现圆点、押注徽章、声纹图标、「拂霜开封」文字+箭头、玻璃染色共 **5 处琥珀色**，Mac `MenuBarDashboardView` 同屏更达 **6 处琥珀色**，削弱了器物克制感。
  3. **双时空字体混用与缺字回退**：v3.3 §8 明确「现在用黑体（行高 1.45），过去用宋体（Songti SC / New York，行高 1.65）」；但「今天」「过去」「在路上」「收工留一句」等**当下界面一级标题**全部误用了 `EchoTypography.pastHero`（宋体），且 `.custom("Songti SC", ...)` 在未预装宋体的英文系统 iOS 设备上无 `New York`（`.system(..., design: .serif)`）衬线回退。
- **具体修复方案**：
  1. `navPill` 选中指示器改用 `.glassEffect(.regular.interactive(), in: Capsule()).glassEffectID(...)`；归来卡与在路上卡片改回 `.echoPaperCard`（在路上卡片叠加轻量磨砂材质而非交互态 Liquid Glass）。
  2. 严格收敛琥珀色：每屏仅保留当前最核心的一处视觉焦点（如归来卡片的声纹圆点或主行动文字），其余徽章降为 `inkSecondary`。
  3. 界面栏目标题统一改为 `presentTitle`（黑体），仅历史原话、昨日留话与已定形引言使用宋体，并在无中文宋体环境下回退至 `.system(..., design: .serif)`。

---

### P1-10｜[动效细节] `echoRipple` 波源坐标硬编码为 `(195, 460)` 且在 `0.72s` 处未衰减归零即突兀切断
- **文件与行号**：
  - [RootTimelineView.swift:20](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L20)、[RootTimelineView.swift:86-89](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L86-L89)、[RootTimelineView.swift:576](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L576)
  - [EchoShaders.metal:24-46](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoShaders.metal#L24-L46)
- **问题根因**：
  1. `rippleOrigin` 写死为 `CGPoint(x: 195, y: 460)`，在 iPhone Pro Max（宽 `440pt`）或小屏机型上明显偏离中心与回声键真实几何中心。
  2. 在 `elapsed = 0.72s` 时波前 `waveFront = 302pt` 处 `localTime ≈ 0`，此时 `exp(-decay * localTime) == 1.0`、`band == 1.0`，波峰振幅仍满载，第 87 行直接将 `rippleStartDate = nil` 关闭修饰器会导致屏幕边缘像素发生 1 帧瞬间跳回的肉眼可见闪烁。
- **具体修复方案**：
  使用 `GeometryReader` 获取真实容器尺寸设置 `CGPoint(x: size.width * 0.5, y: size.height * 0.68)`；并在 `echoRipple` 中乘上全局时间淡出包络 `smoothstep(0.75, 0.48, elapsed)` 保证修饰器卸载前位移平滑归零。

---

### P1-11｜[存储与工程配置] `EchoEventStore` 未按方案采用 SQLite WAL + FTS5、无文件锁且静默吞掉损坏行；`Package.swift` 与 `project.yml` 最低系统版本不一致
- **文件与行号**：
  - [EchoEventStore.swift:65-120](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoEventStore.swift#L65-L120)、[EchoEventStore.swift:238-244](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoEventStore.swift#L238-L244)、[EchoEventStore.swift:295-303](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoEventStore.swift#L295-L303)
  - [Package.swift:6-9](file:///Users/leoyuan/.t3/projects/project/Package.swift#L6-L9)、[project.yml:4-7](file:///Users/leoyuan/.t3/projects/project/project.yml#L4-L7)
- **问题根因**：
  1. 方案 v3.3 §11.1 与 §11.3 明确规定「本地唯一真源：SQLite 只追加事件流（WAL 模式）+ SQLite FTS5」，当前 `EchoEventStore` 实为纯文本 `events.jsonl` 全量读入内存 + `O(N)` 字符串包含遍历；多入口（主进程与 `AppIntents` 或 iCloud Drive 同步）同时 `seekToEnd` 写入无文件锁保护，且 `load()` 用 `try?` 静默丢弃解析失败行。
  2. `HostIdentifier.current` 在所有 iOS 设备上硬编码返回 `"ios-device"`，若用户同时拥有 iPhone 与 iPad，双端事件会出现 `(deviceId, localSeq)` 序号冲突。
  3. `exportOpenArchive` 导出单条 Markdown 文件名只替换了 `/` 和 `:`，未清洗换行符、`..` 或敏感词，且未过脱敏提示。
  4. `Package.swift` 声明 `.iOS(.v18), .macOS(.v15)`，而 `project.yml` 声明 `26.0`（Xcode 工程级 `SWIFT_VERSION` 仍残留 `5.0`，Target 级为 `6.0`）。
- **具体修复方案**：
  1. 若 10 日切片期保留 `events.jsonl` 作为过渡，必须补上 `NSFileCoordinator` 协调读写、损坏行告警备份，并将 iOS `deviceId` 改为首次启动持久化于 `UserDefaults` 的 `ios-\(UUID)`；进入 TestFlight 前迁移至 SQLite WAL + FTS5。
  2. 对齐 `Package.swift` 与 `project.yml` 平台版本及工程级 `SWIFT_VERSION: "6.0"`。

---

## 三、P2 级问题（后续迭代优化 · 共 5 项）

### P2-01｜[渐进显露策略] 首日未严格隐藏「小注」「封缄预告卡」「遥相呼应」，违背 Day 0–2 极简原则
- **文件与行号**：[PlungeSealSheet.swift:161-169](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PlungeSealSheet.swift#L161-L169)、[FutureDepthView.swift:112-119](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/FutureDepthView.swift#L112-L119)、[EchoAppModel.swift:451-461](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L451-L461)
- **问题根因**：v3.3 §1.1–1.2 规定「小注」Day 3 解锁、「封缄预告卡」Day 7 解锁、「遥相呼应」Day 14 且累计 ≥10 条才偶发；当前代码在 Day 0 第 2 条记录即全部暴露并触发遥相呼应。
- **具体修复方案**：在 `EchoAppModel` 中基于最早事件日期与 `ledger.echoes.count` 计算渐进显露阶段枚举（并提供设置项供开发者自测一键全开）。

---

### P2-02｜[连载分支与拾声随机性] 连载树遇到同源多续集时静默丢弃分支；「拾声」取模算法重复抽中同一条且未记入北极星
- **文件与行号**：[EchoAppModel.swift:141-159](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/EchoAppModel.swift#L141-L159)、[PastArchiveView.swift:298-308](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/PastArchiveView.swift#L298-L308)
- **问题根因**：
  1. `serializedThreads` 使用 `byPrev[cursor]?.first?.1` 单链遍历，若同一声回声衍生出两条续集，第二条分支会被丢弃。
  2. `EchoTunerSheet` 用 `Int(dialValue) % echoes.count` 选择回声，滑块停在相近刻度会反复抽中同一声，白白消耗每日 3 次拾声额度。
- **具体修复方案**：`EchoTunerSheet` 维护 `pickedIds: Set<UUID>` 从未抽中集合中抽样；`serializedThreads` 按时间排序或支持树状展开。

---

### P2-03｜[周日收口筛选与分享卡矩阵] `SundayReviewWindowView` 未按自然周过滤素材，且 U8 后三款分享卡尚未补齐
- **文件与行号**：[SundayReviewWindowView.swift:68-105](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/SundayReviewWindowView.swift#L68-L105)、[SundayReviewWindowView.swift:171-173](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/SundayReviewWindowView.swift#L171-L173)、[ShareArtifactViews.swift:1-122](file:///Users/leoyuan/.t3/projects/project/Apps/SharedUI/ShareArtifactViews.swift#L1-L122)
- **问题根因**：`SundayReviewWindowView` 直接展示全历史 `pastJudgedEchoes` 并默认勾选 `.prefix(6)`，几个月后会把旧周已发过的记录混入本周版本卡；此外 U8 规划的 P2「声纹印记、估时报告、改口日志」分享卡与图片导出（`ImageRenderer`）尚未实现。
- **具体修复方案**：默认按最近 7 天 `judgedAt` 筛选本周已收口回声（提供「查看更早」折叠项），并用 `ImageRenderer` 增加 PNG 卡片导出按钮。

---

### P2-04｜[搜索防抖取消] iOS 与 Mac「问回声」输入未做任务取消与防抖
- **文件与行号**：[RootTimelineView.swift:514-516](file:///Users/leoyuan/.t3/projects/project/Apps/EchoiOS/RootTimelineView.swift#L514-L516)、[QuickInputBarController.swift:97-99](file:///Users/leoyuan/.t3/projects/project/Apps/EchoMac/QuickInputBarController.swift#L97-L99)
- **问题根因**：每次字符变动均启动独立 `Task { await model.searchAskEcho(...) }`，数据量增大或接入向量重排后可能出现旧查询晚返回覆盖新查询结果。
- **具体修复方案**：改用 SwiftUI `.task(id: askQuery)` 自动随输入变化取消前序检索任务。

---

### P2-05｜[本机 Agent 只读接口预留] 方案第 13.11 节要求的本机只读 CLI / MCP 导出开关（`agentReadable`）尚未在模型中预留字段
- **文件与行号**：[EchoModels.swift:151-178](file:///Users/leoyuan/.t3/projects/project/Sources/EchoCore/EchoModels.swift#L151-L178)
- **问题根因**：v3.3 §13.11 要求在数据层零成本预留 `agentReadable: Bool` 标记以便后续仅导出用户显式勾选的「决定档案」与「本周工作摘要」。
- **具体修复方案**：在 `EchoSealed` / `EchoProjection` 中预留可选默认 `false` 的 `agentReadable: Bool = false` 字段以保持向前兼容。

---

## 四、第六维度专项：最急需补齐的高价值单元测试清单

当前 [EchoCoreTests.swift](file:///Users/leoyuan/.t3/projects/project/Tests/EchoCoreTests/EchoCoreTests.swift) 仅有 7 个基础正向用例（共 274 行），存在明显测试盲区，建议立即补齐以下 **8 组高价值测试**：

1. **E6 零白名单盲测与 100 条红线语料回归测试**
   - 在 `knownPersonNames: []` 默认条件下，测试真实中文双字/三字姓名（「林晓峰」「陈伟」）、非常见姓氏称谓（「苏总」「欧阳老师」「小张」）、PEM 私钥、裸 JWT、AWS/Google/GitHub PAT、带空格/连字符手机号（`138-1234-5678`）、上海弄堂/纯楼盘地址，直接驱动 `PrivacyRedactor` 跑通 `evals/desensitize_seed.jsonl`。
2. **全表面防剧透不变量测试（Anti-Spoiler Invariants）**
   - 验证未触发的 `ReturnTrigger.onRepoReturn` 与 `.onPersonMeet` 情境留言绝不被 `askEcho(query:)` 搜出；验证自动生成的 `suggestedTopic` 不会直接暴露短句预言全文。
3. **多媒体元数据持久化回放测试**
   - 验证 `momentCreated` 传入的 `palette3` 与 `envelope24` 经 `EchoEventStore.append` → 重新初始化 `load()` 后，在 `EchoProjection` 中完整保留、零丢失（直接捕获 **P0-04**）。
4. **回声镜全四卡边界与污染隔离测试**
   - 补齐 `calibration`（满 8 条门槛、剔除 `.worldChanged` 与 `.insufficient`）、`worryDissolve`（满 5 条门槛、`.miss` 计为未发生）、`mindFlipCount`（满 3 条门槛），并验证 `isOnboardingDemo == true` 与 `openedEarly == true` 的记录绝不混入任何一张回声镜卡片。
5. **夜航跨零点日期与口语周几消歧测试**
   - 覆盖 `23:30` 与 `00:30`（凌晨跨日）两个时刻下，「明早 09:30」刻度与顺手钩均指向即将到来的同一个 `09:30`（直接捕获 **P1-03 / P1-04**）；覆盖「明天」「下周三」（周日说 vs 周二说）「六天」「跨年 12月30日+7天」。
6. **续集连载链重建与分叉测试**
   - 验证 `momentCreated -> echoSealed -> echoContinued` 完整事件序列能正确构建 `EchoProjection.previousEchoId` 及多集连载链，且同源多分支不丢失。
7. **`GitContextReader` 真实仓库形态测试**
   - 覆盖无 `.git/refs/heads/*` 散落文件但存在 `.git/packed-refs` 的 GC 后仓库、`detached HEAD`、`.git` 为 `gitdir:` 指针文件的 Git Worktree，以及多分支切换后当前分支真实开发跨度计算（直接捕获 **P1-08**）。
8. **事件流损坏行容错与并发追加幂等测试**
   - 模拟 `events.jsonl` 末尾存在半截断行（断电/崩溃场景）或乱序重复事件 ID 时，`load()` 与后续 `append()` 不会破坏文件格式或丢失合法历史事件。

---

## 五、六大审计维度结论速览

| 审计维度 | 评级 | 核心结论摘要 |
|---|---|---|
| 1. 真实功能 Bug 与断链 | **不通过 (P0)** | 续集 `previousEchoId` 丢弃、暗房照片与原声未落盘/`envelope24` 重放丢失、Mac「手机开」`addDays:0` 假动作、iOS 导出困在私有 `/tmp`、「回声叠」展开死锁。 |
| 2. 隐私、防剧透与 E6 红线 | **不通过 (P0)** | VoiceOver 穿透冰霜直读原话、Mac 菜单栏直接裸露未开封原话、`topic` 截取前 12 字泄密、`PrivacyRedactor` 缺 `NLTagger` 人名识别、评测脚本与 Swift 代码脱节。 |
| 3. iOS 27 / macOS 27 与沙盒 | **不通过 (P0)** | `EchoMac.entitlements` 为空、`startAccessingSecurityScopedResource` 永久泄漏句柄、`⌥⌘E` 后台无效、无边框 `NSPanel` 无法获得键盘焦点、顶栏 `.glassEffectID` 未挂玻璃。 |
| 4. UI/UX 高级感与动效细节 | **需整改 (P1)** | `EchoShaders.metal` 违反预乘 Alpha 导致圆角外发光杂边、擦霜未算真实位移 83ms 误开、`PlungeSealSheet` 与下拉关 Sheet 抢手势且缺减弱动态降级、琥珀色超标。 |
| 5. Swift 6 并发与资源释放 | **不通过 (P0)** | `VoiceCaptureService` 实时音频线程竞争+快速松手永久录音+未恢复系统音乐音量、`HapticsEngine` 每次震动同步重建引擎掉帧、`PlungeSealSheet` 异步模型竞态覆盖。 |
| 6. 单测盲区 | **需补齐 (P1)** | 仅 7 个正向测试，缺少无白名单人名脱敏、多媒体字段持久化、跨零点夜航、Packed-refs Git 与回声镜后三卡防污染测试。 |