import EchoCore
import SwiftUI

/// 前 90 秒零教程冷启动（曜石深空高级质感 + 纵向无裁切灵感卡 + 清晰实心主钮）
struct First90SecondsView: View {
    @Bindable var model: EchoAppModel
    @Environment(\.colorScheme) private var colorScheme

    @State private var step = 0
    @State private var firstStatement = ""
    @State private var isSealing = false
    @State private var demoEchoId: UUID? = nil
    @State private var countdown = 45
    @State private var countdownTask: Task<Void, Never>? = nil
    @State private var demoReadyEcho: EchoProjection? = nil

    private var palette: EchoPalette {
        EchoPalette.resolve(colorScheme: colorScheme, preference: model.appearancePreference)
    }

    private let prompts = [
        "三天内我能把最重要的那件事收尾",
        "最近有点担心但大概率不会发生的一件事",
        "明早醒来想再确认一次的念头"
    ]

    var body: some View {
        ZStack {
            EchoBreathableBackdrop(palette: palette, hasArrival: step >= 1)

            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    Text("ECHO · 回声")
                        .font(EchoTypography.monoScale(11))
                        .tracking(2.0)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Button("直接进入") {
                        countdownTask?.cancel()
                        model.markOnboardingDone()
                    }
                    .font(EchoTypography.caption(13).weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .echoLiquidGlass(in: Capsule(), palette: palette)
                    .buttonStyle(.plain)
                }

                Spacer()

                if step == 0 {
                    VStack(alignment: .leading, spacing: 18) {
                        AcousticGlyphView(
                            text: "first-echo",
                            kind: .prediction,
                            tint: palette.amber,
                            size: 56,
                            isBreathing: true
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            Text("对未来的自己说一句话。")
                                .font(EchoTypography.presentHero(28))
                                .foregroundStyle(palette.inkPresent)
                            Text("到日子会自动提醒你，擦开看看当时的自己。")
                                .font(EchoTypography.presentBody(15))
                                .foregroundStyle(palette.inkSecondary)
                        }

                        // 纵向零裁切灵感卡（修复外屏右缘硬截断）
                        VStack(spacing: 8) {
                            ForEach(prompts, id: \.self) { seed in
                                let selected = firstStatement == seed
                                Button {
                                    HapticsEngine.shared.playPlungeDetent(step: 0)
                                    firstStatement = seed
                                } label: {
                                    HStack {
                                        Text(seed)
                                            .font(EchoTypography.caption(13))
                                            .foregroundStyle(selected ? palette.inkPresent : palette.inkSecondary)
                                            .lineLimit(1)
                                        Spacer()
                                        Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
                                            .font(.system(size: 14))
                                            .foregroundStyle(selected ? palette.amber : palette.inkSecondary.opacity(0.6))
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .echoPaperCard(palette: palette, cornerRadius: 16, accentBorder: selected)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        TextField("或者直接写一句给三天后的自己…", text: $firstStatement, axis: .vertical)
                            .font(EchoTypography.presentBody(16))
                            .foregroundStyle(palette.inkPresent)
                            .lineLimit(2...4)
                            .padding(16)
                            .echoPaperCard(palette: palette, cornerRadius: 18)

                        let canSeal = !firstStatement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        Button {
                            sealFirstAndStartDemo()
                        } label: {
                            Text("封存到 3 天后")
                                .font(EchoTypography.presentBody(16).weight(.semibold))
                                .foregroundStyle(canSeal ? palette.ctaInk : palette.inkSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    Capsule()
                                        .fill(canSeal ? palette.ctaFill : palette.surfaceElevated)
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(canSeal ? .clear : palette.hairline, lineWidth: 0.8)
                                        )
                                )
                        }
                        .disabled(isSealing || !canSeal)
                        .buttonStyle(.plain)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("封存好了，三天后会提醒你打开。")
                            .font(EchoTypography.presentHero(24))
                            .foregroundStyle(palette.inkPresent)

                        Text("顺手放了一条 45 秒后到期的体验回声（不会算进你的统计）。等它亮起，试试亲手「擦开」的手感。")
                            .font(EchoTypography.presentBody(15))
                            .foregroundStyle(palette.inkSecondary)
                            .lineSpacing(5)

                        HStack(spacing: 16) {
                            AcousticGlyphView(
                                text: "demo-45s",
                                kind: .question,
                                tint: countdown == 0 ? palette.amber : palette.inkSecondary,
                                size: 54,
                                isBreathing: true
                            )
                            VStack(alignment: .leading, spacing: 4) {
                                Text(countdown > 0 ? "还有 \(countdown) 秒归来" : "它回来了")
                                    .font(EchoTypography.monoGauge(20))
                                    .foregroundStyle(countdown == 0 ? palette.amber : palette.inkPresent)
                                Text("它回来时轻声叫你一下？每天最多一条。")
                                    .font(EchoTypography.caption(12))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .echoPaperCard(palette: palette, cornerRadius: 22, accentBorder: countdown == 0)

                        HStack(spacing: 12) {
                            Button("允许轻声提醒") {
                                Task { await model.requestNotificationPermissionIfNeeded() }
                            }
                            .font(EchoTypography.caption(13).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                            .echoPaperCard(palette: palette, cornerRadius: 99)
                            .buttonStyle(.plain)

                            Button {
                                countdownTask?.cancel()
                                if let demoId = demoEchoId, let echo = model.ledger.echoes[demoId] {
                                    demoReadyEcho = echo
                                } else {
                                    model.markOnboardingDone()
                                }
                            } label: {
                                Text(countdown == 0 ? "立刻擦开看看" : "提前试试擦开")
                                    .font(EchoTypography.caption(14).weight(.semibold))
                                    .foregroundStyle(palette.ctaInk)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(palette.ctaFill, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Spacer()
            }
            .frame(maxWidth: 520)
            .padding(24)
        }
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
        .onDisappear {
            countdownTask?.cancel()
        }
        .fullScreenCover(item: $demoReadyEcho, onDismiss: {
            model.markOnboardingDone()
        }) { echo in
            FrostUnsealView(model: model, echo: echo, palette: palette) { _, _ in }
        }
    }

    private func sealFirstAndStartDemo() {
        guard !isSealing else { return }
        isSealing = true
        HapticsEngine.shared.playWaterSink()
        let statement = firstStatement
        countdownTask?.cancel()
        countdownTask = Task {
            let threeDays = Calendar.current.date(byAdding: .day, value: 3, to: Date()) ?? Date()
            _ = await model.sealEcho(
                text: statement,
                kind: .prediction,
                trigger: .onDate(threeDays),
                source: "onboarding_first"
            )
            demoEchoId = await model.sealEcho(
                text: "45 秒前的我，正第一次打开回声，想知道三天后的自己会怎么看今天这句话。",
                kind: .question,
                trigger: .onDate(Date().addingTimeInterval(45)),
                topic: "第一次打开回声",
                isOnboardingDemo: true,
                source: "onboarding_demo"
            )
            withAnimation(EchoMotion.fluid) { step = 1 }
            while countdown > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if !Task.isCancelled { countdown -= 1 }
            }
        }
    }
}
