import EchoCore
import PhotosUI
import SwiftUI

/// iPhone & iPhone Duo 三态旗舰主舞台（曜石静夜 × 冷瓷建筑，彻底告别米黄色与隐蔽单球交互）
struct RootTimelineView: View {
    @Bindable var model: EchoAppModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPage: Int = 1           // 折叠态三屏索引：0 过去 · 1 今天 · 2 未来
    @State private var spreadLeftTab: Int = 0          // 展开对开态左页切换：0 过去 · 1 未来
    @State private var hingeSnapshot = DuoHingeSnapshot()
    @State private var voice = VoiceCaptureService()

    @State private var showComposeSheet = false
    @State private var showSettingsSheet = false
    @State private var showGuideSheet = false
    @State private var draftText = ""
    @State private var draftEnvelope: [Float]? = nil
    @State private var draftPhotoPath: String? = nil
    @State private var draftPalette3: [String]? = nil
    @State private var draftAudioPath: String? = nil
    @State private var draftPreviousEchoId: UUID? = nil
    @State private var pendingSequelDraft: (topic: String, prevId: UUID)? = nil

    @State private var activeUnsealEcho: EchoProjection? = nil
    @State private var showAskEcho = false
    @State private var askQuery = ""
    @State private var showStackExpanded = false
    @State private var duoMetrics = DuoHingeMetrics()
    @State private var rippleOrigin = CGPoint(x: 196, y: 580)
    @State private var rippleStartDate: Date? = nil
    @State private var showRightEdgeGlow = false
    @State private var pickedPhotoItem: PhotosPickerItem? = nil
    @State private var isPressingEchoDock = false
    @State private var holdRecordTask: Task<Void, Never>? = nil
    @State private var dockNotice: String? = nil

    @Namespace private var glassNamespace

    private var palette: EchoPalette {
        EchoPalette.resolve(
            colorScheme: colorScheme,
            preference: model.appearancePreference,
            forceNightDrift: model.forceNightDriftPreview
        )
    }

    private var posture: EchoDuoPosture {
        hingeSnapshot.resolvePosture(fullSize: duoMetrics.fullSize, horizontalSizeClass: horizontalSizeClass)
    }

    var body: some View {
        GeometryReader { rootGeo in
            TimelineView(.animation(minimumInterval: 1.0 / 120.0, paused: rippleStartDate == nil)) { timeline in
                let elapsed = rippleStartDate.map { timeline.date.timeIntervalSince($0) } ?? 0

                ZStack {
                    EchoBreathableBackdrop(palette: palette, hasArrival: !model.arrivedEchoes.isEmpty)

                    Group {
                        switch posture {
                        case .foldedCompact:
                            foldedCompactLayout
                        case .unfoldedSpread:
                            unfoldedBookSpreadLayout
                        case .tabletopHalfFold:
                            tabletopDeskLayout
                        }
                    }
                    .echoWaterRipple(origin: rippleOrigin, elapsed: elapsed, reduceMotion: reduceMotion)

                    // 沉封入水后右侧边沿 350ms 香槟金微光
                    HStack {
                        Spacer()
                        LinearGradient(
                            colors: [.clear, palette.amber.opacity(0.9), .clear],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .frame(width: 3, height: 320)
                        .opacity(showRightEdgeGlow ? 1 : 0)
                        .animation(.easeOut(duration: 0.35), value: showRightEdgeGlow)
                    }
                    .allowsHitTesting(false)
                }
                .onChange(of: timeline.date) { _, newDate in
                    if let start = rippleStartDate, newDate.timeIntervalSince(start) > 0.76 {
                        rippleStartDate = nil
                    }
                }
            }
            .onAppear { duoMetrics = DuoHingeMetrics(proxy: rootGeo) }
            .onChange(of: rootGeo.size) { _, _ in duoMetrics = DuoHingeMetrics(proxy: rootGeo) }
            .onChange(of: rootGeo.safeAreaInsets) { _, _ in duoMetrics = DuoHingeMetrics(proxy: rootGeo) }
        }
        .observeDuoHinge($hingeSnapshot)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.bootstrap() }
            }
        }
        .sheet(isPresented: $showComposeSheet, onDismiss: {
            draftPreviousEchoId = nil
            draftPhotoPath = nil
            draftPalette3 = nil
            draftAudioPath = nil
        }) {
            PlungeSealSheet(
                model: model,
                palette: palette,
                initialText: draftText,
                envelope24: draftEnvelope,
                photoRelativePath: draftPhotoPath,
                palette3: draftPalette3,
                audioRelativePath: draftAudioPath,
                previousEchoId: draftPreviousEchoId,
                onSealed: {
                    triggerWaterRippleAndEdgeGlow()
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAskEcho) {
            askEchoSheet
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showSettingsSheet) {
            EchoSettingsSheet(
                model: model,
                palette: palette,
                onOpenGuide: {
                    showSettingsSheet = false
                    Task {
                        try? await Task.sleep(nanoseconds: 320_000_000)
                        showGuideSheet = true
                    }
                }
            )
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showGuideSheet) {
            EchoGuideSheet(
                model: model,
                palette: palette,
                onFinishAndTryDemo: {
                    Task {
                        await model.seedQuickTryArrivedEcho()
                        selectedPage = 1
                    }
                }
            )
            .presentationDetents([.large])
        }
        .onAppear {
            if !model.hasSeenPlaybookGuide {
                Task {
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    if !model.hasSeenPlaybookGuide {
                        showGuideSheet = true
                    }
                }
            }
        }
        .fullScreenCover(item: $activeUnsealEcho, onDismiss: {
            if let sequel = pendingSequelDraft {
                pendingSequelDraft = nil
                draftText = "关于「\(sequel.topic)」的下一声："
                draftEnvelope = nil
                draftPhotoPath = nil
                draftPalette3 = nil
                draftAudioPath = nil
                draftPreviousEchoId = sequel.prevId
                showComposeSheet = true
            }
        }) { echo in
            FrostUnsealView(
                model: model,
                echo: echo,
                palette: palette,
                onRequestSequel: { topicHint, prevId in
                    pendingSequelDraft = (topicHint, prevId)
                }
            )
        }
        .onChange(of: pickedPhotoItem) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let saved = await model.storeDarkroomPhoto(data) {
                    draftPhotoPath = saved.relativePath
                    draftPalette3 = saved.palette3
                }
                draftText = ""
                draftEnvelope = nil
                draftAudioPath = nil
                draftPreviousEchoId = nil
                pickedPhotoItem = nil
                showComposeSheet = true
            }
        }
    }

    // MARK: - 形态 1：折叠外屏 / 常规 iPhone 单手三屏

    private var foldedCompactLayout: some View {
        ZStack {
            VStack(spacing: 0) {
                floatingTopNavigation
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                TabView(selection: $selectedPage) {
                    PastArchiveView(model: model, palette: palette)
                        .tag(0)
                    todayStage(horizontalPadding: 22, showDateInHero: true)
                        .tag(1)
                    FutureDepthView(
                        model: model,
                        palette: palette,
                        onEarlyUnseal: { echo in activeUnsealEcho = echo }
                    )
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }

            VStack {
                Spacer()
                floatingEchoDock
                    .padding(.bottom, 16)
            }
        }
    }

    // MARK: - 形态 2：iPhone Duo 展开内屏「时空对开本」双栏（折痕中轴精确对齐物理屏幕 50%）

    private var unfoldedBookSpreadLayout: some View {
        HStack(spacing: 0) {
            // 左书页：精确占据物理左半屏（顶部切换胶囊直接担当页面标题，消除重复大标题）
            VStack(spacing: 0) {
                HStack {
                    GlassEffectContainer(spacing: 4) {
                        HStack(spacing: 4) {
                            spreadLeftPill("过去", index: 0)
                            spreadLeftPill(model.inTransitEchoes.isEmpty ? "未来" : "未来 \(model.inTransitEchoes.count)", index: 1)
                        }
                        .padding(4)
                        .echoLiquidGlass(in: Capsule(), interactive: false, palette: palette)
                    }
                    Spacer()
                }
                .padding(.horizontal, 24)
                .padding(.top, 14)
                .padding(.bottom, 8)

                if spreadLeftTab == 0 {
                    PastArchiveView(model: model, palette: palette, hideHeader: true)
                } else {
                    FutureDepthView(
                        model: model,
                        palette: palette,
                        onEarlyUnseal: { echo in activeUnsealEcho = echo },
                        hideHeader: true
                    )
                }
            }
            .frame(width: duoMetrics.verticalCreaseLeftWidth())
            .frame(maxHeight: .infinity)

            // 物理中轴折痕呼吸带（精准落于物理屏幕正中 50%）
            DuoCreaseGutter(palette: palette, angleDegrees: hingeSnapshot.angleDegrees, axis: .vertical)

            // 右书页：纯净「今天」聚焦主场 + 日期刻标 + 统一工具钮 + 右手拇指声学控制台
            ZStack {
                VStack(spacing: 0) {
                    HStack(alignment: .center) {
                        Text(todayHeaderDate)
                            .font(EchoTypography.monoScale(12))
                            .tracking(1.0)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        topUtilityButtons
                    }
                    .padding(.horizontal, 24)
                    .padding(.top, 14)
                    .padding(.bottom, 4)

                    todayStage(horizontalPadding: 24, showDateInHero: false)
                }

                VStack {
                    Spacer()
                    floatingEchoDock
                        .padding(.bottom, 20)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func spreadLeftPill(_ title: String, index: Int) -> some View {
        let isSelected = spreadLeftTab == index
        return Button {
            withAnimation(EchoMotion.fluid) { spreadLeftTab = index }
        } label: {
            Text(title)
                .font(EchoTypography.caption(13).weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? palette.inkPresent : palette.inkSecondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 7)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(.clear)
                            .echoLiquidGlass(in: Capsule(), interactive: true, palette: palette)
                            .glassEffectID("spreadLeftNav", in: glassNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 形态 3：iPhone Duo 竖向半折立式桌面态（上屏声学桌钟画廊，下屏实体感触控底座）

    private var tabletopDeskLayout: some View {
        VStack(spacing: 0) {
            // 上半屏：精准占据物理上半屏
            VStack(spacing: 16) {
                HStack {
                    Text("回声 · 桌钟")
                        .font(EchoTypography.monoScale(11))
                        .tracking(1.6)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    topUtilityButtons
                }
                .padding(.top, 12)

                Spacer()

                if let firstArrived = model.arrivedEchoes.first {
                    AcousticGlyphView(
                        text: firstArrived.rawText,
                        kind: firstArrived.kind,
                        envelope24: firstArrived.envelope24,
                        tint: palette.amber,
                        size: 94,
                        isBreathing: true
                    )
                    Text("关于：\(firstArrived.topic)")
                        .font(EchoTypography.pastHero(26))
                        .foregroundStyle(palette.inkPresent)
                    Text("\(daysAgoLabel(firstArrived.createdAt))留给今天的 · \(firstArrived.kind.displayTitle)")
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.amber)
                } else {
                    ZStack {
                        AcousticGlyphView(
                            text: "tabletop-clock",
                            kind: .prediction,
                            tint: palette.amber.opacity(0.28),
                            size: 160,
                            isBreathing: true
                        )
                        TimelineView(.periodic(from: .now, by: 30)) { ctx in
                            Text(ctx.date, format: .dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits))
                                .font(.system(size: 68, weight: .ultraLight, design: .monospaced))
                                .foregroundStyle(palette.inkPresent)
                        }
                    }

                    Text(model.nearestReturnLabel.map { "封存中 \(model.inTransitEchoes.count) 条 · 最近 \($0) 到期" } ?? "此刻安静 · 在下方留一句话给明天")
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .echoPaperCard(palette: palette, cornerRadius: 99)
                }

                Spacer()
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: .infinity)
            .frame(height: duoMetrics.horizontalCreaseTopHeight())

            // 物理水平折痕呼吸安全带（精准落于纵轴 50%）
            DuoCreaseGutter(palette: palette, angleDegrees: hingeSnapshot.angleDegrees, axis: .horizontal)

            // 下半屏：桌面声学操作台
            VStack(spacing: 20) {
                Spacer()
                if let firstArrived = model.arrivedEchoes.first {
                    Button {
                        activeUnsealEcho = firstArrived
                    } label: {
                        HStack(spacing: 8) {
                            Text("擦开看看这条回声")
                                .font(EchoTypography.presentBody(15).weight(.semibold))
                            Image(systemName: "arrow.right")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(palette.ctaInk)
                        .padding(.horizontal, 28)
                        .padding(.vertical, 14)
                        .background(palette.ctaFill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                floatingEchoDock
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - 顶部统一 Liquid Glass 导航与工具栏（问回声 + 设置与模型）

    private var floatingTopNavigation: some View {
        HStack {
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 4) {
                    navPill("过去", index: 0)
                    navPill("今天", index: 1)
                    navPill(model.inTransitEchoes.isEmpty ? "未来" : "未来 \(model.inTransitEchoes.count)", index: 2)
                }
                .padding(4)
                .echoLiquidGlass(in: Capsule(), interactive: false, palette: palette)
            }

            Spacer()
            topUtilityButtons
        }
        .padding(.horizontal, 22)
    }

    private var topUtilityButtons: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    showAskEcho = true
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(palette.inkPresent)
                        .frame(width: 36, height: 36)
                }
                .echoLiquidGlass(in: Circle(), palette: palette)
                .accessibilityLabel("问回声")

                Button {
                    showSettingsSheet = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "gearshape")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 36, height: 36)
                        if model.isCustomLLMReady {
                            Circle()
                                .fill(palette.amber)
                                .frame(width: 6, height: 6)
                                .offset(x: -7, y: 7)
                        }
                    }
                }
                .echoLiquidGlass(in: Circle(), palette: palette)
                .accessibilityLabel("设置与模型")
            }
        }
    }

    private func navPill(_ title: String, index: Int) -> some View {
        let isSelected = selectedPage == index
        return Button {
            withAnimation(EchoMotion.fluid) { selectedPage = index }
        } label: {
            Text(title)
                .font(EchoTypography.caption(13).weight(isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? palette.inkPresent : palette.inkSecondary)
                .padding(.horizontal, 14)
                .padding(.vertical, 7)
                .background {
                    if isSelected {
                        Capsule()
                            .fill(.clear)
                            .echoLiquidGlass(in: Capsule(), interactive: true, palette: palette)
                            .glassEffectID("activeNav", in: glassNamespace)
                    }
                }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 中屏 / 右页：「今天」聚焦

    private func todayStage(horizontalPadding: CGFloat, showDateInHero: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 4) {
                        if showDateInHero {
                            Text(todayHeaderDate)
                                .font(EchoTypography.monoScale(11))
                                .tracking(1.2)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        Text("今天")
                            .font(EchoTypography.presentHero(30))
                            .foregroundStyle(palette.inkPresent)
                    }

                    Spacer()

                    if !model.arrivedEchoes.isEmpty {
                        Text("\(model.arrivedEchoes.count) 条待打开")
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.amber)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(palette.amberSoft, in: Capsule())
                    }
                }
                .padding(.top, showDateInHero ? 10 : 6)

                if !model.arrivedEchoes.isEmpty {
                    arrivedSection
                } else {
                    sereneEmptyTodayCard
                }

                if let resonance = model.activeResonance {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkle")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.amber)
                        Text("刚才写下的这句，和 \(resonance.daysRemaining) 天后到期的一条话题相近。")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkPresent)
                        Spacer()
                    }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 14)
                    .echoPaperCard(palette: palette, cornerRadius: 18)
                    .onTapGesture {
                        withAnimation(EchoMotion.fluid) {
                            if posture == .unfoldedSpread {
                                spreadLeftTab = 1
                            } else {
                                selectedPage = 2
                            }
                        }
                    }
                }

                // 精炼的底栏节奏状态条
                HStack(spacing: 8) {
                    Circle()
                        .fill(model.inTransitEchoes.isEmpty ? palette.inkSecondary.opacity(0.4) : palette.amber)
                        .frame(width: 6, height: 6)
                    if let nearest = model.nearestReturnLabel {
                        Text("封存中 \(model.inTransitEchoes.count) 条 · 最近 \(nearest) 到期")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkSecondary)
                    } else {
                        Text("今天就这些。")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 4)

                Spacer(minLength: 120)
            }
            .frame(maxWidth: posture == .foldedCompact ? 560 : .infinity, alignment: .leading)
            .padding(.horizontal, horizontalPadding)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private var arrivedSection: some View {
        let arrived = model.arrivedEchoes
        if arrived.count >= 3 && !showStackExpanded {
            VStack(spacing: 12) {
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(palette.surface.opacity(0.55))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.6))
                        .frame(height: 190)
                        .scaleEffect(0.92)
                        .offset(y: 14)

                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(palette.surface.opacity(0.8))
                        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(palette.hairline, lineWidth: 0.6))
                        .frame(height: 190)
                        .scaleEffect(0.96)
                        .offset(y: 7)

                    arrivedHeroCard(arrived[0], extraStackCount: arrived.count - 1)
                }
                .padding(.bottom, 10)

                Button {
                    withAnimation(EchoMotion.fluid) { showStackExpanded = true }
                } label: {
                    Text("展开其余 \(arrived.count - 1) 声（有空再慢慢开）")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
            }
        } else {
            VStack(spacing: 14) {
                ForEach(arrived) { echo in
                    arrivedHeroCard(echo, extraStackCount: 0)
                }
                if arrived.count >= 3 && showStackExpanded {
                    Button {
                        withAnimation(EchoMotion.fluid) { showStackExpanded = false }
                    } label: {
                        Text("重新叠起")
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func arrivedHeroCard(_ echo: EchoProjection, extraStackCount: Int) -> some View {
        Button {
            activeUnsealEcho = echo
        } label: {
            VStack(alignment: .leading, spacing: 18) {
                HStack(spacing: 8) {
                    Text("\(daysAgoLabel(echo.createdAt))留给今天的")
                        .font(EchoTypography.caption(12).weight(.medium))
                        .foregroundStyle(palette.amber)

                    Text(echo.kind.displayTitle)
                        .font(EchoTypography.monoScale(10))
                        .foregroundStyle(palette.inkPresent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.hairline, in: Capsule())

                    Spacer()

                    if echo.stakeText != nil {
                        Label("有个小约定", systemImage: "seal.fill")
                            .font(EchoTypography.monoScale(10))
                            .foregroundStyle(palette.amber)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(palette.amberSoft, in: Capsule())
                    }
                }

                HStack(spacing: 16) {
                    AcousticGlyphView(
                        text: echo.rawText,
                        kind: echo.kind,
                        envelope24: echo.envelope24,
                        tint: palette.amber,
                        size: 54,
                        isBreathing: true
                    )

                    VStack(alignment: .leading, spacing: 5) {
                        Text("关于：\(echo.topic)")
                            .font(EchoTypography.presentTitle(19))
                            .foregroundStyle(palette.inkPresent)
                            .multilineTextAlignment(.leading)
                        Text("先记下你现在的看法，再擦开当时的原话")
                            .font(EchoTypography.caption(13))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }

                HStack {
                    Text("擦开看看")
                        .font(EchoTypography.presentBody(14).weight(.semibold))
                    Spacer()
                    if extraStackCount > 0 {
                        Text("还有 \(extraStackCount) 条")
                            .font(EchoTypography.caption(11))
                            .opacity(0.7)
                    }
                    Image(systemName: "arrow.right")
                        .font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(palette.ctaInk)
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
                .background(palette.ctaFill, in: Capsule())
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .echoPaperCard(palette: palette, cornerRadius: 24, accentBorder: true)
        }
        .buttonStyle(.plain)
    }

    private var sereneEmptyTodayCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                AcousticGlyphView(
                    text: "calm-today",
                    kind: .prediction,
                    tint: palette.inkSecondary,
                    size: 32,
                    isBreathing: true
                )
                Text("今天没有回声回来")
                    .font(EchoTypography.presentTitle(18))
                    .foregroundStyle(palette.inkPresent)
            }

            Text(model.nearestReturnLabel.map { "封存中的回声还没到期，最近一条 \($0) 提醒你打开。" }
                 ?? "点下方「写一句」或按住说话，把此刻的一个判断或想法封存给未来的自己。")
                .font(EchoTypography.caption(14))
                .foregroundStyle(palette.inkSecondary)
                .lineSpacing(5)

                HStack(spacing: 10) {
                    if model.ledger.echoes.isEmpty {
                        Button {
                            Task { await model.seedRealisticSampleJourney() }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 12, weight: .semibold))
                                Text("载入 3 条示例，立刻体验")
                                    .font(EchoTypography.caption(13).weight(.semibold))
                            }
                            .foregroundStyle(palette.ctaInk)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            .background(palette.ctaFill, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            showGuideSheet = true
                        } label: {
                            Label("30 秒新手指引", systemImage: "book.pages")
                                .font(EchoTypography.caption(13).weight(.medium))
                                .foregroundStyle(palette.inkPresent)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(palette.hairline, in: Capsule())
                        }
                        .buttonStyle(.plain)

                        Button {
                            Task { await model.seedQuickTryArrivedEcho() }
                        } label: {
                            Label("放一条马上试玩", systemImage: "sparkles")
                                .font(EchoTypography.caption(13).weight(.semibold))
                                .foregroundStyle(palette.amber)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 9)
                                .background(palette.amberSoft, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
        }
        .padding(22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 24)
    }

    // MARK: - 底部旗舰三槽声学控制台（告别孤球盲猜：暗房拍照 · 写/长按说 · 粘贴剪贴板）

    private var floatingEchoDock: some View {
        VStack(spacing: 10) {
            if voice.isRecording {
                HStack(spacing: 10) {
                    Circle()
                        .fill(palette.amber)
                        .frame(width: 8, height: 8)
                    Text(voice.transcript.isEmpty ? "正在聆听，松手结束录音…" : "「\(voice.transcript)」")
                        .font(EchoTypography.presentBody(14))
                        .foregroundStyle(palette.inkPresent)
                        .lineLimit(2)
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 11)
                .echoLiquidGlass(in: Capsule(), tint: palette.amber.opacity(0.16), interactive: false, palette: palette)
                .transition(.scale(scale: 0.94).combined(with: .opacity))
            } else if let notice = dockNotice {
                Text(notice)
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkPresent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .echoLiquidGlass(in: Capsule(), interactive: false, palette: palette)
                    .transition(.opacity)
            }

            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 10) {
                    // 左槽：拍张照封存
                    PhotosPicker(selection: $pickedPhotoItem, matching: .images) {
                        Image(systemName: "camera.aperture")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 44, height: 44)
                            .background(palette.hairline.opacity(0.55), in: Circle())
                    }
                    .accessibilityLabel("拍张照封存")

                    // 中槽核心主按钮：轻点写一句 · 长按说话
                    HStack(spacing: 10) {
                        AcousticGlyphView(
                            text: voice.isRecording ? voice.transcript : "echo-dock",
                            kind: .prediction,
                            tint: voice.isRecording ? palette.amber : palette.ctaInk,
                            size: 24,
                            liveAmplitude: voice.liveAmplitude,
                            isBreathing: !voice.isRecording
                        )
                        Text(voice.isRecording ? "松手结束录音" : "写一句 · 长按说")
                            .font(EchoTypography.presentBody(14).weight(.semibold))
                            .foregroundStyle(voice.isRecording ? palette.amber : palette.ctaInk)
                    }
                    .padding(.horizontal, 20)
                    .frame(height: 46)
                    .background(
                        Capsule()
                            .fill(voice.isRecording ? palette.amberSoft : palette.ctaFill)
                    )
                    .scaleEffect(voice.isRecording ? 1.05 : (isPressingEchoDock ? 0.96 : 1.0))
                    .animation(EchoMotion.responsive, value: voice.isRecording)
                    .animation(EchoMotion.micro, value: isPressingEchoDock)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { _ in
                                if !isPressingEchoDock {
                                    isPressingEchoDock = true
                                    holdRecordTask?.cancel()
                                    holdRecordTask = Task {
                                        try? await Task.sleep(nanoseconds: 250_000_000)
                                        guard !Task.isCancelled, isPressingEchoDock else { return }
                                        HapticsEngine.shared.playPlungeDetent(step: 0)
                                        await voice.beginPressAndRecord()
                                    }
                                }
                            }
                            .onEnded { _ in
                                isPressingEchoDock = false
                                holdRecordTask?.cancel()
                                holdRecordTask = nil

                                if voice.isRecording {
                                    Task {
                                        let result = await voice.finishRecordingGracefully()
                                        if !result.text.isEmpty {
                                            var savedAudio: String? = nil
                                            if let fileURL = result.audioFileURL {
                                                savedAudio = await model.storeVoiceAudio(from: fileURL)
                                                try? FileManager.default.removeItem(at: fileURL)
                                            }
                                            draftText = result.text
                                            draftEnvelope = result.envelope24
                                            draftAudioPath = savedAudio
                                            draftPhotoPath = nil
                                            draftPalette3 = nil
                                            draftPreviousEchoId = nil
                                            showComposeSheet = true
                                        } else if let fileURL = result.audioFileURL {
                                            try? FileManager.default.removeItem(at: fileURL)
                                        }
                                    }
                                } else {
                                    draftText = ""
                                    draftEnvelope = nil
                                    draftPhotoPath = nil
                                    draftPalette3 = nil
                                    draftAudioPath = nil
                                    draftPreviousEchoId = nil
                                    showComposeSheet = true
                                }
                            }
                    )
                    .accessibilityLabel("写一句或长按语音记录")

                    // 右槽：粘贴剪贴板快速封存
                    Button {
                        if let clip = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty {
                            draftText = clip
                            draftEnvelope = nil
                            draftPhotoPath = nil
                            draftPalette3 = nil
                            draftAudioPath = nil
                            draftPreviousEchoId = nil
                            showComposeSheet = true
                        } else {
                            showTemporaryNotice("剪贴板暂无文字")
                        }
                    } label: {
                        Image(systemName: "doc.on.clipboard")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 44, height: 44)
                            .background(palette.hairline.opacity(0.55), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("粘贴剪贴板")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .echoLiquidGlass(in: Capsule(), interactive: false, palette: palette)
            }
        }
    }

    private func showTemporaryNotice(_ message: String) {
        withAnimation(EchoMotion.micro) { dockNotice = message }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if dockNotice == message {
                withAnimation(EchoMotion.micro) { dockNotice = nil }
            }
        }
    }

    // MARK: - 问回声（支持离线原话检索 + 可选自定义 API 语义回忆对照）

    private var askEchoSheet: some View {
        NavigationStack {
            ZStack {
                EchoBreathableBackdrop(palette: palette)
                VStack(spacing: 16) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(palette.inkSecondary)
                        TextField("搜搜过去的自己说过什么…", text: $askQuery)
                            .font(EchoTypography.presentBody(16))
                            .foregroundStyle(palette.inkPresent)
                        if model.isAskingLLM {
                            ProgressView()
                                .controlSize(.small)
                        }
                    }
                    .padding(16)
                    .echoPaperCard(palette: palette, cornerRadius: 18)

                    if let summary = model.askLLMSummary, !summary.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.amber)
                                Text("AI 回忆线索 · 仅引用你已打开的原话")
                                    .font(EchoTypography.monoScale(10))
                                    .foregroundStyle(palette.amber)
                            }
                            Text(summary)
                                .font(EchoTypography.presentBody(15))
                                .foregroundStyle(palette.inkPresent)
                                .lineSpacing(5)
                        }
                        .padding(18)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .echoPaperCard(palette: palette, cornerRadius: 20, accentBorder: true)
                    }

                    if askQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Text("只用你自己的原话与知识库回答")
                                .font(EchoTypography.presentBody(15).weight(.medium))
                                .foregroundStyle(palette.inkPresent)
                            Text(model.isSecondBrainReady
                                 ? "已连通第二大脑（混合语义搜索）与 AI 回忆检索；还没到期的回声绝不会提前翻出。"
                                 : (model.isCustomLLMReady
                                    ? "已开启 AI 智能回忆搜索（自动隐藏隐私）；还没到期的记录不会被提前翻出。"
                                    : "还没到期的记录不会提前出现。可在设置里开启 AI 或连接第二大脑。"))
                                .font(EchoTypography.caption(13))
                                .foregroundStyle(palette.inkSecondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 24)
                        }
                        Spacer()
                    } else if model.askResults.isEmpty && model.secondBrainSearchHits.isEmpty && model.secondBrainMemoryHits.isEmpty && !model.isAskingLLM {
                        Spacer()
                        Text("过去和第二大脑里还没有找到相关内容。")
                            .font(EchoTypography.pastBody(18))
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                if !model.askResults.isEmpty {
                                    Text("回声里的原话")
                                        .font(EchoTypography.caption(12).weight(.medium))
                                        .foregroundStyle(palette.inkSecondary)

                                    ForEach(model.askResults) { hit in
                                        VStack(alignment: .leading, spacing: 8) {
                                            HStack {
                                                Text(Self.shortDate(hit.createdAt))
                                                    .font(EchoTypography.monoScale(11))
                                                    .foregroundStyle(palette.inkSecondary)
                                                Spacer()
                                                if let j = hit.judgment {
                                                    HStack(spacing: 4) {
                                                        Image(systemName: j.symbolName)
                                                            .font(.system(size: 10))
                                                        Text(j.displayTitle)
                                                            .font(EchoTypography.caption(12))
                                                    }
                                                    .foregroundStyle(palette.inkSecondary)
                                                }
                                            }
                                            Text("「\(hit.rawText)」")
                                                .font(EchoTypography.pastBody(16))
                                                .foregroundStyle(palette.inkPast)
                                                .lineSpacing(5)
                                        }
                                        .padding(18)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .echoPaperCard(palette: palette, cornerRadius: 20)
                                        .onTapGesture {
                                            Task { await model.recordHelpEvent(reason: "ask_echo_hit") }
                                        }
                                    }
                                }

                                if !model.secondBrainMemoryHits.isEmpty {
                                    Text("第二大脑 · 沉淀记忆")
                                        .font(EchoTypography.caption(12).weight(.medium))
                                        .foregroundStyle(palette.amber)
                                        .padding(.top, 4)

                                    ForEach(model.secondBrainMemoryHits) { mem in
                                        VStack(alignment: .leading, spacing: 6) {
                                            if !mem.project.isEmpty {
                                                Text(mem.project)
                                                    .font(EchoTypography.monoScale(10))
                                                    .foregroundStyle(palette.amber)
                                            }
                                            Text(mem.text)
                                                .font(EchoTypography.presentBody(14))
                                                .foregroundStyle(palette.inkPresent)
                                                .lineLimit(4)
                                                .lineSpacing(4)
                                        }
                                        .padding(16)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .echoPaperCard(palette: palette, cornerRadius: 18, accentBorder: true)
                                    }
                                }

                                if !model.secondBrainSearchHits.isEmpty {
                                    Text("第二大脑 · 相关资料与知识卡")
                                        .font(EchoTypography.caption(12).weight(.medium))
                                        .foregroundStyle(palette.inkSecondary)
                                        .padding(.top, 4)

                                    ForEach(model.secondBrainSearchHits) { item in
                                        VStack(alignment: .leading, spacing: 6) {
                                            HStack(spacing: 6) {
                                                Image(systemName: item.type == "card" ? "rectangle.stack.fill" : "doc.text.fill")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(palette.amber)
                                                Text(item.title)
                                                    .font(EchoTypography.presentBody(14).weight(.semibold))
                                                    .foregroundStyle(palette.inkPresent)
                                                    .lineLimit(1)
                                                Spacer()
                                                if !item.category.isEmpty {
                                                    Text(item.category)
                                                        .font(EchoTypography.monoScale(10))
                                                        .foregroundStyle(palette.inkSecondary)
                                                        .padding(.horizontal, 7)
                                                        .padding(.vertical, 2)
                                                        .background(palette.hairline, in: Capsule())
                                                }
                                            }
                                            if !item.excerpt.isEmpty {
                                                Text(item.excerpt)
                                                    .font(EchoTypography.caption(13))
                                                    .foregroundStyle(palette.inkSecondary)
                                                    .lineLimit(3)
                                                    .lineSpacing(4)
                                            }
                                        }
                                        .padding(16)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .echoPaperCard(palette: palette, cornerRadius: 18)
                                    }
                                }
                            }
                        }
                    }
                }
                .frame(maxWidth: 560)
                .padding(22)
            }
            .navigationTitle("问回声")
            .navigationBarTitleDisplayMode(.inline)
            .task(id: askQuery) {
                try? await Task.sleep(nanoseconds: 220_000_000)
                guard !Task.isCancelled else { return }
                await model.searchAskEcho(query: askQuery)
            }
        }
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
    }

    private func triggerWaterRippleAndEdgeGlow() {
        HapticsEngine.shared.playWaterSink()
        let xOrigin = posture == .unfoldedSpread ? duoMetrics.safeSize.width * 0.75 : duoMetrics.safeSize.width * 0.5
        rippleOrigin = CGPoint(x: xOrigin, y: duoMetrics.safeSize.height * 0.68)
        rippleStartDate = Date()
        showRightEdgeGlow = true
        Task {
            try? await Task.sleep(nanoseconds: 420_000_000)
            showRightEdgeGlow = false
        }
    }

    private var todayHeaderDate: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "EEEE · M月d日"
        return f.string(from: Date())
    }

    private func daysAgoLabel(_ date: Date) -> String {
        let days = max(0, Int(Date().timeIntervalSince(date) / 86400.0))
        if days == 0 { return "刚才" }
        return "\(days) 天前"
    }

    private static func shortDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd"
        return f.string(from: date)
    }
}
