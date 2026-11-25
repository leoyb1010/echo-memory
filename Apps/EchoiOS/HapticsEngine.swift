import CoreHaptics
import Foundation
import UIKit

/// CoreHaptics 物理触感签名引擎（P1-01 修复：惰性单例引擎 + 严防重复同步创建，保住 120fps）
@MainActor
final class HapticsEngine {
    static let shared = HapticsEngine()

    private var engine: CHHapticEngine?
    private let supportsHaptics: Bool

    private init() {
        self.supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
        prepareEngineIfNeeded()
    }

    private func prepareEngineIfNeeded() {
        guard supportsHaptics, engine == nil else { return }
        do {
            let eng = try CHHapticEngine()
            eng.playsHapticsOnly = true
            eng.isAutoShutdownEnabled = true
            eng.stoppedHandler = { [weak self] _ in
                Task { @MainActor in self?.engine = nil }
            }
            eng.resetHandler = { [weak self] in
                Task { @MainActor in
                    guard let self else { return }
                    do {
                        try self.engine?.start()
                    } catch {
                        self.engine = nil
                    }
                }
            }
            try eng.start()
            self.engine = eng
        } catch {
            self.engine = nil
        }
    }

    func playPlungeDetent(step: Int) {
        let clamped = max(0, min(4, step))
        let intensity = Float(0.35 + Double(clamped) * 0.11)
        let sharpness = Float(0.85 - Double(clamped) * 0.15)
        playTransient(intensity: intensity, sharpness: sharpness)
    }

    func playWaterSink() {
        guard supportsHaptics else {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            return
        }
        prepareEngineIfNeeded()
        guard let engine else { return }

        let hit = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: 0.62),
                .init(parameterID: .hapticSharpness, value: 0.30)
            ],
            relativeTime: 0
        )
        let tail = CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                .init(parameterID: .hapticIntensity, value: 0.34),
                .init(parameterID: .hapticSharpness, value: 0.22)
            ],
            relativeTime: 0.03,
            duration: 0.28
        )
        let fade = CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [
                .init(relativeTime: 0.03, value: 1.0),
                .init(relativeTime: 0.31, value: 0.0)
            ],
            relativeTime: 0
        )
        playPattern(events: [hit, tail], curves: [fade], on: engine)
    }

    func playPeekDoubleKnock() {
        guard supportsHaptics else {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }
        prepareEngineIfNeeded()
        guard let engine else { return }

        let tap1 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: 0.38),
                .init(parameterID: .hapticSharpness, value: 0.72)
            ],
            relativeTime: 0
        )
        let tap2 = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: 0.26),
                .init(parameterID: .hapticSharpness, value: 0.64)
            ],
            relativeTime: 0.095
        )
        playPattern(events: [tap1, tap2], curves: [], on: engine)
    }

    /// 全产品唯一签名触感：拂霜澄澈瞬间的三连衰减回声（0ms / 140ms / 360ms）
    func playEchoUnsealTriad() {
        guard supportsHaptics else {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            return
        }
        prepareEngineIfNeeded()
        guard let engine else { return }

        let hits: [(TimeInterval, Float, Float)] = [
            (0.00, 0.92, 0.55),
            (0.14, 0.50, 0.42),
            (0.36, 0.22, 0.30)
        ]
        let events = hits.map { t, intensity, sharpness in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    .init(parameterID: .hapticIntensity, value: intensity),
                    .init(parameterID: .hapticSharpness, value: sharpness)
                ],
                relativeTime: t
            )
        }
        playPattern(events: events, curves: [], on: engine)
    }

    func playFrostGrainTick() {
        playTransient(intensity: 0.14, sharpness: 0.76)
    }

    func playJudgmentStamp() {
        playTransient(intensity: 0.88, sharpness: 0.85)
    }

    private func playTransient(intensity: Float, sharpness: Float) {
        guard supportsHaptics else {
            UIImpactFeedbackGenerator(style: intensity > 0.65 ? .heavy : .light).impactOccurred()
            return
        }
        prepareEngineIfNeeded()
        guard let engine else { return }
        let event = CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                .init(parameterID: .hapticIntensity, value: intensity),
                .init(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: 0
        )
        playPattern(events: [event], curves: [], on: engine)
    }

    private func playPattern(events: [CHHapticEvent], curves: [CHHapticParameterCurve], on engine: CHHapticEngine) {
        do {
            try engine.start()
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
        } catch {
            self.engine = nil
        }
    }
}
