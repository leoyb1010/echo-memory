import Foundation

public struct EchoMilestone: Sendable, Equatable {
    public let echoId: UUID
    public let days: Int
    public let label: String
    public let date: Date
}

/// 回声满月：整百天、一周年等惊喜日期（只给标题级提示，绝不携带原话）
public enum EchoMilestoneFinder {
    private static let marks: [(days: Int, label: String)] = [
        (100, "满 100 天"), (200, "满 200 天"), (365, "满一周年"), (500, "满 500 天"), (730, "满两周年"), (1000, "满 1000 天")
    ]

    /// 在 [now, now+windowDays] 内到达里程碑的已定形回声
    public static func upcoming(
        in state: EchoLedgerState,
        now: Date = Date(),
        windowDays: Int = 7,
        calendar: Calendar = .current
    ) -> [EchoMilestone] {
        let start = calendar.startOfDay(for: now)
        guard let end = calendar.date(byAdding: .day, value: windowDays + 1, to: start) else { return [] }
        var result: [EchoMilestone] = []
        for echo in state.echoes.values where !echo.isOnboardingDemo && echo.latestJudgment != nil {
            let created = calendar.startOfDay(for: echo.createdAt)
            for mark in marks {
                guard let date = calendar.date(byAdding: .day, value: mark.days, to: created) else { continue }
                if date >= start && date < end {
                    result.append(EchoMilestone(echoId: echo.id, days: mark.days, label: mark.label, date: date))
                }
            }
        }
        return result.sorted { $0.date < $1.date }
    }
}
