import Foundation

/// 开封前赌一把：封存时用 1-99 的下注把握度押「这句话会成立」，开封后按 Brier 分数结算校准度
public struct EchoWager: Codable, Sendable, Equatable {
    public let echoId: UUID
    /// 押「成立」的把握度，0.01...0.99
    public let probability: Double

    public init(echoId: UUID, probability: Double) {
        self.echoId = echoId
        self.probability = min(0.99, max(0.01, probability))
    }
}

public struct WagerSettlement: Sendable, Equatable {
    public let brier: Double
    public let verdict: String
    public let coins: Int
}

public enum EchoWagerEngine {
    /// 只结算「成立 / 不成立」；证据不足与世界变了不计入赌局，返回 nil
    public static func settle(_ wager: EchoWager, judgment: EchoJudgment) -> WagerSettlement? {
        let outcome: Double
        switch judgment {
        case .hit: outcome = 1
        case .miss: outcome = 0
        case .insufficient, .worldChanged: return nil
        }
        let brier = (wager.probability - outcome) * (wager.probability - outcome)
        let verdict: String
        switch brier {
        case ..<0.05: verdict = "神准"
        case ..<0.16: verdict = "靠谱"
        case ..<0.36: verdict = "有偏差"
        default: verdict = "大翻车"
        }
        let coins = Int(((1 - brier) * 10).rounded()) - 5
        return WagerSettlement(brier: brier, verdict: verdict, coins: coins)
    }

    /// 多次赌局的平均 Brier（越低越准）；样本少于 3 返回 nil，避免空壳统计
    public static func averageBrier(_ settlements: [WagerSettlement]) -> Double? {
        guard settlements.count >= 3 else { return nil }
        return settlements.map(\.brier).reduce(0, +) / Double(settlements.count)
    }
}
