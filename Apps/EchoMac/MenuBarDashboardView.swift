import AppKit
import EchoCore
import SwiftUI

/// Mac 菜单栏面板（已修复 P0-02 未开封不剧透原话、P0-05 真实移交手机不污染改期、P0-07 安全作用域句柄打开、P1-06 仓库留言入口、P1-09 严守单琥珀克制）
struct MenuBarDashboardView: View {
    @Bindable var model: EchoAppModel
    let onOpenQuickBar: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openWindow) private var openWindow
    @State private var showWrapUp = false
    @State private var revealedArrivedIds: Set<UUID> = []
    @State private var noteComposerRepo: RepoLiveStatus? = nil
    @State private var repoNoteDraft = ""
    @State private var deferToast: String? = nil
    @State private var preferredEditor: EditorChoice = .cursor

    enum EditorChoice: String, CaseIterable, Identifiable {
        case cursor = "Cursor"
        case xcode = "Xcode"
        case vscode = "VS Code"
        case terminal = "终端"

        var id: String { rawValue }
        var appURL: URL? {
            switch self {
            case .cursor: return URL(fileURLWithPath: "/Applications/Cursor.app")
            case .xcode: return URL(fileURLWithPath: "/Applications/Xcode.app")
            case .vscode: return URL(fileURLWithPath: "/Applications/Visual Studio Code.app")
            case .terminal: return URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
            }
        }
    }

    private var palette: EchoPalette {
        EchoPalette.resolve(colorScheme: colorScheme, forceNightDrift: model.forceNightDriftPreview)
    }

    var body: some View {
        ZStack {
            EchoBreathableBackdrop(palette: palette, hasArrival: !model.macArrivedEchoes.isEmpty)

            if showWrapUp {
                WrapUpSheetView(model: model, palette: palette) {
                    withAnimation(EchoMotion.responsive) { showWrapUp = false }
                }
            } else {
                dashboardContent
            }
        }
        .frame(width: 424)
    }

    private var dashboardContent: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                HStack(spacing: 8) {
                    AcousticGlyphView(
                        text: "mac-menu",
                        kind: .estimate,
                        tint: model.macArrivedEchoes.isEmpty ? palette.inkPresent : palette.amber,
                        size: 22
                    )
                    Text("回声")
                        .font(EchoTypography.presentTitle(15))
                        .foregroundStyle(palette.inkPresent)
                }
                Spacer()
                Picker("", selection: $preferredEditor) {
                    ForEach(EditorChoice.allCases) { ed in
                        Text(ed.rawValue).tag(ed)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(width: 96)

                Button {
                    openWindow(id: "sunday-studio")
                    NSApp.activate()
                } label: {
                    Image(systemName: "rectangle.split.2x1")
                        .font(.system(size: 13))
                        .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .help("打开周日收口与回声镜主窗")
            }

            // 1. 昨晚的收工留话（严格宋体，未留话则静默隐藏）
            if let handoff = model.ledger.latestHandoff {
                VStack(alignment: .leading, spacing: 8) {
                    Text("昨天的你停在这里")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.inkSecondary)
                    Text("「\(handoff.note)」")
                        .font(EchoTypography.pastBody(16))
                        .foregroundStyle(palette.inkPast)
                        .lineSpacing(5)
                    if let git = handoff.git {
                        Text("\(git.repoName) · \(git.branchName) · \(git.lastCommitShort)")
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .echoPaperCard(palette: palette, cornerRadius: 20)
            }

            // 2. 已授权本地仓库（纯 Swift .git 解析 + 安全作用域句柄）
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("开工续接")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button("+ 添加仓库") { pickAuthorizedRepo() }
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                        .buttonStyle(.plain)
                }

                if model.repoStatuses.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("选一个你正在做的项目文件夹（沙盒只读解析 .git，永不上传）。")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkSecondary)
                        Button("选择项目目录") { pickAuthorizedRepo() }
                            .font(EchoTypography.caption(13).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .echoLiquidGlass(in: Capsule(), palette: palette)
                            .buttonStyle(.plain)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echoPaperCard(palette: palette, cornerRadius: 20)
                } else {
                    ForEach(model.repoStatuses.prefix(4)) { status in
                        repoRow(status)
                    }
                }
            }

            // 仓库情境留言内联输入框（P1-06 修复：情境留言真实写入路径）
            if let targetRepo = noteComposerRepo {
                VStack(alignment: .leading, spacing: 8) {
                    Text("给下次回到 \(targetRepo.repo.displayName) 的自己留一句")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 8) {
                        TextField("比如：别升级 Astro 主版本，先看 docs/auth.md", text: $repoNoteDraft)
                            .textFieldStyle(.plain)
                            .font(EchoTypography.caption(13))
                            .padding(8)
                            .background(palette.hairline, in: RoundedRectangle(cornerRadius: 10))
                        Button("保存") {
                            let noteText = repoNoteDraft
                            repoNoteDraft = ""
                            noteComposerRepo = nil
                            Task {
                                _ = await model.sealEcho(
                                    text: noteText,
                                    kind: .note,
                                    trigger: .onRepoReturn(repoHash: targetRepo.repo.id, repoDisplayName: targetRepo.repo.displayName),
                                    topic: "\(targetRepo.repo.displayName) 留言",
                                    source: "mac_repo_note"
                                )
                                await model.refreshRepos()
                            }
                        }
                        .font(EchoTypography.caption(12).weight(.medium))
                        .buttonStyle(.plain)
                        Button("取消") { noteComposerRepo = nil }
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                            .buttonStyle(.plain)
                    }
                }
                .padding(14)
                .echoPaperCard(palette: palette, cornerRadius: 16)
            }

            // 3. 归来的回声（P0-02 修复：默认仅展示主题，点击「当场开封」才展开原话，点「手机开」绝不剧透且立即收起）
            if let arrived = model.macArrivedEchoes.first {
                let isRevealed = revealedArrivedIds.contains(arrived.id)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 6) {
                        Circle().fill(palette.amber).frame(width: 6, height: 6)
                        Text("一声回来了 · \(arrived.topic)（\(arrived.kind.rawValue)）")
                            .font(EchoTypography.caption(13).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .lineLimit(1)
                    }

                    if isRevealed {
                        Text("「\(arrived.rawText)」")
                            .font(EchoTypography.pastBody(15))
                            .foregroundStyle(palette.inkPast)
                            .lineSpacing(4)

                        // 自动附带当前主仓分支开发跨度作为估时客观痕迹
                        if arrived.kind == .estimate, let span = model.repoStatuses.first?.branchSpanDays, span > 0 {
                            Text(String(format: "参考痕迹：%@ 当前分支跨度 %.1f 天", model.repoStatuses.first?.repo.displayName ?? "仓库", span))
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.inkSecondary)
                        }

                        HStack(spacing: 6) {
                            ForEach(EchoJudgment.allCases, id: \.self) { j in
                                Button("\(j.badgeGlyph) \(j.rawValue)") {
                                    let actual = arrived.kind == .estimate ? model.repoStatuses.first?.branchSpanDays : nil
                                    Task {
                                        await model.submitJudgment(echoId: arrived.id, judgment: j, reflection: nil, actualDurationDays: actual)
                                    }
                                }
                                .font(EchoTypography.caption(11))
                                .foregroundStyle(palette.inkPresent)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(palette.hairline, in: Capsule())
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        HStack(spacing: 10) {
                            Button("当场开封") {
                                withAnimation(EchoMotion.micro) {
                                    _ = revealedArrivedIds.insert(arrived.id)
                                }
                                Task {
                                    await model.recordOpen(echoId: arrived.id, openedEarly: false, currentView: nil)
                                }
                            }
                            .font(EchoTypography.caption(12).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.hairline, in: Capsule())
                            .buttonStyle(.plain)

                            Button("留待手机开封") {
                                Task {
                                    await model.deferEchoToMobile(echoId: arrived.id)
                                    withAnimation(EchoMotion.micro) {
                                        deferToast = "已留待今晚在 iPhone 细品，未计入改期。"
                                    }
                                }
                            }
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
                .echoPaperCard(palette: palette, cornerRadius: 20, accentBorder: true)
            } else if let toast = deferToast {
                Text(toast)
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
            }

            Divider().overlay(palette.hairline)

            HStack(spacing: 10) {
                Button {
                    onOpenQuickBar()
                } label: {
                    Label("速记 / 问回声 ⌥⌘E", systemImage: "sparkle")
                        .font(EchoTypography.caption(12).weight(.medium))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .echoLiquidGlass(in: Capsule(), palette: palette)
                .buttonStyle(.plain)

                Button {
                    withAnimation(EchoMotion.responsive) { showWrapUp = true }
                } label: {
                    Text("收工留一句")
                        .font(EchoTypography.caption(12).weight(.medium))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                }
                .echoLiquidGlass(in: Capsule(), palette: palette)
                .buttonStyle(.plain)

                Spacer()

                Text("在路上 \(model.inTransitEchoes.count)")
                    .font(EchoTypography.monoScale(11))
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(20)
    }

    private func repoRow(_ status: RepoLiveStatus) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(status.repo.displayName)
                            .font(EchoTypography.presentBody(14).weight(.semibold))
                            .foregroundStyle(palette.inkPresent)
                        if let branch = status.snapshot?.branchName {
                            Text(branch)
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(palette.hairline, in: Capsule())
                        }
                        if let dirty = status.snapshot?.dirtyFileCount, dirty > 0 {
                            Text("\(dirty) 改动")
                                .font(EchoTypography.monoScale(10))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }
                    if let summary = status.snapshot?.lastCommitSummary, !summary.isEmpty {
                        Text(summary)
                            .font(EchoTypography.caption(11))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    } else {
                        Text(status.daysSinceActive == 0 ? "今天有变动" : "\(status.daysSinceActive) 天未动")
                            .font(EchoTypography.caption(11))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                Spacer()

                Button {
                    noteComposerRepo = status
                } label: {
                    Image(systemName: "note.text.badge.plus")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .help("给下次回到此仓库的自己留一句")

                Button("从这里继续 ⏎") {
                    openRepoInEditor(status)
                }
                .font(EchoTypography.caption(12).weight(.medium))
                .foregroundStyle(palette.inkPresent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .echoLiquidGlass(in: Capsule(), palette: palette)
                .buttonStyle(.plain)
            }

            if let note = status.dormantNote {
                HStack {
                    Text("留言：「\(note.rawText)」")
                        .font(EchoTypography.pastBody(13))
                        .foregroundStyle(palette.inkPast)
                    Spacer()
                    Button("知道了") {
                        Task {
                            await model.submitJudgment(echoId: note.id, judgment: .hit, reflection: "已收到留言")
                            await model.refreshRepos()
                        }
                    }
                    .font(EchoTypography.caption(11))
                    .foregroundStyle(palette.inkSecondary)
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
            }
        }
        .padding(14)
        .echoPaperCard(palette: palette, cornerRadius: 18)
    }

    private func pickAuthorizedRepo() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "授权只读此仓库"
        if panel.runModal() == .OK, let url = panel.url {
            let bookmark = try? url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
            Task {
                await model.registerRepo(url: url, bookmarkData: bookmark)
            }
        }
    }

    /// P0-07 修复：通过安全作用域闭环解析真实授权 URL 再交由 NSWorkspace 打开编辑器
    private func openRepoInEditor(_ status: RepoLiveStatus) {
        Task { await model.recordHelpEvent(reason: "mac_handoff_continue") }
        model.withSecurityScopedURL(for: status.repo) { resolvedURL, _ in
            if let appURL = preferredEditor.appURL, FileManager.default.fileExists(atPath: appURL.path) {
                let config = NSWorkspace.OpenConfiguration()
                NSWorkspace.shared.open([resolvedURL], withApplicationAt: appURL, configuration: config)
            } else {
                NSWorkspace.shared.open(resolvedURL)
            }
        }
    }
}
