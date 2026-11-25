import EchoCore
import SwiftUI
import UIKit

/// 全产品最高光的一分钟：「拂霜开封」沉浸声学暗房（曜石冷晶冰霜 + SF Symbols 精密四态定形 + Duo 物理折痕零重标题对峙）
struct FrostUnsealView: View {
    @Bindable var model: EchoAppModel
    let echo: EchoProjection
    let palette: EchoPalette
    let onRequestSequel: (String, UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @State private var hingeSnapshot = DuoHingeSnapshot()
    @State private var duoMetrics = DuoHingeMetrics()

    private var posture: EchoDuoPosture {
        hingeSnapshot.resolvePosture(fullSize: duoMetrics.fullSize, horizontalSizeClass: horizontalSizeClass)
    }

    private enum Stage {
        case answerFirst
        case frostReveal
        case judgedDone
    }

    @State private var stage: Stage = .answerFirst
    @State private var currentViewText = ""
    @State private var frostProgress: Double = 0
    @State private var darkroomProgress: Double = 0
    @State private var touchPoint = CGPoint(x: 170, y: 160)
    @State private var lastDragPoint: CGPoint? = nil
    @State private var realScrubTravel: CGFloat = 0
    @State private var clearedGridCells: Set<Int> = []
    @State private var isFullyClear = false
    @State private var chosenJudgment: EchoJudgment? = nil
    @State private var reflectionText = ""
    @State private var markAsMindFlip = false
    @State private var alsoSaveToBrainCard = false
    @State private var showStakeFlipped = false
    @State private var actualDaysText = ""
    @State private var voicePlayer = VoiceCaptureService()

    var body: some View {
        GeometryReader { geo in
            ZStack {
                EchoBreathableBackdrop(palette: palette, hasArrival: !isFullyClear)

                if stage == .frostReveal && posture == .unfoldedSpread {
                    unfoldedBookFrostStage
                } else {
                    VStack(spacing: 20) {
                        topBar

                        switch stage {
                        case .answerFirst:
                            answerFirstStage
                                .frame(maxWidth: posture == .unfoldedSpread ? 540 : .infinity)
                        case .frostReveal:
                            frostRevealStage
                                .frame(maxWidth: 560)
                        case .judgedDone:
                            judgedDoneStage
                                .frame(maxWidth: posture == .unfoldedSpread ? 540 : .infinity)
                        }
                    }
                    .padding(.horizontal, posture == .unfoldedSpread ? 32 : 24)
                    .padding(.vertical, 20)
                }
            }
            .onAppear { duoMetrics = DuoHingeMetrics(proxy: geo) }
            .onChange(of: geo.size) { _, _ in duoMetrics = DuoHingeMetrics(proxy: geo) }
            .onChange(of: geo.safeAreaInsets) { _, _ in duoMetrics = DuoHingeMetrics(proxy: geo) }
        }
        .observeDuoHinge($hingeSnapshot)
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
        .onAppear {
            alsoSaveToBrainCard = model.secondBrainConfig.saveAsKnowledgeCard
            if model.prefersQuickUnseal {
                stage = .frostReveal
                revealCompletely()
            }
        }
        .onDisappear {
            voicePlayer.stopPlayback()
        }
    }

    /// iPhone Duo 展开内屏专属：「左右对峙双书页」——折痕精准落于物理 50%，消除冗余双标题
    private var unfoldedBookFrostStage: some View {
        HStack(spacing: 0) {
            // 左书页：过去的你（冷晶光学冰霜卡）
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text("\(daysAgoText)留给今天的")
                        .font(EchoTypography.caption(13).weight(.semibold))
                        .foregroundStyle(palette.amber)
                    Text(echo.kind.displayTitle)
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.hairline, in: Capsule())
                    if let conf = echo.confidence {
                        Text(conf.rawValue)
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                }

                GeometryReader { geo in
                    frostCardBody(in: geo)
                }
                .frame(minHeight: 330, maxHeight: 430)

                if !isFullyClear {
                    Button {
                        revealCompletely()
                    } label: {
                        Label("直接打开", systemImage: "wand.and.sparkles")
                            .font(EchoTypography.caption(13).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 9)
                            .echoLiquidGlass(in: Capsule(), palette: palette)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }
            .padding(.leading, 26)
            .padding(.trailing, 18)
            .padding(.vertical, 20)
            .frame(width: duoMetrics.verticalCreaseLeftWidth())
            .frame(maxHeight: .infinity)

            DuoCreaseGutter(palette: palette, angleDegrees: hingeSnapshot.angleDegrees, axis: .vertical)

            // 右书页：此刻的你 + 时间参考 + 后来怎么样了
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("现在的看法")
                        .font(EchoTypography.caption(13).weight(.semibold))
                        .foregroundStyle(palette.inkPresent)
                    Spacer()
                    Button("稍后再看") { dismiss() }
                        .font(EchoTypography.caption(13).weight(.medium))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .echoLiquidGlass(in: Capsule(), palette: palette)
                        .buttonStyle(.plain)
                }

                if !currentViewText.trimmingCharacters(in: .whitespaces).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("打开前你刚说")
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.inkSecondary)
                        Text(currentViewText)
                            .font(EchoTypography.presentBody(16))
                            .foregroundStyle(palette.inkPresent)
                            .lineSpacing(5)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echoPaperCard(palette: palette, cornerRadius: 20)
                } else if !isFullyClear {
                    HStack(spacing: 10) {
                        Image(systemName: "hand.draw")
                            .foregroundStyle(palette.amber)
                        Text("手指擦开左侧冰霜后，就能在这里记录结果。")
                            .font(EchoTypography.caption(14))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echoPaperCard(palette: palette, cornerRadius: 20)
                }

                if isFullyClear {
                    evidenceBlock
                    Spacer()
                    judgmentBarBlock
                } else {
                    Spacer()
                }
            }
            .padding(.leading, 18)
            .padding(.trailing, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func frostCardBody(in geo: GeometryProxy) -> some View {
        ZStack {
            VStack(alignment: .leading, spacing: 16) {
                Text("当时的原话")
                    .font(EchoTypography.monoScale(11))
                    .tracking(1.2)
                    .foregroundStyle(palette.inkSecondary)

                Text("「\(echo.rawText)」")
                    .font(EchoTypography.pastHero(24))
                    .foregroundStyle(palette.inkPast)
                    .lineSpacing(8)
                    .blur(radius: isFullyClear ? 0 : 7)
                    .opacity(isFullyClear ? 1 : 0.16)
                    .animation(.easeOut(duration: 0.7), value: isFullyClear)
                    .accessibilityHidden(!isFullyClear)

                if isFullyClear,
                   let photoURL = model.resolveMediaURL(relativePath: echo.photoRelativePath),
                   let uiImage = UIImage(contentsOfFile: photoURL.path) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .echoDarkroomDevelop(progress: darkroomProgress, reduceMotion: reduceMotion)
                }

                if isFullyClear, let audioURL = model.resolveMediaURL(relativePath: echo.audioRelativePath) {
                    Button {
                        if voicePlayer.isPlayingBack {
                            voicePlayer.stopPlayback()
                        } else {
                            voicePlayer.playVoiceWithUnderwaterSweep(url: audioURL)
                        }
                    } label: {
                        Label(
                            voicePlayer.isPlayingBack ? "正在播放原声…" : "重听当时的原声",
                            systemImage: voicePlayer.isPlayingBack ? "stop.circle.fill" : "play.circle.fill"
                        )
                        .font(EchoTypography.caption(13).weight(.medium))
                        .foregroundStyle(palette.amber)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(26)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .echoPaperCard(palette: palette, cornerRadius: 26, accentBorder: !isFullyClear)
            .echoFrostDissolve(
                size: geo.size,
                touchPoint: touchPoint,
                progress: frostProgress,
                isDark: palette.isDarkSurface,
                reduceMotion: reduceMotion
            )

            if !isFullyClear {
                VStack(spacing: 12) {
                    AcousticGlyphView(
                        text: echo.rawText,
                        kind: echo.kind,
                        envelope24: echo.envelope24,
                        tint: palette.amber,
                        size: 62,
                        isBreathing: true
                    )
                    Text("手指擦开查看原话")
                        .font(EchoTypography.caption(13).weight(.medium))
                        .tracking(1.4)
                        .foregroundStyle(palette.inkPresent)
                }
                .opacity(max(0, 1.0 - frostProgress * 2.2))
                .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: isFullyClear ? .contain : .ignore)
        .accessibilityLabel(isFullyClear ? "已开封回声" : "冰霜覆盖的回声，双击或手指划过拂开")
        .accessibilityAction {
            if !isFullyClear { revealCompletely() }
        }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { value in
                    guard !isFullyClear else { return }
                    let loc = value.location
                    touchPoint = loc
                    if let prev = lastDragPoint {
                        let stepDist = hypot(loc.x - prev.x, loc.y - prev.y)
                        guard stepDist >= 2.0 else { return }
                        realScrubTravel += stepDist
                    }
                    lastDragPoint = loc
                    let col = max(0, min(3, Int((loc.x / max(geo.size.width, 1)) * 4)))
                    let row = max(0, min(3, Int((loc.y / max(geo.size.height, 1)) * 4)))
                    clearedGridCells.insert(row * 4 + col)
                    let distanceProgress = Double(realScrubTravel / 420.0)
                    let gridProgress = Double(clearedGridCells.count) / 16.0
                    let combined = min(0.95, max(distanceProgress * 0.7, gridProgress))
                    if Int(combined * 18) != Int(frostProgress * 18) {
                        HapticsEngine.shared.playFrostGrainTick()
                    }
                    frostProgress = combined
                    if gridProgress >= 0.35 || realScrubTravel >= 360 {
                        revealCompletely()
                    }
                }
                .onEnded { _ in lastDragPoint = nil }
        )
    }

    private var evidenceBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("时间参考")
                .font(EchoTypography.caption(11).weight(.medium))
                .tracking(1.0)
                .foregroundStyle(palette.inkSecondary)
            Text("· 距写下那天已过去 \(max(0, Int(Date().timeIntervalSince(echo.createdAt) / 86400.0))) 天")
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkPresent)
            if echo.kind == .estimate, let est = echo.estimatedDays {
                HStack {
                    Text("当时预计 \(Int(est)) 天，实际用了（天）：")
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.inkSecondary)
                    TextField("选填", text: $actualDaysText)
                        .keyboardType(.decimalPad)
                        .font(EchoTypography.monoScale(13))
                        .foregroundStyle(palette.inkPresent)
                        .frame(width: 60)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(palette.hairline, in: RoundedRectangle(cornerRadius: 8))
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 20)
    }

    private var judgmentBarBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("后来怎么样了？")
                .font(EchoTypography.caption(12).weight(.medium))
                .tracking(1.0)
                .foregroundStyle(palette.inkSecondary)

            HStack(spacing: 10) {
                ForEach(EchoJudgment.allCases, id: \.self) { j in
                    Button {
                        finalizeJudgment(j)
                    } label: {
                        VStack(spacing: 8) {
                            Image(systemName: j.symbolName)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(j == .hit ? palette.amber : palette.inkPresent)
                            Text(j.displayTitle)
                                .font(EchoTypography.caption(12).weight(.medium))
                                .foregroundStyle(palette.inkPresent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .echoPaperCard(palette: palette, cornerRadius: 18, accentBorder: j == .hit)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 8) {
            Text("\(daysAgoText)留给今天的")
                .font(EchoTypography.caption(13).weight(.semibold))
                .foregroundStyle(palette.amber)
            Text(echo.kind.displayTitle)
                .font(EchoTypography.monoScale(11))
                .foregroundStyle(palette.inkPresent)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(palette.hairline, in: Capsule())
            if let conf = echo.confidence {
                Text(conf.rawValue)
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer()
            Button("稍后再看") { dismiss() }
                .font(EchoTypography.caption(13).weight(.medium))
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .echoLiquidGlass(in: Capsule(), palette: palette)
                .buttonStyle(.plain)
        }
    }

    // MARK: - 第一步：先答再开封

    private var answerFirstStage: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer()

            AcousticGlyphView(
                text: echo.rawText,
                kind: echo.kind,
                envelope24: echo.envelope24,
                tint: palette.amber,
                size: 64,
                isBreathing: true
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("关于「\(echo.topic)」")
                    .font(EchoTypography.presentHero(24))
                    .foregroundStyle(palette.inkPresent)
                Text(answerPrompt)
                    .font(EchoTypography.presentBody(16))
                    .foregroundStyle(palette.inkSecondary)
            }

            TextField("先写一句你现在的看法（也可直接跳过）…", text: $currentViewText, axis: .vertical)
                .font(EchoTypography.presentBody(16))
                .foregroundStyle(palette.inkPresent)
                .lineLimit(2...5)
                .padding(18)
                .echoPaperCard(palette: palette, cornerRadius: 20)

            Spacer()

            Button {
                withAnimation(EchoMotion.fluid) { stage = .frostReveal }
            } label: {
                Text(currentViewText.trimmingCharacters(in: .whitespaces).isEmpty ? "直接去擦开" : "写好了，去擦开")
                    .font(EchoTypography.presentBody(16).weight(.semibold))
                    .foregroundStyle(palette.ctaInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(palette.ctaFill, in: Capsule())
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - 第二步（单屏竖向态）：擦开冰霜 + 记录结果

    private var frostRevealStage: some View {
        VStack(spacing: 18) {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    GeometryReader { geo in
                        frostCardBody(in: geo)
                    }
                    .frame(minHeight: echo.photoRelativePath != nil && isFullyClear ? 400 : 270)

                    if isFullyClear && !currentViewText.trimmingCharacters(in: .whitespaces).isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("打开前你刚说")
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.inkSecondary)
                            Text(currentViewText)
                                .font(EchoTypography.presentBody(16))
                                .foregroundStyle(palette.inkPresent)
                                .lineSpacing(4)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .echoPaperCard(palette: palette, cornerRadius: 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    }

                    if isFullyClear {
                        evidenceBlock
                    }
                }
            }

            if isFullyClear {
                judgmentBarBlock
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Button {
                    revealCompletely()
                } label: {
                    Label("直接打开", systemImage: "wand.and.sparkles")
                        .font(EchoTypography.caption(13).weight(.medium))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 10)
                        .echoLiquidGlass(in: Capsule(), palette: palette)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - 第三步：完成记录 + 约定翻面 + 观念转变 + 接着写

    private var judgedDoneStage: some View {
        VStack(spacing: 20) {
            Spacer()

            if let j = chosenJudgment {
                AcousticGlyphView(
                    text: echo.rawText,
                    kind: echo.kind,
                    envelope24: echo.envelope24,
                    judgment: j,
                    tint: j == .hit ? palette.amber : palette.inkPresent,
                    size: 88
                )

                HStack(spacing: 8) {
                    Image(systemName: j.symbolName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(j == .hit ? palette.amber : palette.inkPresent)
                    Text(j.displayTitle)
                        .font(EchoTypography.presentHero(24))
                        .foregroundStyle(palette.inkPresent)
                }

                if let stake = echo.stakeText, !stake.isEmpty {
                    VStack(spacing: 6) {
                        Text("当时的约定")
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.amber)
                        Text("「\(stake)」")
                            .font(EchoTypography.pastBody(17))
                            .foregroundStyle(palette.inkPresent)
                            .multilineTextAlignment(.center)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity)
                    .echoPaperCard(palette: palette, cornerRadius: 20, accentBorder: true)
                    .rotation3DEffect(.degrees(showStakeFlipped ? 0 : 88), axis: (x: 1, y: 0, z: 0))
                    .animation(EchoMotion.weighted, value: showStakeFlipped)
                }

                if j == .miss {
                    Toggle("记为一次观念转变（我现在不这么想了）", isOn: $markAsMindFlip)
                        .font(EchoTypography.caption(13))
                        .tint(palette.amber)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .echoPaperCard(palette: palette, cornerRadius: 16)
                }

                if model.isSecondBrainReady {
                    Toggle("同时存成第二大脑知识卡（自动沉淀记忆）", isOn: $alsoSaveToBrainCard)
                        .font(EchoTypography.caption(13))
                        .tint(palette.amber)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .echoPaperCard(palette: palette, cornerRadius: 16)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text(reflectionQuestion(for: j))
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.inkSecondary)
                    TextField("随手记一句心得（可跳过）", text: $reflectionText)
                        .font(EchoTypography.presentBody(15))
                        .foregroundStyle(palette.inkPresent)
                        .padding(14)
                        .echoPaperCard(palette: palette, cornerRadius: 18)
                }
            }

            Spacer()

            HStack(spacing: 12) {
                Button {
                    saveReflectionAndClose(openSequel: true)
                } label: {
                    Text("接着写下一条")
                        .font(EchoTypography.caption(14).weight(.semibold))
                        .foregroundStyle(palette.amber)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .echoPaperCard(palette: palette, cornerRadius: 99, accentBorder: true)
                }
                .buttonStyle(.plain)

                Button {
                    saveReflectionAndClose(openSequel: false)
                } label: {
                    Text("完成保存")
                        .font(EchoTypography.caption(14).weight(.semibold))
                        .foregroundStyle(palette.ctaInk)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 15)
                        .background(palette.ctaFill, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func revealCompletely() {
        guard !isFullyClear else { return }
        HapticsEngine.shared.playEchoUnsealTriad()
        withAnimation(.easeOut(duration: 0.65)) {
            frostProgress = 1.0
            isFullyClear = true
        }
        withAnimation(.easeOut(duration: 0.90).delay(0.15)) {
            darkroomProgress = 1.0
        }
        if let audioURL = model.resolveMediaURL(relativePath: echo.audioRelativePath) {
            Task {
                try? await Task.sleep(nanoseconds: 200_000_000)
                voicePlayer.playVoiceWithUnderwaterSweep(url: audioURL)
            }
        }
        Task {
            let early: Bool = {
                if case let .onDate(d) = echo.trigger { return d > Date() }
                return false
            }()
            await model.recordOpen(echoId: echo.id, openedEarly: early, currentView: currentViewText)
        }
    }

    private func finalizeJudgment(_ judgment: EchoJudgment) {
        HapticsEngine.shared.playJudgmentStamp()
        chosenJudgment = judgment
        withAnimation(EchoMotion.fluid) { stage = .judgedDone }
        Task {
            try? await Task.sleep(nanoseconds: 140_000_000)
            showStakeFlipped = true
        }
    }

    private func saveReflectionAndClose(openSequel: Bool) {
        guard let j = chosenJudgment else {
            dismiss()
            return
        }
        let actualDays = Double(actualDaysText) ?? max(0.5, Date().timeIntervalSince(echo.createdAt) / 86400.0)
        Task {
            await model.submitJudgment(
                echoId: echo.id,
                judgment: j,
                reflection: reflectionText,
                actualDurationDays: echo.kind == .estimate ? actualDays : nil,
                markAsMindFlip: markAsMindFlip,
                alsoSaveBrainCard: alsoSaveToBrainCard
            )
            if openSequel {
                onRequestSequel(echo.topic, echo.id)
            }
            dismiss()
        }
    }

    private var answerPrompt: String {
        switch echo.kind {
        case .worry: return "那件你当时担心的事，后来发生了吗？"
        case .decision: return "如果回到那天重来一次，你还这么选吗？"
        default: return "你现在怎么看这件事？"
        }
    }

    private func reflectionQuestion(for j: EchoJudgment) -> String {
        switch j {
        case .hit: return "当时你凭什么看对的？"
        case .miss: return "当时的你不知道什么？"
        case .insufficient: return "要怎样才能知道结果？"
        case .worldChanged: return "变的是什么？"
        }
    }

    private var daysAgoText: String {
        let days = max(0, Int(Date().timeIntervalSince(echo.createdAt) / 86400.0))
        return days == 0 ? "刚才" : "\(days) 天前"
    }
}
