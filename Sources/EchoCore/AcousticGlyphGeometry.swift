import CryptoKit
import Foundation

public struct AcousticArcSpec: Sendable, Equatable {
    public let radiusRatio: Double     // 0.25 ... 0.95
    public let startDegrees: Double
    public let sweepDegrees: Double
    public let strokeWeight: Double
    public let opacity: Double
    public let isDashed: Bool
}

public struct AcousticGlyphSignature: Sendable, Equatable {
    public let arcs: [AcousticArcSpec]
    public let showsDiamondFrame: Bool
    public let isClosedRing: Bool
}

/// 声纹 2.0 确定性几何生成器（同一句话或同一段音量包络永远生成独一无二的同心弧徽章）
public enum AcousticGlyphGeometry {

    public static func signature(
        text: String,
        kind: EchoKind,
        envelope24: [Float]? = nil,
        judgment: EchoJudgment? = nil
    ) -> AcousticGlyphSignature {
        let digest = Array(SHA256.hash(data: Data(text.utf8)))
        let baseAngle = tiltAngle(for: kind)

        var arcs: [AcousticArcSpec] = []
        let ringCount = 4

        for idx in 0..<ringCount {
            let b0 = Double(digest[idx * 2]) / 255.0
            let b1 = Double(digest[idx * 2 + 1]) / 255.0

            let amp: Double
            if let env = envelope24, !env.isEmpty {
                let sliceStart = (idx * env.count) / ringCount
                let sliceEnd = max(sliceStart + 1, ((idx + 1) * env.count) / ringCount)
                let avg = env[sliceStart..<min(env.count, sliceEnd)].reduce(0, +) / Float(max(1, sliceEnd - sliceStart))
                amp = Double(min(1, max(0.15, avg)))
            } else {
                amp = 0.35 + b0 * 0.65
            }

            let radius = 0.26 + Double(idx) * 0.21 + (b1 - 0.5) * 0.04
            let sweep: Double
            let isDashed: Bool
            switch judgment {
            case .hit:
                sweep = 360.0
                isDashed = false
            case .miss:
                sweep = 170.0 + amp * 95.0
                isDashed = false
            case .insufficient:
                sweep = 300.0
                isDashed = true
            case .worldChanged:
                sweep = 260.0
                isDashed = false
            case nil:
                sweep = 210.0 + amp * 110.0
                isDashed = false
            }

            let start = baseAngle + Double(idx) * 28.0 + (b0 - 0.5) * 30.0
            arcs.append(AcousticArcSpec(
                radiusRatio: radius,
                startDegrees: start,
                sweepDegrees: sweep,
                strokeWeight: 1.15 + amp * 0.9,
                opacity: 0.42 + Double(ringCount - idx) * 0.14,
                isDashed: isDashed
            ))
        }

        return AcousticGlyphSignature(
            arcs: arcs,
            showsDiamondFrame: judgment == .worldChanged,
            isClosedRing: judgment == .hit
        )
    }

    private static func tiltAngle(for kind: EchoKind) -> Double {
        switch kind {
        case .prediction: return -90
        case .estimate: return -45
        case .commitment: return 0
        case .worry: return 90
        case .decision: return 45
        case .question: return 135
        case .note: return 180
        }
    }
}
