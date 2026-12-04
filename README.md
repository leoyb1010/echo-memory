# Echo (回声) — send today's judgment to your future self

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)

Echo is a native iOS 27 / iPhone Duo and macOS 27 app. You write down a prediction, estimate or decision and seal it until a date. When the date comes, Echo reminds you, and you wipe away the frost by hand to see whether you were right. A rank system, streaks and Brier-score wagers turn checking yourself into a game.

- **Live demo (web interaction sandbox):** https://leoyb1010.github.io/echo-memory/
- **Demo video (< 3 min):** https://youtu.be/LTpTy2rU4CE
- **How Kiro was used:** [docs/KIRO_USAGE.md](docs/KIRO_USAGE.md) and the [`.kiro/`](.kiro) folder (steering, specs, hooks)

### Highlights
- iPhone Duo hinge postures: three-pane outer screen, two-page spread on the inner screen, half-folded desk-clock mode.
- Metal effects: water ripple, frost dissolve, darkroom develop. CoreHaptics feedback.
- Mac menu bar app with a system-wide `⌥⌘E` quick input bar and git-aware "pick up where you left off".
- Privacy first: append-only local event store, no spoilers before an echo is due, on-device redaction (15/15 zero-leak eval) before any optional LLM or Second Brain call.

### Build and test
```bash
swift test                                        # EchoCore unit tests
python3 evals/run_eval_check.py check-redaction   # redaction eval
brew install xcodegen && xcodegen generate
open Echo.xcodeproj                               # run EchoiOS or EchoMac
```
Requires Xcode 27.2. No API keys are needed; the optional AI and Second Brain endpoints are set in the app's Settings and stored in the Keychain.

License: [MIT](LICENSE).

---

# 回声（Echo）— iOS 27 / iPhone Duo + macOS 27 原生个人时间记忆应用

> **一句话定位**：把此刻的判断寄给未来的自己。到日子自动提醒，亲手擦开冰霜对照当初想得对不对。

## 核心特性

- **双平台原生 Swift 6 工程**（[`project.yml`](project.yml) + `xcodegen`）：
  - **`EchoiOS`**（iOS 26.0+ / iOS 27.2 SDK）：
    - **iPhone Duo 折叠屏三态物理适配**：基于 iOS 27.1+ 原生 `DeviceHinge` / `.onHingeChange`，支持折叠外屏三屏横滑、展开内屏「时空对开本」双栏（折痕安全带精准对齐物理屏幕 50% 中轴）、竖向半折立式桌面桌钟态。
    - **视觉与动效**：默认「曜石深空 Obsidian Studio」OLED 高对比暗色 + 可选纯净「冷瓷浅灰 Ceramic」，Metal 光学水波（`echoRipple`）、冷晶冰霜溶解（`frostDissolve`）、暗房银盐显色（`darkroomDevelop`），CoreHaptics 触觉反馈，三槽悬浮声学控制台与 4 页互动新手指引。
  - **`EchoMac`**（macOS 26.0+ / macOS 27.2 SDK）：
    - App Sandbox 安全书签、菜单栏 `MenuBarExtra(.window)`、纯 Swift `.git/` 上下文续接与收工留话、Liquid Glass 全局快捷键输入条（`⌥⌘E`）、周日复盘与本地脱敏分享卡。
  - **`EchoCore`**（双端共享 Swift Package）：
    - 只追加事件流 `EchoEventStore`（含同秒因果回放排序与损坏行隔离恢复）、零剧透防提前泄露、4 维习惯规律计算（`EchoMirrorCalculator`）、15/15 零漏检本地隐私脱敏（`PrivacyRedactor`）。
    - **回声战绩（`EchoRank`）**：等级称号、经验条、连中与连续打卡天数、7 枚徽章，让「回头验证自己」变成想一直玩下去的小游戏；另有「开封前赌一把」Brier 校准结算（`EchoWager`）与整百天「回声满月」彩蛋（`EchoMilestone`）。
    - **可选 AI 助手（`CustomLLMClient`）**：兼容任意 OpenAI `/v1/chat/completions` 接口（API Key 加密存系统 Keychain，出站强制脱敏，且仅允许 HTTPS，本机与 .local 调试地址除外），支持口语日期/中性标题识别、语义「问回声」与规律剖析。
    - **可选第二大脑连接器（`SecondBrainClient`）**：支持对接个人知识库网关（混合语义检索 `/v1/search`、已验证记忆沉淀 `/v1/memory`、知识卡归档 `/v1/cards`），未到期回声绝不提前上传。

## 快速构建与测试

```bash
# 1. 运行 EchoCore 单元测试
swift test

# 2. 运行 E6 零漏检隐私脱敏校验
python3 evals/run_eval_check.py check-redaction

# 3. 生成 Xcode 工程（需先安装 xcodegen：brew install xcodegen）
xcodegen generate

# 4. 编译 macOS 原生应用
xcodebuild -project Echo.xcodeproj -scheme EchoMac -configuration Debug -destination 'platform=macOS,arch=arm64' CODE_SIGNING_ALLOWED=NO build

# 5. 编译 iOS 原生应用（模拟器）
xcodebuild -project Echo.xcodeproj -scheme EchoiOS -configuration Debug -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# 6. 打开 Xcode 运行到模拟器或真机
open Echo.xcodeproj
```

> **说明**：仓库不含任何个人 API Key 或设备令牌。运行后可在 App 右上角 **⚙️ 设置** 中直接填写自定义模型接口或第二大脑网关地址（均安全加密保存于本机 Keychain）。
