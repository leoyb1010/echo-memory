import EchoCore
import SwiftUI

/// 封缄预告卡（零原话泄露、零他人隐私、独立黑胶封面气质）
public struct TeaserSealCardView: View {
    public let data: TeaserSealCardData
    public let palette: EchoPalette

    public init(data: TeaserSealCardData, palette: EchoPalette) {
        self.data = data
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            HStack {
                Text("ECHO · 封缄预告")
                    .font(EchoTypography.monoScale(11))
                    .tracking(1.4)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Text(data.serialCode)
                    .font(EchoTypography.monoScale(12))
                    .foregroundStyle(palette.amber)
            }

            HStack {
                Spacer()
                AcousticGlyphView(
                    text: data.safeTopic + data.serialCode,
                    kind: data.kind,
                    tint: palette.inkPresent,
                    size: 112
                )
                Spacer()
            }
            .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 8) {
                Text("关于「\(data.safeTopic)」")
                    .font(EchoTypography.pastBody(20))
                    .foregroundStyle(palette.inkPast)
                HStack(spacing: 10) {
                    Text("\(data.revealDateLabel) 揭晓")
                        .font(EchoTypography.monoScale(12))
                        .foregroundStyle(palette.amber)
                    if data.hasStake {
                        Text("· 内含一注")
                            .font(EchoTypography.caption(12))
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
        }
        .padding(28)
        .frame(width: 320)
        .background(palette.canvas)
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

/// 周日版本卡（纯文字默认脱敏，支持「新增 / 修复 / 废弃 / 改判」四栏）
public struct WeeklyVersionCardView: View {
    public let data: WeeklyVersionCardData
    public let palette: EchoPalette

    public init(data: WeeklyVersionCardData, palette: EchoPalette) {
        self.data = data
        self.palette = palette
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Text(data.versionTag)
                    .font(EchoTypography.monoGauge(20))
                    .foregroundStyle(palette.inkPresent)
                Spacer()
                Text("ECHO CHANGELOG")
                    .font(EchoTypography.monoScale(10))
                    .tracking(1.2)
                    .foregroundStyle(palette.inkSecondary)
            }

            Divider().overlay(palette.hairline)

            section(label: "新增", items: data.added, accent: false)
            section(label: "修复", items: data.fixed, accent: false)
            section(label: "废弃", items: data.dropped, accent: false)
            section(label: "改判", items: data.reconsidered, accent: true)
        }
        .padding(26)
        .frame(maxWidth: 380, alignment: .leading)
        .background(palette.canvas)
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(palette.hairline, lineWidth: 0.8)
        )
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    @ViewBuilder
    private func section(label: String, items: [String], accent: Bool) -> some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(label)
                    .font(EchoTypography.monoScale(11))
                    .foregroundStyle(accent ? palette.amber : palette.inkSecondary)
                ForEach(items, id: \.self) { line in
                    Text("· \(line)")
                        .font(EchoTypography.pastBody(15))
                        .foregroundStyle(palette.inkPast)
                        .lineSpacing(4)
                }
            }
        }
    }
}
