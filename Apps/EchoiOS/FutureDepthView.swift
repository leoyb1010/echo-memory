import EchoCore
import SwiftUI

/// 右屏「未来」：立体沉潜卡片 + 暗房 3 色光斑 + 轻敲偷看反馈 + 承诺/估时无羞耻顺延（支持展开态隐藏重复大标题）
struct FutureDepthView: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    let onEarlyUnseal: (EchoProjection) -> Void
    var hideHeader: Bool = false

    @State private var shakingEchoId: UUID? = nil
    @State private var peekHintEchoId: UUID? = nil
    @State private var previewTeaserEcho: EchoProjection? = nil

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                if !hideHeader {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("ON THE WAY")
                            .font(EchoTypography.monoScale(10))
                            .tracking(1.8)
                            .foregroundStyle(palette.inkSecondary)
                        Text("封存中")
                            .font(EchoTypography.presentHero(28))
                            .foregroundStyle(palette.inkPresent)
                    }
                    .padding(.top, 10)
                }

                if model.inTransitEchoes.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("还没有封存中的回声")
                            .font(EchoTypography.presentBody(15).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                        Text("点底部「写一句」或按住说话，选一个未来的日期就能把它封存起来。")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkSecondary)
                            .lineSpacing(4)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echoPaperCard(palette: palette, cornerRadius: 22)
                } else {
                    VStack(spacing: 14) {
                        ForEach(Array(model.inTransitEchoes.enumerated()), id: \.element.id) { idx, echo in
                            depthGlassCard(echo, depthRank: idx)
                        }
                    }
                }

                if !model.contextNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("等情境的留言")
                            .font(EchoTypography.monoScale(11))
                            .tracking(1.4)
                            .foregroundStyle(palette.inkSecondary)

                        ForEach(model.contextNotes) { note in
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(contextLabel(note.trigger))
                                        .font(EchoTypography.monoScale(11))
                                        .foregroundStyle(palette.inkSecondary)
                                    Text("关于：\(note.topic)（到现场时显现）")
                                        .font(EchoTypography.caption(14))
                                        .foregroundStyle(palette.inkPresent)
                                }
                                Spacer()
                                Image(systemName: "lock.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(18)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .echoPaperCard(palette: palette, cornerRadius: 20)
                        }
                    }
                    .padding(.top, 4)
                }

                Spacer(minLength: 120)
            }
            .padding(.horizontal, 24)
            .padding(.top, hideHeader ? 8 : 0)
        }
        .sheet(item: $previewTeaserEcho) { echo in
            let builder = EchoShareContentBuilder()
            let data = builder.buildTeaserSeal(for: echo, serialNumber: max(1, model.ledger.echoes.count))
            VStack(spacing: 20) {
                Text("封缄预告卡（已自动脱敏，绝不泄露原话）")
                    .font(EchoTypography.caption(13))
                    .foregroundStyle(palette.inkSecondary)
                TeaserSealCardView(data: data, palette: palette)
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvas)
            .presentationDetents([.medium])
        }
    }

    private func depthGlassCard(_ echo: EchoProjection, depthRank: Int) -> some View {
        let scale = max(0.92, 1.0 - CGFloat(depthRank) * 0.025)
        let isResonating = model.activeResonance?.targetEchoId == echo.id
        let isShaking = shakingEchoId == echo.id

        return VStack(spacing: 14) {
            HStack(spacing: 8) {
                Text(echo.kind.displayTitle)
                    .font(EchoTypography.monoScale(11))
                    .foregroundStyle(palette.inkPresent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(palette.hairline, in: Capsule())

                if isResonating {
                    Text("✦ 话题呼应")
                        .font(EchoTypography.caption(11).weight(.medium))
                        .foregroundStyle(palette.amber)
                }

                Spacer()

                if echo.kind == .estimate || echo.kind == .commitment {
                    Menu {
                        Button("再给我 3 天") {
                            Task { await model.rescheduleEcho(echoId: echo.id, addDays: 3) }
                        }
                        Button("再给我 1 周") {
                            Task { await model.rescheduleEcho(echoId: echo.id, addDays: 7) }
                        }
                    } label: {
                        Image(systemName: "clock.arrow.2.circlepath")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 28, height: 28)
                    }
                }
                if model.isTeaserCardVisible {
                    Button {
                        previewTeaserEcho = echo
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 16) {
                ZStack {
                    if let pal = echo.palette3, pal.count >= 2 {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: pal.map { Color(echoHex: $0).opacity(0.36) },
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 62, height: 62)
                            .blur(radius: 10)
                    }
                    AcousticGlyphView(
                        text: echo.id.uuidString,
                        kind: echo.kind,
                        envelope24: echo.envelope24,
                        tint: isResonating ? palette.amber : palette.inkPresent,
                        size: 46
                    )
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(returnCountdownText(echo.trigger))
                        .font(EchoTypography.presentBody(16).weight(.semibold))
                        .foregroundStyle(palette.inkPresent)
                    if peekHintEchoId == echo.id {
                        Text(echo.stakeText != nil ? "还没到期，先别急 · 里面留了个小约定" : "还没到期，先别急。")
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.amber)
                            .transition(.opacity)
                    } else {
                        Text("封存中 · 长按 3 秒可提前打开")
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                Spacer()
                Image(systemName: "lock.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkSecondary.opacity(0.55))
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .echoPaperCard(palette: palette, cornerRadius: 22, accentBorder: isResonating)
        .scaleEffect(scale)
        .offset(x: isShaking ? 4 : 0)
        .animation(EchoMotion.weighted, value: isShaking)
        .onTapGesture {
            HapticsEngine.shared.playPeekDoubleKnock()
            shakingEchoId = echo.id
            withAnimation(EchoMotion.micro) { peekHintEchoId = echo.id }
            Task {
                try? await Task.sleep(nanoseconds: 180_000_000)
                shakingEchoId = nil
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if peekHintEchoId == echo.id {
                    withAnimation(EchoMotion.micro) { peekHintEchoId = nil }
                }
            }
        }
        .onLongPressGesture(minimumDuration: 2.6) {
            HapticsEngine.shared.playJudgmentStamp()
            onEarlyUnseal(echo)
        }
        .accessibilityLabel("一声在路上的\(echo.kind.rawValue)回声，\(returnCountdownText(echo.trigger))，内容已封存")
    }

    private func returnCountdownText(_ trigger: ReturnTrigger) -> String {
        guard case let .onDate(date) = trigger else { return "待情境触发" }
        return "\(EchoAppModel.friendlyDateLabel(date)) 回来"
    }

    private func contextLabel(_ trigger: ReturnTrigger) -> String {
        switch trigger {
        case let .onRepoReturn(_, name): return "回到 \(name) 仓库时"
        case let .onPersonMeet(alias): return "下次见到 \(alias) 时"
        default: return "情境留言"
        }
    }
}
