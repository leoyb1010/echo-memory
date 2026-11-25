import Foundation
import Testing
@testable import EchoCore

@Suite("Echo 趣味玩法与端点安全")
struct EchoPlayTests {

    private func judgedLedger(count: Int, judgment: EchoJudgment = .hit, start: Date, kind: EchoKind = .prediction, dayStep: Int = 1) -> EchoLedgerState {
        var ledger = EchoLedgerState()
        for i in 0..<count {
            let m = UUID(), e = UUID()
            let t = start.addingTimeInterval(Double(i * dayStep) * 86400)
            ledger.apply([
                EchoEventEnvelope(deviceId: "d", localSeq: i * 3 + 1, timestamp: t, payload: .momentCreated(momentId: m, rawText: "r\(i)", source: "t", palette3: nil, envelope24: nil)),
                EchoEventEnvelope(deviceId: "d", localSeq: i * 3 + 2, timestamp: t, payload: .echoSealed(echoId: e, momentId: m, kind: kind, trigger: .onDate(t), topic: "t\(i)", confidence: nil, stakeText: nil, isOvernight: false, isOnboardingDemo: false, estimatedDays: nil)),
                EchoEventEnvelope(deviceId: "d", localSeq: i * 3 + 3, timestamp: t.addingTimeInterval(60), payload: .echoJudged(echoId: e, judgment: judgment, reflection: nil, actualDurationDays: nil))
            ])
        }
        return ledger
    }

    @Test("端点安全：HTTPS 放行，公网明文 HTTP 拒绝，本机与 .local 调试放行")
    func endpointSecurity() {
        #expect(EndpointSecurity.isAllowed("https://api.example.com/v1"))
        #expect(!EndpointSecurity.isAllowed("http://api.example.com/v1"))
        #expect(EndpointSecurity.isAllowed("http://localhost:8080/v1"))
        #expect(EndpointSecurity.isAllowed("http://mini.local:8787"))
        #expect(!EndpointSecurity.isAllowed("ftp://x.com"))
        #expect(!EndpointSecurity.isAllowed(""))
        #expect(CustomLLMConfig(isEnabled: true, baseURL: "http://evil.com/v1", model: "m").resolvedCompletionsURL() == nil)
    }

    @Test("战绩：连续打卡天数、徽章与等级")
    func rankStreakAndBadges() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let start = Date(timeIntervalSince1970: 1_764_000_000)
        let ledger = judgedLedger(count: 7, start: start)
        let now = start.addingTimeInterval(6 * 86400 + 3600)
        let snap = EchoRankCalculator().compute(from: ledger, now: now, calendar: cal)
        #expect(snap.dayStreak == 7)
        #expect(snap.hitStreak == 7)
        #expect(snap.badges.contains(.firstBlood))
        #expect(snap.badges.contains(.streak7))
        #expect(snap.level >= 2)

        let stale = EchoRankCalculator().compute(from: ledger, now: start.addingTimeInterval(30 * 86400), calendar: cal)
        #expect(stale.dayStreak == 0)
    }

    @Test("战绩：Demo 不计入，担心粉碎机需 5 条未发生")
    func rankWorryBuster() {
        let start = Date(timeIntervalSince1970: 1_764_000_000)
        let ledger = judgedLedger(count: 5, judgment: .miss, start: start, kind: .worry)
        let snap = EchoRankCalculator().compute(from: ledger, now: start.addingTimeInterval(5 * 86400))
        #expect(snap.badges.contains(.worryBuster))
        let empty = EchoRankCalculator().compute(from: EchoLedgerState())
        #expect(empty.badges.isEmpty)
        #expect(empty.title == "新手听众")
    }

    @Test("下注结算：Brier 越低越准，证据不足不计入")
    func wagerSettlement() {
        let id = UUID()
        let sure = EchoWagerEngine.settle(EchoWager(echoId: id, probability: 0.95), judgment: .hit)
        #expect(sure?.verdict == "神准")
        let wrong = EchoWagerEngine.settle(EchoWager(echoId: id, probability: 0.95), judgment: .miss)
        #expect(wrong?.verdict == "大翻车")
        #expect((wrong?.coins ?? 0) < (sure?.coins ?? 0))
        #expect(EchoWagerEngine.settle(EchoWager(echoId: id, probability: 0.5), judgment: .insufficient) == nil)
        #expect(EchoWager(echoId: id, probability: 5).probability == 0.99)
        #expect(EchoWagerEngine.averageBrier([sure!, wrong!]) == nil)
    }

    @Test("回声满月：窗口内的整百天里程碑，且不含未定形回声")
    func milestones() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 0)!
        let created = Date(timeIntervalSince1970: 1_700_000_000)
        let ledger = judgedLedger(count: 1, start: created)
        let now = cal.date(byAdding: .day, value: 98, to: cal.startOfDay(for: created))!
        let hits = EchoMilestoneFinder.upcoming(in: ledger, now: now, windowDays: 3, calendar: cal)
        #expect(hits.count == 1)
        #expect(hits.first?.days == 100)
        let far = EchoMilestoneFinder.upcoming(in: ledger, now: created, windowDays: 3, calendar: cal)
        #expect(far.isEmpty)
    }
}
