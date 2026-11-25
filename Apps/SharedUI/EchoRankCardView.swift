import EchoCore
import SwiftUI

/// 回声战绩卡：等级称号、经验条、连击与徽章（样本为空时不显示空壳）
public struct EchoRankCardView: View {
    public let snapshot: EchoRankSnapshot
    public let palette: EchoPalette

    public init(snapshot: EchoRankSnapshot, palette: EchoPalette) {
        self.snapshot = snapshot
        self.palette = palette
    }

    private var progress: Double {
        guard snapshot.nextLevelXP > 0 else { return 1 }
        return min(1, Double(snapshot.xp) / Double(snapshot.nextLevelXP))
    }

    public var body: some View {
        if snapshot.xp > 0 || !snapshot.badges.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    Text(snapshot.title)
                        .font(EchoTypography.presentTitle(18))
                        .foregroundStyle(palette.inkPresent)
                    Text("Lv.\(snapshot.level)")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.amber)
                    Spacer()
                    Text("\(snapshot.xp) / \(snapshot.nextLevelXP)")
                        .font(EchoTypography.monoScale(11))
                        .foregroundStyle(palette.inkSecondary)
                }

                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.hairline).frame(height: 5)
                        Capsule().fill(palette.amber).frame(width: geo.size.width * progress, height: 5)
                    }
                }
                .frame(height: 6)

                HStack(spacing: 16) {
                    Label("连中 \(snapshot.hitStreak)", systemImage: "scope")
                    Label("连续 \(snapshot.dayStreak) 天", systemImage: "flame")
                }
                .font(EchoTypography.caption(12))
                .foregroundStyle(palette.inkSecondary)

                if !snapshot.badges.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(snapshot.badges, id: \.self) { badge in
                                Text(badge.rawValue)
                                    .font(EchoTypography.caption(11).weight(.medium))
                                    .foregroundStyle(palette.inkPresent)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(palette.hairline, in: Capsule())
                                    .accessibilityHint(badge.blurb)
                            }
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .echoPaperCard(palette: palette, cornerRadius: 22)
        }
    }
}
