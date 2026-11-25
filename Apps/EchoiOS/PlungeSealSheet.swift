import EchoCore
import SwiftUI

/// 沉封写一句控制台（清晰三段式布局：编辑器 + 5 档直选归来日矩阵 + 高对比确认沉封钮，告别冲突手势）
struct PlungeSealSheet: View {
    @Bindable var model: EchoAppModel
    let palette: EchoPalette
    let initialText: String
    let envelope24: [Float]?
    let photoRelativePath: String?
    let palette3: [String]?
    let audioRelativePath: String?
    let previousEchoId: UUID?
    let onSealed: () -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var editorFocused: Bool

    @State private var text: String = ""
    @State private var customTopic: String = ""
    @State private var selectedKind: EchoKind = .prediction
    @State private var selectedConfidence: ConfidenceTier? = nil
    @State private var stakeText: String = ""
    @State private var showStakeEditor = false
    @State private var hookProposal: QuickHookProposal? = nil
    @State private var hookTask: Task<Void, Never>? = nil

    /// 默认选中「3 天后」（索引 1），轻点任意档位即切，零猜测直接一键沉封
    @State private var selectedHorizonIndex: Int = 1
    @State private var useHookProposalDate: Bool = false
    @State private var showCustomDatePicker = false
    @State private var customFarDate: Date = Calendar.current.date(byAdding: .day, value: 90, to: Date()) ?? Date()

    private struct HorizonOption {
        let title: String
        let subtitle: String
        let computeDate: (Date) -> Date
        let isOvernight: Bool
        let isFarCustom: Bool
        let estimatedDays: Double?
    }

    private var horizons: [HorizonOption] {
        let cal = Calendar.current
        let now = Date()
        let nextMorning = EchoDateCalculator.nextMorningNineThirty(from: now, calendar: cal)
        return [
            HorizonOption(
                title: "明早 09:30",
                subtitle: Self.mdLabel(nextMorning),
                computeDate: { EchoDateCalculator.nextMorningNineThirty(from: $0, calendar: cal) },
                isOvernight: true,
                isFarCustom: false,
                estimatedDays: 0.5
            ),
            HorizonOption(
                title: "3 天后",
                subtitle: Self.mdLabel(cal.date(byAdding: .day, value: 3, to: now) ?? now),
                computeDate: { cal.date(byAdding: .day, value: 3, to: $0) ?? $0 },
                isOvernight: false,
                isFarCustom: false,
                estimatedDays: 3
            ),
            HorizonOption(
                title: "7 天后",
                subtitle: Self.mdLabel(cal.date(byAdding: .day, value: 7, to: now) ?? now),
                computeDate: { cal.date(byAdding: .day, value: 7, to: $0) ?? $0 },
                isOvernight: false,
                isFarCustom: false,
                estimatedDays: 7
            ),
            HorizonOption(
                title: "30 天后",
                subtitle: Self.mdLabel(cal.date(byAdding: .day, value: 30, to: now) ?? now),
                computeDate: { cal.date(byAdding: .day, value: 30, to: $0) ?? $0 },
                isOvernight: false,
                isFarCustom: false,
                estimatedDays: 30
            ),
            HorizonOption(
                title: "自定义日期",
                subtitle: Self.mdLabel(customFarDate),
                computeDate: { _ in customFarDate },
                isOvernight: false,
                isFarCustom: true,
                estimatedDays: max(1, customFarDate.timeIntervalSinceNow / 86400.0)
            )
        ]
    }

    private var activeTargetSummary: String {
        if useHookProposalDate, let prop = hookProposal {
            return prop.displayDateLabel
        }
        let opt = horizons[selectedHorizonIndex]
        return "\(opt.title)（\(opt.subtitle)）"
    }

    var body: some View {
        ZStack {
            EchoBreathableBackdrop(palette: palette, hasArrival: false)

            VStack(spacing: 0) {
                headerBar
                    .padding(.horizontal, 22)
                    .padding(.top, 16)
                    .padding(.bottom, 12)

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 16) {
                        mediaAttachmentBadge
                        editorCard
                        horizonSelectorSection
                    }
                    .frame(maxWidth: 540)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 20)
                    .frame(maxWidth: .infinity)
                }

                // 底部明确主操作区（空态深底清晰灰字，输入后高对比实心亮起）
                VStack(spacing: 0) {
                    let isReady = !effectiveStatementText.isEmpty
                    Button {
                        commitSelectedHorizon()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "water.waves")
                                .font(.system(size: 14, weight: .semibold))
                            Text("封存到 · \(activeTargetSummary)")
                                .font(EchoTypography.presentBody(16).weight(.semibold))
                        }
                        .foregroundStyle(isReady ? palette.ctaInk : palette.inkSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(
                            Capsule()
                                .fill(isReady ? palette.ctaFill : palette.surfaceElevated)
                                .overlay(
                                    Capsule()
                                        .strokeBorder(isReady ? .clear : palette.hairline, lineWidth: 0.8)
                                )
                        )
                    }
                    .disabled(!isReady)
                    .buttonStyle(.plain)
                    .frame(maxWidth: 540)
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 18)
            }
        }
        .preferredColorScheme(model.appearancePreference.preferredColorScheme)
        .onAppear {
            text = initialText
            if initialText.isEmpty && photoRelativePath == nil { editorFocused = true }
            refreshHook(for: initialText)
        }
        .onDisappear {
            hookTask?.cancel()
        }
        .onChange(of: text) { _, newValue in
            refreshHook(for: newValue)
        }
        .sheet(isPresented: $showCustomDatePicker) {
            farFutureSheet
                .presentationDetents([.medium])
        }
    }

    @ViewBuilder
    private var mediaAttachmentBadge: some View {
        if let pal = palette3, !pal.isEmpty {
            HStack(spacing: 12) {
                LinearGradient(
                    colors: pal.map { Color(echoHex: $0) },
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .frame(width: 44, height: 26)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text("已附照片（到期打开时才会显现）")
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .echoPaperCard(palette: palette, cornerRadius: 16)
        } else if audioRelativePath != nil {
            HStack(spacing: 8) {
                Image(systemName: "waveform")
                    .foregroundStyle(palette.amber)
                Text("已录下原声（到期打开时回放）")
                    .font(EchoTypography.caption(12))
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .echoPaperCard(palette: palette, cornerRadius: 16)
        }
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            // 类型选择条
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach([EchoKind.prediction, .estimate, .worry, .commitment, .decision, .question], id: \.self) { k in
                        let selected = selectedKind == k
                        Button {
                            HapticsEngine.shared.playPlungeDetent(step: 0)
                            withAnimation(EchoMotion.micro) { selectedKind = k }
                        } label: {
                            Text(k.displayTitle)
                                .font(EchoTypography.caption(12).weight(selected ? .semibold : .regular))
                                .foregroundStyle(selected ? palette.ctaInk : palette.inkSecondary)
                                .padding(.horizontal, 13)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selected ? palette.ctaFill : palette.hairline)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            ZStack(alignment: .topLeading) {
                if text.isEmpty {
                    Text("写一句给未来自己的话…")
                        .font(EchoTypography.presentBody(17))
                        .foregroundStyle(palette.inkSecondary.opacity(0.65))
                        .padding(.top, 8)
                        .padding(.leading, 4)
                }
                TextEditor(text: $text)
                    .font(EchoTypography.presentBody(17))
                    .foregroundStyle(palette.inkPresent)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 82, maxHeight: 120)
                    .focused($editorFocused)
            }

            // 简短标题（到期前只显示标题，不剧透原话）
            HStack(spacing: 8) {
                Text("标题")
                    .font(EchoTypography.caption(12).weight(.medium))
                    .foregroundStyle(palette.inkSecondary)
                TextField("给这条起个标题（留空将自动生成，不剧透内容）", text: $customTopic)
                    .font(EchoTypography.caption(13))
                    .foregroundStyle(palette.inkPresent)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(palette.hairline.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            if selectedKind == .prediction || selectedKind == .estimate || selectedKind == .commitment {
                HStack(spacing: 8) {
                    ForEach(ConfidenceTier.allCases, id: \.self) { tier in
                        let on = selectedConfidence == tier
                        Button {
                            HapticsEngine.shared.playPlungeDetent(step: 1)
                            selectedConfidence = on ? nil : tier
                        } label: {
                            Text(tier.rawValue)
                                .font(EchoTypography.caption(11).weight(on ? .semibold : .regular))
                                .foregroundStyle(on ? palette.amber : palette.inkSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule()
                                        .fill(on ? palette.amberSoft : .clear)
                                        .overlay(Capsule().strokeBorder(on ? palette.amber.opacity(0.6) : palette.hairline, lineWidth: 0.7))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer()
                    if model.isStakeFeatureVisible {
                        Button {
                            withAnimation(EchoMotion.responsive) { showStakeEditor.toggle() }
                        } label: {
                            Label(stakeText.isEmpty ? "加个小约定" : "已加约定", systemImage: "seal")
                                .font(EchoTypography.caption(12).weight(.medium))
                                .foregroundStyle(palette.amber)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if showStakeEditor {
                VStack(alignment: .leading, spacing: 8) {
                    TextField("顺手写一个只对自己生效的小约定…", text: $stakeText)
                        .font(EchoTypography.caption(13))
                        .foregroundStyle(palette.inkPresent)
                        .padding(10)
                        .background(palette.hairline, in: RoundedRectangle(cornerRadius: 12))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(["准时请自己喝手冲", "超期下次估时自觉 ×2", "成真记入年度高光"], id: \.self) { preset in
                                Button(preset) { stakeText = preset }
                                    .font(EchoTypography.caption(11))
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(palette.hairline.opacity(0.6), in: Capsule())
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .echoPaperCard(palette: palette, cornerRadius: 24)
    }

    private var horizonSelectorSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("什么时候提醒我看")
                    .font(EchoTypography.caption(12).weight(.medium))
                    .tracking(0.8)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if model.isProposingHookLLM {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                        Text("AI 识别中…")
                            .font(EchoTypography.caption(11))
                            .foregroundStyle(palette.amber)
                    }
                } else if let proposal = hookProposal {
                    Button {
                        HapticsEngine.shared.playPlungeDetent(step: 2)
                        withAnimation(EchoMotion.micro) { useHookProposalDate = true }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10))
                            Text("AI 建议：\(proposal.displayDateLabel)")
                                .font(EchoTypography.caption(11).weight(.semibold))
                        }
                        .foregroundStyle(useHookProposalDate ? palette.ctaInk : palette.amber)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(
                            Capsule().fill(useHookProposalDate ? palette.amber : palette.amberSoft)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(0..<4, id: \.self) { idx in
                    let opt = horizons[idx]
                    let isSelected = !useHookProposalDate && selectedHorizonIndex == idx
                    Button {
                        HapticsEngine.shared.playPlungeDetent(step: idx)
                        useHookProposalDate = false
                        selectedHorizonIndex = idx
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(opt.title)
                                    .font(EchoTypography.presentBody(14).weight(.semibold))
                                    .foregroundStyle(isSelected ? palette.amber : palette.inkPresent)
                                Text(opt.subtitle)
                                    .font(EchoTypography.monoScale(11))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            Spacer()
                            if isSelected {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 16))
                                    .foregroundStyle(palette.amber)
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .echoPaperCard(palette: palette, cornerRadius: 16, accentBorder: isSelected)
                    }
                    .buttonStyle(.plain)
                }
            }

            // 第 5 档「远期自选」通栏条，避免 2 列孤项与底栏遮挡
            let farOpt = horizons[4]
            let isFarSelected = !useHookProposalDate && selectedHorizonIndex == 4
            Button {
                HapticsEngine.shared.playPlungeDetent(step: 4)
                useHookProposalDate = false
                selectedHorizonIndex = 4
                showCustomDatePicker = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "calendar")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isFarSelected ? palette.amber : palette.inkSecondary)
                    Text(farOpt.title)
                        .font(EchoTypography.presentBody(14).weight(.semibold))
                        .foregroundStyle(isFarSelected ? palette.amber : palette.inkPresent)
                    Text("· \(farOpt.subtitle)（90天 / 1年 / 纪念日）")
                        .font(EchoTypography.caption(12))
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Image(systemName: isFarSelected ? "checkmark.circle.fill" : "chevron.right")
                        .font(.system(size: isFarSelected ? 16 : 12, weight: .semibold))
                        .foregroundStyle(isFarSelected ? palette.amber : palette.inkSecondary.opacity(0.65))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .echoPaperCard(palette: palette, cornerRadius: 16, accentBorder: isFarSelected)
            }
            .buttonStyle(.plain)
        }
    }

    private var effectiveStatementText: String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return photoRelativePath != nil ? "留下一张此刻底片" : ""
    }

    private var headerBar: some View {
        HStack {
            Button("取消") {
                cleanupUnusedMediaIfCancelled()
                dismiss()
            }
            .font(EchoTypography.caption(15))
            .foregroundStyle(palette.inkSecondary)

            Spacer()

            Text("写给未来")
                .font(EchoTypography.presentBody(15).weight(.semibold))
                .foregroundStyle(palette.inkPresent)

            Spacer()

            if editorFocused {
                Button("完成输入") { editorFocused = false }
                    .font(EchoTypography.caption(14).weight(.semibold))
                    .foregroundStyle(palette.amber)
            } else {
                Button("暂不设提醒") {
                    Task {
                        _ = await model.saveMomentOnly(text: effectiveStatementText, source: "ios_moment", envelope24: envelope24)
                        dismiss()
                    }
                }
                .font(EchoTypography.caption(14))
                .foregroundStyle(palette.inkSecondary)
                .disabled(effectiveStatementText.isEmpty)
            }
        }
    }

    private func commitSelectedHorizon() {
        guard !effectiveStatementText.isEmpty else { return }
        if useHookProposalDate, let prop = hookProposal {
            Task {
                await commitSeal(
                    date: prop.returnDate,
                    kind: selectedKind,
                    isOvernight: prop.isOvernightSuggestion,
                    estimatedDays: prop.estimatedDays,
                    topic: resolvedFinalTopic(fallback: prop.suggestedTopic)
                )
            }
            return
        }
        let opt = horizons[selectedHorizonIndex]
        let target = opt.computeDate(Date())
        Task {
            await commitSeal(
                date: target,
                kind: selectedKind,
                isOvernight: opt.isOvernight,
                estimatedDays: opt.estimatedDays,
                topic: resolvedFinalTopic(fallback: hookProposal?.suggestedTopic)
            )
        }
    }

    private func cleanupUnusedMediaIfCancelled() {
        if let p = photoRelativePath, let url = model.resolveMediaURL(relativePath: p) {
            try? FileManager.default.removeItem(at: url)
        }
        if let a = audioRelativePath, let url = model.resolveMediaURL(relativePath: a) {
            try? FileManager.default.removeItem(at: url)
        }
    }

    private var farFutureSheet: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("选择远期归来日")
                .font(EchoTypography.presentHero(20))
                .foregroundStyle(palette.inkPresent)
            Text("一旦封存，无论多远都会按时回来。")
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkSecondary)

            DatePicker("归来日", selection: $customFarDate, in: Date()..., displayedComponents: .date)
                .datePickerStyle(.graphical)
                .tint(palette.amber)

            Button {
                showCustomDatePicker = false
            } label: {
                Text("确认日期 · \(Self.mdLabel(customFarDate))")
                    .font(EchoTypography.presentBody(16).weight(.semibold))
                    .foregroundStyle(palette.ctaInk)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                    .background(palette.ctaFill, in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(24)
        .background(palette.canvas)
    }

    private func refreshHook(for input: String) {
        hookTask?.cancel()
        if let fast = model.fastHookProposal(for: input) {
            hookProposal = fast
            selectedKind = fast.kind
            useHookProposalDate = true
        } else {
            hookProposal = nil
            useHookProposalDate = false
        }

        let captured = input
        hookTask = Task {
            try? await Task.sleep(nanoseconds: 550_000_000)
            guard !Task.isCancelled, captured == text else { return }
            if let enhanced = await model.enhancedHookProposal(for: captured) {
                guard !Task.isCancelled, captured == text else { return }
                withAnimation(EchoMotion.micro) {
                    hookProposal = enhanced
                    selectedKind = enhanced.kind
                    useHookProposalDate = true
                }
            }
        }
    }

    private func resolvedFinalTopic(fallback: String? = nil) -> String? {
        let userTyped = customTopic.trimmingCharacters(in: .whitespacesAndNewlines)
        return userTyped.isEmpty ? fallback : userTyped
    }

    private func commitSeal(
        date: Date,
        kind: EchoKind,
        isOvernight: Bool,
        estimatedDays: Double?,
        topic: String?
    ) async {
        _ = await model.sealEcho(
            text: effectiveStatementText,
            kind: kind,
            trigger: .onDate(date),
            topic: topic,
            confidence: selectedConfidence,
            stakeText: stakeText,
            isOvernight: isOvernight,
            estimatedDays: estimatedDays,
            previousEchoId: previousEchoId,
            envelope24: envelope24,
            palette3: palette3,
            photoRelativePath: photoRelativePath,
            audioRelativePath: audioRelativePath,
            source: "ios_plunge"
        )
        onSealed()
        dismiss()
    }

    private static func mdLabel(_ date: Date) -> String {
        let cal = Calendar.current
        return "\(cal.component(.month, from: date))月\(cal.component(.day, from: date))日"
    }
}
