import Foundation

public enum EchoBadge: String, Sendable, CaseIterable, Codable {
    case firstBlood = "初开封"
    case streak3 = "三连击"
    case streak7 = "七日不断"
    case worryBuster = "担心粉碎机"
    case honestRevisor = "敢改口"
    case deepSeal = "深水沉封"
    case collector = "回声收藏家"

    public var blurb: String {
        switch self {
        case .firstBlood: return "第一次亲手擦开自己的话"
        case .streak3: return "连续 3 天有回声被你打开"
        case .streak7: return "连续 7 天有回声被你打开"
        case .worryBuster: return "5 个担心最终没有发生"
        case .honestRevisor: return "主动推翻过 3 个旧想法"
        case .deepSeal: return "封存过 30 天以上的长线回声"
        case .collector: return "累计封存 20 条回声"
        }
    }
}

public struct EchoRankSnapshot: Sendable, Equatable {
    public let title: String
    public let level: Int
    public let xp: Int
    public let nextLevelXP: Int
    public let hitStreak: Int
    public let dayStreak: Int
    public let badges: [EchoBadge]
}

/// 回声战绩：把已定形的回声变成可玩的成长系统（纯函数，只读账本，不写入任何事件）
public struct EchoRankCalculator: Sendable {
    public init() {}

    private static let levelTitles = ["新手听众", "回声学徒", "时间信使", "预感猎手", "校准师", "预言家", "时间领主"]
    private static let levelThresholds = [0, 3, 8, 16, 30, 55, 90]

    public func compute(from state: EchoLedgerState, now: Date = Date(), calendar: Calendar = .current) -> EchoRankSnapshot {
        let real = state.echoes.values.filter { !$0.isOnboardingDemo }
        let judged = real.filter { $0.latestJudgment != nil }.sorted {
            ($0.latestJudgment?.judgedAt ?? .distantPast) < ($1.latestJudgment?.judgedAt ?? .distantPast)
        }

        var xp = 0
        for echo in judged {
            xp += 2
            if echo.latestJudgment?.judgment == .hit { xp += 1 }
            if echo.latestJudgment?.reflection?.isEmpty == false { xp += 1 }
            if echo.openedEarly { xp -= 1 }
        }
        xp += real.count / 2
        xp = max(0, xp)

        var level = 0
        for (idx, threshold) in Self.levelThresholds.enumerated() where xp >= threshold { level = idx }
        let nextXP = level + 1 < Self.levelThresholds.count ? Self.levelThresholds[level + 1] : Self.levelThresholds[level]

        var hitStreak = 0
        for echo in judged.reversed() {
            guard let j = echo.latestJudgment?.judgment else { continue }
            if j == .hit { hitStreak += 1 } else if j == .miss { break }
        }

        let dayStreak = Self.consecutiveDays(judged.compactMap { $0.latestJudgment?.judgedAt }, endingAt: now, calendar: calendar)

        var badges: [EchoBadge] = []
        if !judged.isEmpty { badges.append(.firstBlood) }
        if dayStreak >= 3 { badges.append(.streak3) }
        if dayStreak >= 7 { badges.append(.streak7) }
        let beatenWorries = judged.filter { $0.kind == .worry && $0.latestJudgment?.judgment == .miss }.count
        if beatenWorries >= 5 { badges.append(.worryBuster) }
        if state.confirmedStanceFlips.count >= 3 { badges.append(.honestRevisor) }
        let deep = real.contains { echo in
            guard case let .onDate(d) = echo.trigger else { return false }
            return d.timeIntervalSince(echo.createdAt) >= 30 * 86400
        }
        if deep { badges.append(.deepSeal) }
        if real.count >= 20 { badges.append(.collector) }

        return EchoRankSnapshot(
            title: Self.levelTitles[level], level: level + 1, xp: xp, nextLevelXP: nextXP,
            hitStreak: hitStreak, dayStreak: dayStreak, badges: badges
        )
    }

    /// 以 now 所在日（或昨天）结尾的连续有记录天数
    static func consecutiveDays(_ dates: [Date], endingAt now: Date, calendar: Calendar) -> Int {
        let days = Set(dates.map { calendar.startOfDay(for: $0) })
        guard !days.isEmpty else { return 0 }
        var cursor = calendar.startOfDay(for: now)
        if !days.contains(cursor) {
            guard let yesterday = calendar.date(byAdding: .day, value: -1, to: cursor), days.contains(yesterday) else { return 0 }
            cursor = yesterday
        }
        var count = 0
        while days.contains(cursor) {
            count += 1
            guard let prev = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prev
        }
        return count
    }
}
