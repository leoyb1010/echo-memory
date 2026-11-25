import EchoCore
import SwiftUI

/// 面向用户的直观自然中文标签（底层 enum rawValue 保持稳定兼容历史事件流与测试）
extension EchoJudgment {
    var displayTitle: String {
        switch self {
        case .hit: return "说中了"
        case .miss: return "没说中"
        case .insufficient: return "还不好说"
        case .worldChanged: return "情况变了"
        }
    }

    var symbolName: String {
        switch self {
        case .hit: return "circle.fill"
        case .miss: return "circle"
        case .insufficient: return "circle.dashed"
        case .worldChanged: return "diamond"
        }
    }
}

extension EchoKind {
    var displayTitle: String {
        switch self {
        case .prediction: return "预判"
        case .estimate: return "估时间"
        case .worry: return "担心"
        case .commitment: return "承诺"
        case .decision: return "决定"
        case .question: return "疑问"
        case .note: return "留言"
        }
    }
}

/// 左屏「过去」：我的习惯 + AI 记忆剖析 + 已经看过的 + 追踪系列 + 高光证据 + 随机重温
struct PastArchiveView: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    var hideHeader: Bool = false

    @State private var showConfidenceVault = false
    @State private var showTunerSheet = false

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 22) {
                if !hideHeader {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("ARCHIVE")
                                .font(EchoTypography.monoScale(10))
                                .tracking(1.8)
                                .foregroundStyle(palette.inkSecondary)
                            Text("过去")
                                .font(EchoTypography.presentHero(28))
                                .foregroundStyle(palette.inkPresent)
                        }
                        Spacer()
                        if model.pastJudgedEchoes.count >= 3 {
                            tunerButton
                        }
                    }
                    .padding(.top, 10)
                } else if model.pastJudgedEchoes.count >= 3 {
                    HStack {
                        Spacer()
                        tunerButton
                    }
                    .padding(.top, 4)
                }

                EchoRankCardView(snapshot: model.rank, palette: palette)

                EchoMirrorDeckView(snapshot: model.mirror, palette: palette)

                // AI × 第二大脑联合记忆分析（由用户主动点击触发，仅基于已打开记录与第二大脑长期资料）
                if model.isCustomLLMReady && (!model.pastJudgedEchoes.isEmpty || model.isSecondBrainReady) {
                    aiMemoryInsightCard
                }

                if let syncMsg = model.lastBrainSyncMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.icloud.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(palette.amber)
                        Text(syncMsg)
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .echoPaperCard(palette: palette, cornerRadius: 14)
                }

                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("已经看过的")
                            .font(EchoTypography.caption(12).weight(.medium))
                            .tracking(1.0)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        if !model.pastJudgedEchoes.isEmpty {
                            Text("\(model.pastJudgedEchoes.count) 条")
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.inkSecondary)
                        }
                    }

                    if model.pastJudgedEchoes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("还没有打开过的回声")
                                .font(EchoTypography.presentBody(15).weight(.medium))
                                .foregroundStyle(palette.inkPresent)
                            Text("等你打开第一条到期的回声并写下结果，它会安静留在这里。")
                                .font(EchoTypography.caption(13))
                                .foregroundStyle(palette.inkSecondary)
                                .lineSpacing(4)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .echoPaperCard(palette: palette, cornerRadius: 22)
                    } else {
                        VStack(spacing: 12) {
                            ForEach(model.pastJudgedEchoes) { echo in
                                judgedRow(echo)
                            }
                        }
                    }
                }

                if !model.serializedThreads.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("追踪系列")
                            .font(EchoTypography.caption(12).weight(.medium))
                            .tracking(1.0)
                            .foregroundStyle(palette.inkSecondary)

                        ForEach(model.serializedThreads, id: \.first?.id) { thread in
                            if let first = thread.first {
                                HStack {
                                    Image(systemName: "arrow.triangle.branch")
                                        .font(.system(size: 12))
                                        .foregroundStyle(palette.amber)
                                    Text(first.topic)
                                        .font(EchoTypography.presentBody(15))
                                        .foregroundStyle(palette.inkPresent)
                                    Spacer()
                                    Text("共 \(thread.count) 条")
                                        .font(EchoTypography.monoScale(11))
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(18)
                                .echoPaperCard(palette: palette, cornerRadius: 20)
                            }
                        }
                    }
                }

                if !model.confidenceVaultEchoes.isEmpty {
                    Button {
                        showConfidenceVault = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("高光证据")
                                    .font(EchoTypography.presentTitle(16))
                                    .foregroundStyle(palette.inkPresent)
                                Text("收着 \(model.confidenceVaultEchoes.count) 条没发生的担心与你真正做到的事")
                                    .font(EchoTypography.caption(12))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(20)
                        .echoPaperCard(palette: palette, cornerRadius: 22)
                    }
                    .buttonStyle(.plain)
                }

                Spacer(minLength: 120)
            }
            .padding(.horizontal, 24)
            .padding(.top, hideHeader ? 8 : 0)
        }
        .sheet(isPresented: $showConfidenceVault) {
            confidenceVaultSheet
        }
        .sheet(isPresented: $showTunerSheet) {
            EchoTunerSheet(
                echoes: model.pastJudgedEchoes,
                palette: palette,
                onPick: { Task { await model.recordHelpEvent(reason: "echo_tuner_pick") } }
            )
            .presentationDetents([.medium])
        }
    }

    private var aiMemoryInsightCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    model.isSecondBrainReady ? "AI × 第二大脑 · 记忆分析" : "AI 记忆分析",
                    systemImage: "sparkles"
                )
                .font(EchoTypography.caption(12).weight(.semibold))
                .foregroundStyle(palette.amber)
                Spacer()
                Button {
                    Task { await model.analyzeMemoryPatterns() }
                } label: {
                    if model.isAnalyzingMemory {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text(model.memoryInsight == nil ? "分析我的记忆规律" : "重新分析")
                            .font(EchoTypography.caption(12).weight(.medium))
                            .foregroundStyle(palette.inkPresent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(palette.hairline, in: Capsule())
                    }
                }
                .disabled(model.isAnalyzingMemory)
                .buttonStyle(.plain)
            }

            if let insight = model.memoryInsight {
                Text(insight.headline)
                    .font(EchoTypography.presentTitle(16))
                    .foregroundStyle(palette.inkPresent)
                ForEach(insight.observations, id: \.self) { obs in
                    Text("· \(obs)")
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.inkSecondary)
                        .lineSpacing(4)
                }
                Text("留给你的问题：\(insight.blindSpotQuestion)")
                    .font(EchoTypography.pastBody(15))
                    .foregroundStyle(palette.amber)
                    .padding(.top, 4)
            } else {
                Text(model.isSecondBrainReady
                     ? "结合你已验证的回声记录与 Mac mini 第二大脑里的相关资料，提炼你的判断习惯与盲区。"
                     : "仅基于你已打开的历史记录（自动隐藏隐私），帮你找出自己最准的直觉与容易看偏的习惯。")
                    .font(EchoTypography.caption(13))
                    .foregroundStyle(palette.inkSecondary)
                    .lineSpacing(4)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 22, accentBorder: model.memoryInsight != nil)
    }

    private var tunerButton: some View {
        Button {
            showTunerSheet = true
        } label: {
            Label("随机重温", systemImage: "dial.low")
                .font(EchoTypography.caption(12).weight(.medium))
                .foregroundStyle(palette.inkPresent)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
        }
        .echoLiquidGlass(in: Capsule(), palette: palette)
        .buttonStyle(.plain)
    }

    private func judgedRow(_ echo: EchoProjection) -> some View {
        let j = echo.latestJudgment?.judgment
        return HStack(spacing: 14) {
            AcousticGlyphView(
                text: echo.rawText,
                kind: echo.kind,
                envelope24: echo.envelope24,
                judgment: j,
                tint: palette.inkPresent,
                size: 38
            )
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Text(echo.topic)
                        .font(EchoTypography.presentBody(15).weight(.medium))
                        .foregroundStyle(palette.inkPresent)
                    Spacer()
                    if let j {
                        HStack(spacing: 4) {
                            Image(systemName: j.symbolName)
                                .font(.system(size: 10, weight: .semibold))
                            Text(j.displayTitle)
                                .font(EchoTypography.caption(11).weight(.medium))
                        }
                        .foregroundStyle(j == .hit ? palette.amber : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(palette.hairline, in: Capsule())
                    }
                }
                Text("「\(echo.rawText)」")
                    .font(EchoTypography.pastBody(14))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
        }
        .padding(18)
        .echoPaperCard(palette: palette, cornerRadius: 20)
        .contextMenu {
            if model.isSecondBrainReady {
                Button {
                    Task { await model.syncEchoToSecondBrainCard(echo) }
                } label: {
                    Label("存入第二大脑知识卡", systemImage: "square.and.arrow.up.on.square")
                }
            }
        }
    }

    private var confidenceVaultSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(model.confidenceVaultEchoes) { echo in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(echo.kind == .worry ? "当时很担心，后来没发生" : "当时答应自己，真的做到了")
                                .font(EchoTypography.monoScale(11))
                                .foregroundStyle(palette.amber)
                            Text("「\(echo.rawText)」")
                                .font(EchoTypography.pastBody(18))
                                .foregroundStyle(palette.inkPast)
                                .lineSpacing(6)
                        }
                        .padding(20)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .echoPaperCard(palette: palette, cornerRadius: 22)
                    }
                }
                .padding(24)
            }
            .background(palette.canvas)
            .navigationTitle("高光证据")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}

/// 「随机重温」：每次最多重温 3 条过去记录
struct EchoTunerSheet: View {
    let echoes: [EchoProjection]
    let palette: EchoPalette
    let onPick: () -> Void

    @State private var dialValue: Double = 0
    @State private var pickedIds: Set<UUID> = []
    @State private var currentPick: EchoProjection? = nil
    @State private var lastStep = 0

    var body: some View {
        VStack(spacing: 22) {
            HStack {
                Text("随机重温")
                    .font(EchoTypography.presentHero(22))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Text("\(pickedIds.count) / 3")
                    .font(EchoTypography.monoScale(13))
                    .foregroundStyle(palette.amber)
            }

            if pickedIds.count >= 3 || pickedIds.count >= echoes.count {
                Spacer()
                Text("今天就重温这三条，剩下的留给下次。")
                    .font(EchoTypography.pastBody(18))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            } else {
                if let pick = currentPick {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(pick.topic)
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.amber)
                        Text("「\(pick.rawText)」")
                            .font(EchoTypography.pastBody(19))
                            .foregroundStyle(palette.inkPast)
                            .lineSpacing(6)
                    }
                    .padding(22)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .echoPaperCard(palette: palette, cornerRadius: 22)
                } else {
                    Text("轻轻滑动下方刻度，随机翻出一条过去的记录。")
                        .font(EchoTypography.caption(14))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 36)
                }

                Slider(value: $dialValue, in: 0...100) { editing in
                    if !editing && pickedIds.count < 3 {
                        let pool = echoes.filter { !pickedIds.contains($0.id) }
                        if !pool.isEmpty {
                            let idx = Int(dialValue.rounded()) % pool.count
                            let selected = pool[idx]
                            withAnimation(EchoMotion.fluid) {
                                currentPick = selected
                                pickedIds.insert(selected.id)
                            }
                            HapticsEngine.shared.playJudgmentStamp()
                            onPick()
                        }
                    }
                }
                .tint(palette.amber)
                .onChange(of: dialValue) { _, val in
                    let step = Int(val / 5)
                    if step != lastStep {
                        lastStep = step
                        HapticsEngine.shared.playPlungeDetent(step: 0)
                    }
                }
            }
        }
        .padding(26)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvas)
    }
}
