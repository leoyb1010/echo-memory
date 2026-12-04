import Foundation
import Testing
@testable import EchoCore

@Suite("EchoCore Full Audit Regression & Invariant Tests")
struct EchoCoreTests {

    // 1. E6 零白名单全表面盲测：直接用默认空参 PrivacyRedactor() 校验全部红线样本
    @Test("E6 零白名单全表面脱敏盲测：真实人名、百家姓称谓、PEM/JWT/云密钥、分隔手机号与弄堂楼盘地址")
    func zeroWhitelistRedactionBlindSuite() throws {
        let redactor = PrivacyRedactor() // 严禁传 knownPersonNames 白名单！

        struct SeedCase: Decodable {
            let id: String
            let surface: String
            let input: String
            let must_not_contain: [String]
        }

        // 同时直接读取 evals/desensitize_seed.jsonl 确保与 CLI 同源
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = testFileURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let seedURL = repoRoot.appendingPathComponent("evals/desensitize_seed.jsonl")
        let raw = try String(contentsOf: seedURL, encoding: .utf8)
        let lines = raw.split(separator: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        #expect(lines.count >= 14)

        let decoder = JSONDecoder()
        for line in lines {
            let item = try decoder.decode(SeedCase.self, from: Data(line.utf8))
            let cleaned = redactor.redact(item.input).redactedText
            for forbidden in item.must_not_contain {
                #expect(!cleaned.contains(forbidden), "用例 \(item.id)(\(item.surface)) 漏检: \(forbidden) -> \(cleaned)")
            }
        }
    }

    // 2. 全表面防剧透不变量测试
    @Test("防剧透不变量：未触发情境留言不可被问回声搜出，且自动主题不直接暴露短句预言全文")
    func antiSpoilerInvariants() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-anti-spoiler-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-1")
        _ = try await store.load()

        let mNote = UUID(), eNote = UUID()
        _ = try await store.append(payload: .momentCreated(momentId: mNote, rawText: "千万别升级 Astro 主版本，认证会炸", source: "mac", palette3: nil, envelope24: nil))
        _ = try await store.append(payload: .echoSealed(
            echoId: eNote, momentId: mNote, kind: .note,
            trigger: .onRepoReturn(repoHash: "abc123", repoDisplayName: "blog"),
            topic: "仓库留言", confidence: nil, stakeText: nil, isOvernight: false, isOnboardingDemo: false, estimatedDays: nil
        ))

        let hits = await store.askEcho(query: "Astro")
        #expect(hits.isEmpty)

        // 短句预言的自动主题绝不可直接抄录整句预言结论
        let parser = QuickHookParser()
        let secretPrediction = "我猜周五前支付团队肯定要改架构"
        let prop = parser.propose(for: secretPrediction)
        #expect(prop != nil)
        #expect(!(prop?.suggestedTopic.contains("肯定要改架构") ?? true))
    }

    // 3. 多媒体元数据与 agentReadable 持久化无损回放测试（捕获 P0-04 / P2-05）
    @Test("多媒体元数据与扩展字段持久化：palette3、envelope24、照片/录音路径与 agentReadable 零丢失")
    func mediaMetadataPersistenceRoundtrip() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-media-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = EchoEventStore(directoryURL: tmpDir, deviceId: "ios-1")
        _ = try await store.load()

        let photoPath = try await store.saveMediaData(Data([0xFF, 0xD8, 0xFF]), fileExtension: "jpg")
        let audioPath = try await store.saveMediaData(Data([0x00, 0x01, 0x02]), fileExtension: "m4a")
        let mId = UUID(), eId = UUID()
        let env: [Float] = [0.2, 0.9, 0.5, 0.7]
        let pal = ["#112233", "#445566", "#778899"]

        _ = try await store.append(payload: .momentCreated(
            momentId: mId, rawText: "留下此刻桌角和声音", source: "ios",
            palette3: pal, envelope24: env, photoRelativePath: photoPath, audioRelativePath: audioPath
        ))
        _ = try await store.append(payload: .echoSealed(
            echoId: eId, momentId: mId, kind: .decision,
            trigger: .onDate(Date().addingTimeInterval(86400 * 30)),
            topic: "书桌底片", confidence: .high, stakeText: nil,
            isOvernight: false, isOnboardingDemo: false, estimatedDays: nil, agentReadable: true
        ))

        let reloaded = EchoEventStore(directoryURL: tmpDir, deviceId: "ios-1")
        let state = try await reloaded.load()
        let proj = state.echoes[eId]
        #expect(proj?.palette3 == pal)
        #expect(proj?.envelope24 == env)
        #expect(proj?.photoRelativePath == photoPath)
        #expect(proj?.audioRelativePath == audioPath)
        #expect(proj?.agentReadable == true)
    }

    // 4. 回声镜全四卡门槛与污染隔离测试（isOnboardingDemo / openedEarly / worldChanged）
    @Test("回声镜全四卡门槛与严格污染隔离：Demo、提前开封与世界变了绝不混入统计")
    func echoMirrorAllFourCardsAndContaminationGuard() {
        var ledger = EchoLedgerState()
        let calc = EchoMirrorCalculator()
        let base = Date(timeIntervalSince1970: 1_764_000_000)
        var seq = 1

        func addJudged(
            kind: EchoKind, conf: ConfidenceTier?, judgment: EchoJudgment,
            est: Double? = nil, actual: Double? = nil, isDemo: Bool = false, early: Bool = false
        ) {
            let m = UUID(), e = UUID()
            var evts: [EchoEventEnvelope] = [
                EchoEventEnvelope(deviceId: "mac", localSeq: seq, timestamp: base, payload: .momentCreated(momentId: m, rawText: "item-\(seq)", source: "mac", palette3: nil, envelope24: nil)),
                EchoEventEnvelope(deviceId: "mac", localSeq: seq + 1, timestamp: base, payload: .echoSealed(echoId: e, momentId: m, kind: kind, trigger: .onDate(base), topic: "t\(seq)", confidence: conf, stakeText: nil, isOvernight: false, isOnboardingDemo: isDemo, estimatedDays: est))
            ]
            if early {
                evts.append(EchoEventEnvelope(deviceId: "mac", localSeq: seq + 2, timestamp: base.addingTimeInterval(5), payload: .echoOpened(echoId: e, openedEarly: true, currentViewBeforeOpen: nil)))
            }
            evts.append(EchoEventEnvelope(deviceId: "mac", localSeq: seq + 3, timestamp: base.addingTimeInterval(10), payload: .echoJudged(echoId: e, judgment: judgment, reflection: nil, actualDurationDays: actual)))
            seq += 10
            ledger.apply(evts)
        }

        // 注入 5 条污染数据（Demo / 提前开封 / 世界变了）—— 必须全部被剔除！
        for _ in 0..<3 { addJudged(kind: .estimate, conf: .high, judgment: .hit, est: 2, actual: 20, isDemo: true) }
        for _ in 0..<2 { addJudged(kind: .estimate, conf: .high, judgment: .hit, est: 2, actual: 20, early: true) }
        addJudged(kind: .estimate, conf: .high, judgment: .worldChanged, est: 2, actual: 99)
        #expect(calc.compute(from: ledger).estimateScale == nil)

        // 正常 5 条估时（倍率 2.0）+ 5 条担心（4 未发生）+ 补满 8 条校准 + 3 次改口
        for _ in 0..<5 { addJudged(kind: .estimate, conf: .high, judgment: .miss, est: 2, actual: 4.0) }
        for i in 0..<5 { addJudged(kind: .worry, conf: .low, judgment: i < 4 ? .miss : .hit) }
        for _ in 0..<3 {
            ledger.apply([EchoEventEnvelope(deviceId: "mac", localSeq: seq, timestamp: base, payload: .stanceFlipped(earlierMomentId: UUID(), laterMomentId: UUID(), confirmedFlip: true))])
            seq += 1
        }

        let mirror = calc.compute(from: ledger)
        #expect(mirror.estimateScale?.medianMultiplier == 2.0)
        #expect(mirror.worryDissolve?.totalWorries == 5)
        #expect(mirror.worryDissolve?.unhappenedCount == 4)
        #expect(mirror.calibration?.count == 3)
        #expect(mirror.mindFlipCount == 3)
    }

    // 5. 夜航跨零点一致性 + 口语周几与中文数词解析测试（捕获 P1-03 / P1-07）
    @Test("跨零点夜航 00:30 与 23:30 均指向同一即将到来的 09:30；支持明天、六天、下周三与跨年")
    func midnightOvernightAndSpokenChineseDates() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let parser = QuickHookParser()

        // 23:30 与次日 00:30 均应指向 11月26日 09:30！
        let night2330 = cal.date(from: DateComponents(year: 2026, month: 11, day: 25, hour: 23, minute: 30))!
        let dawn0030 = cal.date(from: DateComponents(year: 2026, month: 11, day: 26, hour: 0, minute: 30))!
        let m1 = EchoDateCalculator.nextMorningNineThirty(from: night2330, calendar: cal)
        let m2 = EchoDateCalculator.nextMorningNineThirty(from: dawn0030, calendar: cal)
        #expect(m1 == m2)
        #expect(cal.component(.day, from: m2) == 26)
        #expect(cal.component(.hour, from: m2) == 9)

        // 2026-11-29 是周日；说「下周三上线」-> 12月2日（3天后）
        let sunday = cal.date(from: DateComponents(year: 2026, month: 11, day: 29, hour: 15, minute: 0))!
        let wed = parser.propose(for: "这个新接口下周三上线", now: sunday, calendar: cal)
        #expect(wed?.kind == .estimate)
        #expect(wed?.displayDateLabel == "下周三 · 12月2日")

        // 「明天搞定」「六天写完」「跨年」
        let tomorrow = parser.propose(for: "这个重构明天搞定", now: sunday, calendar: cal)
        #expect(tomorrow?.kind == .estimate)
        #expect(tomorrow?.estimatedDays == 1)

        let sixDays = parser.propose(for: "模块重写六天写完", now: sunday, calendar: cal)
        #expect(sixDays?.estimatedDays == 6)

        let yearEnd = cal.date(from: DateComponents(year: 2026, month: 12, day: 30, hour: 10, minute: 0))!
        let crossYear = parser.propose(for: "这个版本七天上线", now: yearEnd, calendar: cal)
        #expect(crossYear?.displayDateLabel == "7 天后 · 1月6日")
    }

    // 6. 续集连载与 Mac 移交手机（不污染改期计数）测试
    @Test("续集连载指针重建与 Mac 移交手机不增加改期次数")
    func sequelLinkAndMacDeferral() {
        var ledger = EchoLedgerState()
        let base = Date(timeIntervalSince1970: 1_764_000_000)
        let m1 = UUID(), e1 = UUID(), m2 = UUID(), e2 = UUID()

        ledger.apply([
            EchoEventEnvelope(deviceId: "ios", localSeq: 1, timestamp: base, payload: .momentCreated(momentId: m1, rawText: "第1集", source: "ios", palette3: nil, envelope24: nil)),
            EchoEventEnvelope(deviceId: "ios", localSeq: 2, timestamp: base, payload: .echoSealed(echoId: e1, momentId: m1, kind: .question, trigger: .onDate(base), topic: "订阅制", confidence: nil, stakeText: nil, isOvernight: false, isOnboardingDemo: false, estimatedDays: nil)),
            EchoEventEnvelope(deviceId: "mac", localSeq: 1, timestamp: base.addingTimeInterval(30), payload: .echoDeferredToMobile(echoId: e1, until: base.addingTimeInterval(36000))),
            EchoEventEnvelope(deviceId: "ios", localSeq: 3, timestamp: base.addingTimeInterval(60), payload: .momentCreated(momentId: m2, rawText: "第2集", source: "ios", palette3: nil, envelope24: nil)),
            EchoEventEnvelope(deviceId: "ios", localSeq: 4, timestamp: base.addingTimeInterval(61), payload: .echoSealed(echoId: e2, momentId: m2, kind: .question, trigger: .onDate(base.addingTimeInterval(86400)), topic: "订阅制续", confidence: nil, stakeText: nil, isOvernight: false, isOnboardingDemo: false, estimatedDays: nil)),
            EchoEventEnvelope(deviceId: "ios", localSeq: 5, timestamp: base.addingTimeInterval(62), payload: .echoContinued(newEchoId: e2, previousEchoId: e1))
        ])

        #expect(ledger.echoes[e1]?.rescheduleCount == 0)
        #expect(ledger.echoes[e1]?.deferredOnMacUntil != nil)
        #expect(ledger.echoes[e2]?.previousEchoId == e1)
    }

    // 7. GitContextReader 真实仓库形态：packed-refs + Worktree + 分支精确跨度（捕获 P1-08）
    @Test("GitContextReader 支持 packed-refs、Worktree 指针文件与当前分支精确开发跨度")
    func gitReaderPackedRefsAndWorktree() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-git-adv-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let commonGit = root.appendingPathComponent("main-repo/.git", isDirectory: true)
        let wtGitDir = commonGit.appendingPathComponent("worktrees/wt-1", isDirectory: true)
        let wtWorkDir = root.appendingPathComponent("wt-1", isDirectory: true)
        let branchLogsDir = commonGit.appendingPathComponent("logs/refs/heads/feat", isDirectory: true)

        try FileManager.default.createDirectory(at: wtGitDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: wtWorkDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: branchLogsDir, withIntermediateDirectories: true)

        // Worktree .git 文本指针
        try "gitdir: \(wtGitDir.path)\n".write(to: wtWorkDir.appendingPathComponent(".git"), atomically: true, encoding: .utf8)
        try "../..\n".write(to: wtGitDir.appendingPathComponent("commondir"), atomically: true, encoding: .utf8)
        try "ref: refs/heads/feat/glass\n".write(to: wtGitDir.appendingPathComponent("HEAD"), atomically: true, encoding: .utf8)

        // 不创建散落 ref 文件，仅放入 packed-refs
        try "# pack-refs with: peeled\nf00ba4deadbeef1234567890abcdef1234567890 refs/heads/feat/glass\n".write(
            to: commonGit.appendingPathComponent("packed-refs"),
            atomically: true,
            encoding: .utf8
        )
        // 分支专属日志（3 天跨度），而 HEAD 日志故意放 100 天跨度以验证优先读当前分支
        let branchLog = """
        0000000 1111111 Leo <l@local> 1764000000 +0800\tbranch: Created
        1111111 f00ba4d Leo <l@local> 1764259200 +0800\tcommit: finish liquid glass
        """
        try branchLog.write(to: branchLogsDir.appendingPathComponent("glass"), atomically: true, encoding: .utf8)

        let reader = GitContextReader()
        let snap = reader.readSnapshot(at: wtWorkDir)
        #expect(snap?.branchName == "feat/glass")
        #expect(snap?.lastCommitShort == "f00ba4d")
        #expect(snap?.lastCommitSummary == "commit: finish liquid glass")
        #expect(reader.readCommitSpanDays(at: wtWorkDir) == 3.0)
    }

    // 8. 事件流损坏行隔离容错与崩溃截断恢复测试
    @Test("事件流容错：末尾半截断损坏行被隔离备份，且后续追加不破坏格式")
    func corruptedTailLineRecovery() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-corrupt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-c")
        _ = try await store.load()
        let m1 = UUID()
        _ = try await store.append(payload: .momentCreated(momentId: m1, rawText: "正常记录", source: "mac", palette3: nil, envelope24: nil))

        // 模拟崩溃导致的末尾无换行半截 JSON
        let handle = try FileHandle(forWritingTo: store.eventsFileURL)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data("{\"broken_json\":".utf8))
        try handle.close()

        let reloaded = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-c")
        let state = try await reloaded.load()
        #expect(state.rawMoments[m1]?.text == "正常记录")
        #expect(await reloaded.corruptedLineCount == 1)
        #expect(FileManager.default.fileExists(atPath: tmpDir.appendingPathComponent("events.corrupted.log").path))

        // 追加新事件应自动补换行并能再次完整加载
        let m2 = UUID()
        _ = try await reloaded.append(payload: .momentCreated(momentId: m2, rawText: "恢复后新记录", source: "mac", palette3: nil, envelope24: nil))
        let verifyStore = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-c")
        let finalState = try await verifyStore.load()
        #expect(finalState.rawMoments[m2]?.text == "恢复后新记录")
    }

    // 9. 自定义 OpenAI 兼容模型配置规范化与 JSON 容错提取
    @Test("自定义 LLM 配置路径规范化与 JSON 容错提取")
    func customLLMConfigAndParsing() {
        let c1 = CustomLLMConfig(isEnabled: true, baseURL: "https://api.example.com/v1/", model: "gemini-2.5-pro")
        #expect(c1.resolvedCompletionsURL()?.absoluteString == "https://api.example.com/v1/chat/completions")

        let c2 = CustomLLMConfig(isEnabled: true, baseURL: "https://proxy.example.com/v1/chat/completions", model: "gpt-4.1")
        #expect(c2.resolvedCompletionsURL()?.absoluteString == "https://proxy.example.com/v1/chat/completions")

        let client = CustomLLMClient()
        let wrapped = "```json\n{\"shouldPropose\":true,\"kindLabel\":\"估时\",\"suggestedDays\":7,\"topic\":\"发布节奏评估\"}\n```"
        let extracted = client.extractJSONObject(from: wrapped)
        #expect(extracted != nil)
    }

    // 10. 第二大脑网关配置路径解析与防剧透守卫
    @Test("第二大脑端点路径拼接兼容根路径与 /v1 后缀")
    func secondBrainConfigEndpoints() {
        let cfg1 = SecondBrainConfig(isEnabled: true, baseURL: "https://brain.example.com/")
        #expect(cfg1.endpointURL("/v1/health")?.absoluteString == "https://brain.example.com/v1/health")
        #expect(cfg1.endpointURL("/v1/memory")?.absoluteString == "https://brain.example.com/v1/memory")

        let cfg2 = SecondBrainConfig(isEnabled: true, baseURL: "https://brain.example.com/v1")
        #expect(cfg2.endpointURL("/v1/search")?.absoluteString == "https://brain.example.com/v1/search")
    }

    // Residual-P1-02：Mac 冷启动未 bootstrap 就按 ⌥⌘E，不得重复 localSeq 或丢失历史
    @Test("冷启动懒加载：未 load() 的账本追加时先读盘，localSeq 接续且历史不丢，问回声也能搜到")
    func coldStartAppendLoadsLedgerFirst() async throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("echo-coldstart-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let first = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-1")
        _ = try await first.load()
        let mId = UUID(), eId = UUID()
        _ = try await first.append(payload: .momentCreated(momentId: mId, rawText: "周五前能发布 Pages 演示", source: "mac", palette3: nil, envelope24: nil))
        _ = try await first.append(payload: .echoSealed(
            echoId: eId, momentId: mId, kind: .prediction,
            trigger: .unscheduled,
            topic: "发布节奏", confidence: nil, stakeText: nil, isOvernight: false, isOnboardingDemo: false, estimatedDays: nil
        ))

        // 模拟冷启动：新进程、新账本实例，从未调用 load()
        let cold = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-1")
        let appended = try await cold.append(payload: .echoOpened(echoId: eId, openedEarly: false, currentViewBeforeOpen: nil))
        #expect(appended.localSeq == 3)

        let state = await cold.currentState()
        #expect(state.echoes[eId] != nil)
        #expect(state.echoes[eId]?.openedAt != nil)

        let raw = try String(contentsOf: tmpDir.appendingPathComponent("events.jsonl"), encoding: .utf8)
        let seqs = raw.split(separator: "\n").compactMap { line -> Int? in
            guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any] else { return nil }
            return obj["localSeq"] as? Int
        }
        #expect(seqs == [1, 2, 3])

        // 问回声：另一个从未 load() 的实例也要读到已开封的回声
        let coldAsk = EchoEventStore(directoryURL: tmpDir, deviceId: "mac-1")
        let hits = await coldAsk.askEcho(query: "Pages")
        #expect(hits.contains { $0.id == eId })
    }
}
