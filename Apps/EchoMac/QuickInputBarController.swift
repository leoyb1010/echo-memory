import AppKit
import Carbon.HIToolbox
import EchoCore
import SwiftUI

/// P0-08 修复：支持键盘焦点与中文输入法候选框的无边框悬浮面板（不抢夺底层 IDE 激活态）
final class EchoFloatingPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// 预热 ≤60ms 悬浮 Liquid Glass 全局输入条
/// P0-08 修复：使用 App Sandbox 兼容的 Carbon `RegisterEventHotKey` 注册真实系统级 `⌥⌘E` 后台全局热键 + 自适应内容高度
@MainActor
final class QuickInputBarController {
    private var panel: EchoFloatingPanel?
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private static var globalToggleAction: (@MainActor () -> Void)?

    func registerSystemGlobalHotKey(model: EchoAppModel) {
        guard hotKeyRef == nil else { return }
        Self.globalToggleAction = { [weak self] in
            self?.toggle(model: model)
        }

        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        let handler: EventHandlerUPP = { _, _, _ in
            Task { @MainActor in
                QuickInputBarController.globalToggleAction?()
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventSpec, nil, &eventHandlerRef)

        let hotKeyID = EventHotKeyID(signature: OSType(0x4543484F), id: 1) // 'ECHO'
        RegisterEventHotKey(
            UInt32(kVK_ANSI_E),
            UInt32(optionKey | cmdKey),
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
    }

    func toggle(model: EchoAppModel) {
        if !model.isLoaded {
            Task { await model.bootstrap() }
        }
        if let existing = panel, existing.isVisible {
            existing.orderOut(nil)
            return
        }
        if panel == nil {
            panel = makePanel(model: model)
        }
        guard let panel else { return }
        if let screen = NSScreen.main {
            let x = screen.visibleFrame.midX - 310
            let y = screen.visibleFrame.midY + 120
            panel.setFrameOrigin(NSPoint(x: x, y: y))
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func hide() {
        panel?.orderOut(nil)
    }

    private func makePanel(model: EchoAppModel) -> EchoFloatingPanel {
        let p = EchoFloatingPanel(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 156),
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.level = .floating
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let rootView = QuickInputBarView(model: model) { [weak self] in
            self?.hide()
        }
        let hosting = NSHostingController(rootView: rootView)
        hosting.sizingOptions = [.intrinsicContentSize]
        p.contentViewController = hosting
        return p
    }
}

struct QuickInputBarView: View {
    @Bindable var model: EchoAppModel
    let onDismiss: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var input = ""
    @State private var isAskMode = false
    @State private var stakeInput = ""
    @State private var showStake = false
    @FocusState private var fieldFocused: Bool

    private var palette: EchoPalette {
        EchoPalette.resolve(colorScheme: colorScheme)
    }

    private var proposal: QuickHookProposal? {
        guard !isAskMode else { return nil }
        return model.fastHookProposal(for: input)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                AcousticGlyphView(
                    text: input.isEmpty ? "quick-bar" : input,
                    kind: proposal?.kind ?? .prediction,
                    tint: isAskMode ? palette.inkSecondary : palette.amber,
                    size: 26
                )

                TextField(
                    isAskMode ? "问回声（仅搜已开封原话）…" : "对未来的自己说一句，按 Tab 或以 ？ 切到问回声…",
                    text: $input
                )
                .textFieldStyle(.plain)
                .font(EchoTypography.presentBody(18))
                .foregroundStyle(palette.inkPresent)
                .focused($fieldFocused)
                .onSubmit { submitPrimaryAction() }
                .onKeyPress(.tab) {
                    isAskMode.toggle()
                    return .handled
                }
                .onChange(of: input) { _, val in
                    if val.hasSuffix("?") || val.hasSuffix("？") {
                        isAskMode = true
                    }
                }

                Button(isAskMode ? "切回记录" : "问回声") {
                    isAskMode.toggle()
                }
                .font(EchoTypography.caption(12))
                .foregroundStyle(palette.inkSecondary)
                .buttonStyle(.plain)
            }

            if showStake && !isAskMode {
                TextField("顺手押一句小注（选填）…", text: $stakeInput)
                    .textFieldStyle(.plain)
                    .font(EchoTypography.caption(13))
                    .foregroundStyle(palette.inkPresent)
                    .padding(.leading, 38)
            }

            Divider().overlay(palette.hairline)

            if isAskMode {
                if model.askResults.isEmpty {
                    Text(input.isEmpty ? "输入关键词，只用你自己的原话回答。" : "你没跟我说过这个。")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(model.askResults.prefix(3)) { hit in
                            Text("「\(hit.rawText)」")
                                .font(EchoTypography.pastBody(14))
                                .foregroundStyle(palette.inkPast)
                                .lineLimit(2)
                        }
                    }
                }
            } else {
                HStack(spacing: 14) {
                    if let prop = proposal {
                        Text("\(prop.kind.rawValue) · \(prop.displayDateLabel)")
                            .font(EchoTypography.caption(12).weight(.medium))
                            .foregroundStyle(palette.amber)

                        if prop.kind == .estimate,
                           let est = prop.estimatedDays,
                           let gauge = model.mirror.estimateScale {
                            let adjusted = Int((est * gauge.medianMultiplier).rounded())
                            Text("｜ 估时刻度 ×\(String(format: "%.1f", gauge.medianMultiplier))：可能要 \(adjusted) 天")
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    } else {
                        Text("回车默认沉封至 3 天后")
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                    }

                    Spacer()

                    if model.isStakeFeatureVisible {
                        Button(showStake ? "收起小注" : "+ 小注") {
                            showStake.toggle()
                        }
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                        .buttonStyle(.plain)
                    }

                    Button("只存一刻") {
                        Task {
                            _ = await model.saveMomentOnly(text: input, source: "mac_bar")
                            resetAndClose()
                        }
                    }
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                    .buttonStyle(.plain)

                    Button("esc") { onDismiss() }
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.inkSecondary.opacity(0.7))
                        .buttonStyle(.plain)
                        .keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
        .padding(22)
        .frame(width: 620)
        .echoLiquidGlass(in: RoundedRectangle(cornerRadius: 24, style: .continuous), interactive: false, palette: palette)
        .onAppear { fieldFocused = true }
        // P2-04 修复：使用 .task(id:) 自动取消旧搜索，防竞态覆盖
        .task(id: "\(isAskMode)-\(input)") {
            guard isAskMode else { return }
            let cleaned = input.replacingOccurrences(of: "？", with: "").replacingOccurrences(of: "?", with: "")
            try? await Task.sleep(nanoseconds: 120_000_000)
            guard !Task.isCancelled else { return }
            await model.searchAskEcho(query: cleaned)
        }
    }

    private func submitPrimaryAction() {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isAskMode else { return }

        let prop = proposal
        let targetDate = prop?.returnDate ?? (Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date())
        let kind = prop?.kind ?? .prediction

        Task {
            _ = await model.sealEcho(
                text: trimmed,
                kind: kind,
                trigger: .onDate(targetDate),
                topic: prop?.suggestedTopic,
                stakeText: stakeInput,
                isOvernight: prop?.isOvernightSuggestion ?? false,
                estimatedDays: prop?.estimatedDays,
                source: "mac_quickbar"
            )
            resetAndClose()
        }
    }

    private func resetAndClose() {
        input = ""
        stakeInput = ""
        showStake = false
        isAskMode = false
        onDismiss()
    }
}
