import Foundation

public struct EstimateScaleCard: Sendable, Equatable {
    public let sampleCount: Int
    public let medianMultiplier: Double
    public let subtitle: String
}

public struct CalibrationTierPoint: Sendable, Equatable {
    public let tier: ConfidenceTier
    public let total: Int
    public let hitRate: Double
}

public struct WorryDissolveCard: Sendable, Equatable {
    public let totalWorries: Int
    public let unhappenedCount: Int
    public let subtitle: String
}

public struct EchoMirrorSnapshot: Sendable, Equatable {
    public let estimateScale: EstimateScaleCard?     // 满 5 声估时才解锁显示
    public let calibration: [CalibrationTierPoint]?  // 满 8 声带把握度才解锁显示
    public let worryDissolve: WorryDissolveCard?     // 满 5 声担心才解锁显示
    public let mindFlipCount: Int?                   // 满 3 次改口才解锁显示

    public init(
        estimateScale: EstimateScaleCard? = nil,
        calibration: [CalibrationTierPoint]? = nil,
        worryDissolve: WorryDissolveCard? = nil,
        mindFlipCount: Int? = nil
    ) {
        self.estimateScale = estimateScale
        self.calibration = calibration
        self.worryDissolve = worryDissolve
        self.mindFlipCount = mindFlipCount
    }
}

/// 「回声镜」四卡计算器（严格执行样本未达标不展示空壳原则，且自动剔除引导 Demo 与提前开封项）
public struct EchoMirrorCalculator: Sendable {
    public init() {}

    public func compute(from state: EchoLedgerState) -> EchoMirrorSnapshot {
        let validEchoes = state.echoes.values.filter {
            !$0.isOnboardingDemo && !$0.openedEarly && $0.latestJudgment != nil
        }

        // 1. 估时刻度（门槛 >= 5）
        let ratios: [Double] = validEchoes.compactMap { echo in
            guard echo.kind == .estimate,
                  let est = echo.estimatedDays, est > 0,
                  let latest = echo.latestJudgment,
                  latest.judgment != .worldChanged,
                  let actual = latest.actualDurationDays, actual > 0 else {
                return nil
            }
            return actual / est
        }.sorted()

        let estimateCard: EstimateScaleCard?
        if ratios.count >= 5 {
            let mid = ratios.count / 2
            let median = ratios.count.isMultiple(of: 2)
                ? (ratios[mid - 1] + ratios[mid]) / 2.0
                : ratios[mid]
            let rounded = (median * 10).rounded() / 10
            estimateCard = EstimateScaleCard(
                sampleCount: ratios.count,
                medianMultiplier: rounded,
                subtitle: String(format: "你说的 1 天，实际约 %.1f 天", rounded)
            )
        } else {
            estimateCard = nil
        }

        // 2. 直觉校准（门槛 >= 8，且剔除“世界变了”与“证据不足”）
        let calibrated = validEchoes.filter { echo in
            guard echo.confidence != nil, let j = echo.latestJudgment?.judgment else { return false }
            return j == .hit || j == .miss
        }
        let calibrationPoints: [CalibrationTierPoint]?
        if calibrated.count >= 8 {
            calibrationPoints = ConfidenceTier.allCases.map { tier in
                let bucket = calibrated.filter { $0.confidence == tier }
                let hits = bucket.filter { $0.latestJudgment?.judgment == .hit }.count
                let rate = bucket.isEmpty ? 0 : Double(hits) / Double(bucket.count)
                return CalibrationTierPoint(tier: tier, total: bucket.count, hitRate: rate)
            }
        } else {
            calibrationPoints = nil
        }

        // 3. 担忧消散（门槛 >= 5；担心“不成立”代表担心的坏事没发生！）
        let worries = validEchoes.filter { echo in
            guard echo.kind == .worry, let j = echo.latestJudgment?.judgment else { return false }
            return j == .hit || j == .miss
        }
        let worryCard: WorryDissolveCard?
        if worries.count >= 5 {
            let unhappened = worries.filter { $0.latestJudgment?.judgment == .miss }.count
            worryCard = WorryDissolveCard(
                totalWorries: worries.count,
                unhappenedCount: unhappened,
                subtitle: "存下 \(worries.count) 个担心，\(unhappened) 个未发生"
            )
        } else {
            worryCard = nil
        }

        // 4. 改口录（门槛 >= 3）
        let flipCount = state.confirmedStanceFlips.count >= 3 ? state.confirmedStanceFlips.count : nil

        return EchoMirrorSnapshot(
            estimateScale: estimateCard,
            calibration: calibrationPoints,
            worryDissolve: worryCard,
            mindFlipCount: flipCount
        )
    }
}
