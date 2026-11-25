import EchoCore
import SwiftUI

/// 「声纹 2.0」参数化同心弧 Canvas（支持呼吸微动、录音实时振幅响应与四态铸造定形）
public struct AcousticGlyphView: View {
    public let text: String
    public let kind: EchoKind
    public let envelope24: [Float]?
    public let judgment: EchoJudgment?
    public let tint: Color
    public let size: CGFloat
    public let liveAmplitude: CGFloat
    public let isBreathing: Bool

    @State private var breathePhase: Bool = false

    public init(
        text: String,
        kind: EchoKind,
        envelope24: [Float]? = nil,
        judgment: EchoJudgment? = nil,
        tint: Color,
        size: CGFloat = 52,
        liveAmplitude: CGFloat = 0,
        isBreathing: Bool = false
    ) {
        self.text = text
        self.kind = kind
        self.envelope24 = envelope24
        self.judgment = judgment
        self.tint = tint
        self.size = size
        self.liveAmplitude = liveAmplitude
        self.isBreathing = isBreathing
    }

    public var body: some View {
        let sig = AcousticGlyphGeometry.signature(
            text: text,
            kind: kind,
            envelope24: envelope24,
            judgment: judgment
        )

        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let maxR = min(canvasSize.width, canvasSize.height) * 0.46
            let pulseScale = 1.0 + (liveAmplitude * 0.14) + (isBreathing && breathePhase ? 0.035 : 0.0)

            for arc in sig.arcs {
                let r = maxR * arc.radiusRatio * pulseScale
                var path = Path()
                path.addArc(
                    center: center,
                    radius: r,
                    startAngle: .degrees(arc.startDegrees),
                    endAngle: .degrees(arc.startDegrees + arc.sweepDegrees),
                    clockwise: false
                )

                let style = arc.isDashed
                    ? StrokeStyle(lineWidth: arc.strokeWeight, lineCap: .round, dash: [3.5, 4.5])
                    : StrokeStyle(lineWidth: arc.strokeWeight, lineCap: .round)

                context.stroke(path, with: .color(tint.opacity(arc.opacity)), style: style)
            }

            if sig.showsDiamondFrame {
                let d = maxR * 0.96
                var diamond = Path()
                diamond.move(to: CGPoint(x: center.x, y: center.y - d))
                diamond.addLine(to: CGPoint(x: center.x + d, y: center.y))
                diamond.addLine(to: CGPoint(x: center.x, y: center.y + d))
                diamond.addLine(to: CGPoint(x: center.x - d, y: center.y))
                diamond.closeSubpath()
                context.stroke(
                    diamond,
                    with: .color(tint.opacity(0.55)),
                    style: StrokeStyle(lineWidth: 1.0, lineJoin: .round)
                )
            }
        }
        .frame(width: size, height: size)
        .onAppear {
            guard isBreathing else { return }
            withAnimation(.easeInOut(duration: 2.8).repeatForever(autoreverses: true)) {
                breathePhase = true
            }
        }
    }
}
