import AppKit
import EchoCore
import SwiftUI

/// Mac 黄金双栏主窗（P2-03 修复：默认按最近 7 天筛选本周素材 + 原生 ImageRenderer 导出 PNG 卡片）
struct SundayReviewWindowView: View {
    @Bindable var model: EchoAppModel
    let onOpenQuickBar: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedIds: Set<UUID> = []
    @State private var showOlderEchoes = false
    @State private var exportStatusText: String? = nil

    private var palette: EchoPalette {
        EchoPalette.resolve(colorScheme: colorScheme)
    }

    private var weekVersionTag: String {
        let cal = Calendar.current
        let y = cal.component(.yearForWeekOfYear, from: Date())
        let w = cal.component(.weekOfYear, from: Date())
        return String(format: "v%d.%02d", y, w)
    }

    private var visibleCandidates: [EchoProjection] {
        showOlderEchoes ? model.pastJudgedEchoes : model.thisWeekJudgedEchoes
    }

    private var cardData: WeeklyVersionCardData {
        let chosen = model.pastJudgedEchoes.filter { selectedIds.contains($0.id) }
        return EchoShareContentBuilder().buildWeeklyVersionCard(
            weekTag: weekVersionTag,
            selectedJudgedEchoes: chosen
        )
    }

    var body: some View {
        ZStack {
            EchoBreathableBackdrop(palette: palette, hasArrival: false)

            HStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 24) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("SUNDAY REVIEW")
                                    .font(EchoTypography.monoScale(11))
                                    .tracking(1.6)
                                    .foregroundStyle(palette.inkSecondary)
                                Text("周日收口")
                                    .font(EchoTypography.presentHero(28))
                                    .foregroundStyle(palette.inkPresent)
                            }
                            Spacer()
                            Button("速记 ⌥⌘E") { onOpenQuickBar() }
                                .font(EchoTypography.caption(12))
                                .foregroundStyle(palette.inkPresent)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .echoLiquidGlass(in: Capsule(), palette: palette)
                                .buttonStyle(.plain)
                        }

                        EchoMirrorDeckView(snapshot: model.mirror, palette: palette)

                        VStack(alignment: .leading, spacing: 12) {
                            HStack {
                                Text("勾选写入本周版本卡的记录（经全表面本地脱敏）")
                                    .font(EchoTypography.caption(12))
                                    .foregroundStyle(palette.inkSecondary)
                                Spacer()
                                Toggle("含更早记录", isOn: $showOlderEchoes)
                                    .toggleStyle(.checkbox)
                                    .font(EchoTypography.caption(11))
                            }

                            if visibleCandidates.isEmpty {
                                Text("近 7 天还没有已定形的回声。先在菜单栏或手机上收口几声吧。")
                                    .font(EchoTypography.caption(14))
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(20)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .echoPaperCard(palette: palette, cornerRadius: 20)
                            } else {
                                ForEach(visibleCandidates) { echo in
                                    let isOn = selectedIds.contains(echo.id)
                                    Button {
                                        if isOn { selectedIds.remove(echo.id) } else { selectedIds.insert(echo.id) }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                                                .foregroundStyle(isOn ? palette.amber : palette.inkSecondary)
                                            VStack(alignment: .leading, spacing: 3) {
                                                Text(echo.topic)
                                                    .font(EchoTypography.presentBody(14).weight(.medium))
                                                    .foregroundStyle(palette.inkPresent)
                                                Text("「\(echo.rawText)」")
                                                    .font(EchoTypography.pastBody(13))
                                                    .foregroundStyle(palette.inkSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer()
                                            if let j = echo.latestJudgment?.judgment {
                                                Text("\(j.badgeGlyph) \(j.rawValue)")
                                                    .font(EchoTypography.caption(11))
                                                    .foregroundStyle(palette.inkSecondary)
                                            }
                                        }
                                        .padding(14)
                                        .echoPaperCard(palette: palette, cornerRadius: 18, accentBorder: isOn)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Divider().overlay(palette.hairline)

                        HStack {
                            Button("无损导出完整 Markdown + JSONL") {
                                Task {
                                    if let url = await model.exportFullArchive() {
                                        exportStatusText = "已导出：\(url.lastPathComponent)"
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }
                                }
                            }
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .echoLiquidGlass(in: Capsule(), palette: palette)
                            .buttonStyle(.plain)

                            if let status = exportStatusText {
                                Text(status)
                                    .font(EchoTypography.monoScale(10))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    .padding(28)
                }
                .frame(maxWidth: .infinity)

                Divider().overlay(palette.hairline)

                VStack(spacing: 20) {
                    Text("脱敏版本卡预览（纯本地渲染）")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.inkSecondary)

                    WeeklyVersionCardView(data: cardData, palette: palette)

                    HStack(spacing: 10) {
                        Button("复制纯文字") {
                            let lines = [
                                cardData.versionTag,
                                cardData.added.isEmpty ? nil : "新增：" + cardData.added.joined(separator: "；"),
                                cardData.fixed.isEmpty ? nil : "修复：" + cardData.fixed.joined(separator: "；"),
                                cardData.dropped.isEmpty ? nil : "废弃：" + cardData.dropped.joined(separator: "；"),
                                cardData.reconsidered.isEmpty ? nil : "改判：" + cardData.reconsidered.joined(separator: "；")
                            ].compactMap { $0 }.joined(separator: "\n")
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(lines, forType: .string)
                            exportStatusText = "已复制脱敏纯文字版本卡至剪贴板"
                        }
                        .font(EchoTypography.caption(13).weight(.medium))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .echoLiquidGlass(in: Capsule(), palette: palette)
                        .buttonStyle(.plain)

                        Button("导出 PNG 卡片") {
                            exportCardPNG()
                        }
                        .font(EchoTypography.caption(13).weight(.medium))
                        .foregroundStyle(palette.amber)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .echoLiquidGlass(in: Capsule(), tint: palette.amber.opacity(0.14), palette: palette)
                        .buttonStyle(.plain)
                    }
                }
                .padding(28)
                .frame(width: 416)
            }
        }
        .onAppear {
            selectedIds = Set(model.thisWeekJudgedEchoes.prefix(6).map(\.id))
        }
    }

    private func exportCardPNG() {
        let renderer = ImageRenderer(content: WeeklyVersionCardView(data: cardData, palette: palette).padding(16))
        renderer.scale = 2.0
        guard let nsImage = renderer.nsImage,
              let tiff = nsImage.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else {
            return
        }
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("Echo_\(cardData.versionTag).png")
        try? png.write(to: dest, options: .atomic)
        exportStatusText = "已渲染本地脱敏 PNG：\(dest.lastPathComponent)"
        NSWorkspace.shared.activateFileViewerSelecting([dest])
    }
}
