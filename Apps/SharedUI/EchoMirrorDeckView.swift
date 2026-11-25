import EchoCore
import SwiftUI

/// 「我的习惯」规律卡（通俗直观、保持高级仪表面板质感，样本未达标不显空壳）
public struct EchoMirrorDeckView: View {
    public let snapshot: EchoMirrorSnapshot
    public let palette: EchoPalette

    public init(snapshot: EchoMirrorSnapshot, palette: EchoPalette) {
        self.snapshot = snapshot
        self.palette = palette
    }

    public var hasAnyUnlockedCard: Bool {
        snapshot.estimateScale != nil
            || snapshot.calibration != nil
            || snapshot.worryDissolve != nil
            || snapshot.mindFlipCount != nil
    }

    public var body: some View {
        if hasAnyUnlockedCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("我的习惯")
                        .font(EchoTypography.caption(12).weight(.medium))
                        .tracking(1.2)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text("仅自己可见")
                        .font(EchoTypography.monoScale(10))
                        .foregroundStyle(palette.inkSecondary.opacity(0.75))
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        if let est = snapshot.estimateScale {
                            estimateScaleCard(est)
                        }
                        if let worry = snapshot.worryDissolve {
                            worryDissolveCard(worry)
                        }
                        if let calib = snapshot.calibration {
                            calibrationCard(calib)
                        }
                        if let flips = snapshot.mindFlipCount {
                            mindFlipCard(flips)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func estimateScaleCard(_ card: EstimateScaleCard) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("估时习惯")
                    .font(EchoTypography.presentTitle(16))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Text(String(format: "×%.1f", card.medianMultiplier))
                    .font(EchoTypography.monoGauge(24))
                    .foregroundStyle(palette.amber)
            }
            Text(card.subtitle)
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkSecondary)

            GeometryReader { geo in
                let clamped = min(3.5, max(0.5, card.medianMultiplier))
                let ratio = (clamped - 0.5) / 3.0
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<19, id: \.self) { idx in
                            Rectangle()
                                .fill(palette.inkSecondary.opacity(idx % 6 == 0 ? 0.5 : 0.2))
                                .frame(width: 1, height: idx % 6 == 0 ? 10 : 5)
                            if idx < 18 { Spacer() }
                        }
                    }
                    Circle()
                        .fill(palette.amber)
                        .frame(width: 10, height: 10)
                        .offset(x: max(0, geo.size.width * ratio - 5))
                }
            }
            .frame(height: 14)
            .padding(.top, 4)

            Text("基于 \(card.sampleCount) 条已完成的估时")
                .font(EchoTypography.monoScale(10))
                .foregroundStyle(palette.inkSecondary.opacity(0.75))
        }
        .padding(20)
        .frame(width: 268, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 22)
    }

    private func worryDissolveCard(_ card: WorryDissolveCard) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("担心落空率")
                    .font(EchoTypography.presentTitle(16))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Text("\(card.unhappenedCount)/\(card.totalWorries)")
                    .font(EchoTypography.monoGauge(22))
                    .foregroundStyle(palette.inkPresent)
            }
            Text(card.subtitle)
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkSecondary)

            let pct = card.totalWorries > 0 ? Int(Double(card.unhappenedCount) / Double(card.totalWorries) * 100) : 0
            Text("\(pct)% 的担心最终没有发生")
                .font(EchoTypography.monoScale(11))
                .foregroundStyle(palette.inkSecondary.opacity(0.75))
                .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 256, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 22)
    }

    private func calibrationCard(_ points: [CalibrationTierPoint]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("判断准度")
                .font(EchoTypography.presentTitle(16))
                .foregroundStyle(palette.inkPresent)

            VStack(spacing: 8) {
                ForEach(points, id: \.tier) { pt in
                    HStack {
                        Text(pt.tier.rawValue)
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 56, alignment: .leading)
                        GeometryReader { g in
                            ZStack(alignment: .leading) {
                                Capsule().fill(palette.hairline).frame(height: 5)
                                Capsule()
                                    .fill(pt.tier == .high ? palette.amber : palette.inkPresent.opacity(0.7))
                                    .frame(width: g.size.width * pt.hitRate, height: 5)
                            }
                        }
                        .frame(height: 6)
                        Text("\(Int(pt.hitRate * 100))%")
                            .font(EchoTypography.monoScale(11))
                            .foregroundStyle(palette.inkPresent)
                            .frame(width: 34, alignment: .trailing)
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 268, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 22)
    }

    private func mindFlipCard(_ flips: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("想法转变")
                    .font(EchoTypography.presentTitle(16))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Text("\(flips)")
                    .font(EchoTypography.monoGauge(24))
                    .foregroundStyle(palette.amber)
            }
            Text("今年主动更新过的 \(flips) 个旧想法")
                .font(EchoTypography.caption(13))
                .foregroundStyle(palette.inkSecondary)
            Text("愿意推翻旧判断，说明你在成长")
                .font(EchoTypography.caption(11))
                .foregroundStyle(palette.inkSecondary.opacity(0.75))
                .padding(.top, 6)
        }
        .padding(20)
        .frame(width: 240, alignment: .leading)
        .echoPaperCard(palette: palette, cornerRadius: 22)
    }
}
