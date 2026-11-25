import CoreGraphics
import EchoCore
import Foundation
import ImageIO
import Observation
import Security
import SwiftUI
import UserNotifications

/// 安全存储自定义模型 API Key 与第二大脑设备令牌于系统 Keychain（绝不落盘至明文 UserDefaults 或导出流）
public enum EchoKeychainStore {
    private static let service = "app.echo.memory.keychain"
    private static let llmAccount = "custom_api_key"
    private static let brainAccount = "second_brain_token"

    public static func saveAPIKey(_ value: String) {
        saveSecret(value, account: llmAccount)
    }

    public static func loadAPIKey() -> String {
        loadSecret(account: llmAccount)
    }

    public static func saveBrainToken(_ value: String) {
        saveSecret(value, account: brainAccount)
    }

    public static func loadBrainToken() -> String {
        loadSecret(account: brainAccount)
    }

    private static func saveSecret(_ value: String, account: String) {
        let clean = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
        guard !clean.isEmpty, let data = clean.data(using: .utf8) else { return }
        var insert = query
        insert[kSecValueData as String] = data
        insert[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(insert as CFDictionary, nil)
    }

    private static func loadSecret(account: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, let str = String(data: data, encoding: .utf8) else {
            return ""
        }
        return str
    }
}

public struct RepoLiveStatus: Sendable, Identifiable {
    public let id: String
    public let repo: RegisteredRepo
    public let snapshot: GitSnapshot?
    public let branchSpanDays: Double?
    public let dormantNote: EchoProjection?
    public let daysSinceActive: Int
}

public struct ResonanceBanner: Sendable, Equatable {
    public let targetEchoId: UUID
    public let daysRemaining: Int
}

/// 双端统一状态中心（@Observable @MainActor）
@Observable
@MainActor
public final class EchoAppModel {
    public let store: EchoEventStore
    private let hookAdvisor = OnDeviceHookAdvisor()
    private let customLLM = CustomLLMClient()
    private let secondBrain = SecondBrainClient()
    private let gitReader = GitContextReader()
    private let mirrorCalc = EchoMirrorCalculator()
    private let rankCalc = EchoRankCalculator()

    public private(set) var ledger = EchoLedgerState()
    public private(set) var mirror = EchoMirrorSnapshot()
    public private(set) var rank = EchoRankCalculator().compute(from: EchoLedgerState())
    public private(set) var upcomingMilestones: [EchoMilestone] = []
    public private(set) var repoStatuses: [RepoLiveStatus] = []
    public var askResults: [AskEchoHit] = []
    public var askLLMSummary: String? = nil
    public var isAskingLLM: Bool = false
    public var isProposingHookLLM: Bool = false
    public var memoryInsight: LLMMemoryInsight? = nil
    public var isAnalyzingMemory: Bool = false
    public var secondBrainConfig = SecondBrainConfig()
    public var secondBrainToken: String = ""
    public var secondBrainHealth: SecondBrainHealth? = nil
    public var isTestingSecondBrain: Bool = false
    public var secondBrainSearchHits: [SecondBrainSearchHit] = []
    public var secondBrainMemoryHits: [SecondBrainMemoryItem] = []
    public var lastBrainSyncMessage: String? = nil
    public var activeResonance: ResonanceBanner?
    public var consecutiveHookDismissals: Int = 0
    public var hasCompletedOnboarding: Bool = false
    public var hasSeenPlaybookGuide: Bool = false
    public var appearancePreference: EchoAppearancePreference = .obsidian
    public var forceNightDriftPreview: Bool = false
    public var prefersQuickUnseal: Bool = false
    public var unlockAllProgressiveFeatures: Bool = false
    public var llmConfig = CustomLLMConfig()
    public var llmAPIKey: String = ""
    public var llmTestResult: LLMConnectionResult? = nil
    public var isTestingLLM: Bool = false
    public var lastExportURL: URL?

    public private(set) var isLoaded = false

    public init(storageDirectory: URL? = nil) {
        let dir = storageDirectory ?? Self.defaultSharedDirectory()
        self.store = EchoEventStore(directoryURL: dir)
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "echo.onboarding.completed.v1")
        self.hasSeenPlaybookGuide = UserDefaults.standard.bool(forKey: "echo.playbookGuide.seen.v1")
        self.prefersQuickUnseal = UserDefaults.standard.bool(forKey: "echo.prefersQuickUnseal.v1")
        self.unlockAllProgressiveFeatures = UserDefaults.standard.bool(forKey: "echo.unlockAllProgressive.v1")
        if let rawAppearance = UserDefaults.standard.string(forKey: "echo.appearance.v2"),
           let parsed = EchoAppearancePreference(rawValue: rawAppearance) {
            self.appearancePreference = parsed
        } else {
            self.appearancePreference = .obsidian
        }

        let presetKey = "echo.customLLM.presetSeeded.hyd.v1"
        if !UserDefaults.standard.bool(forKey: presetKey), !EchoLocalPreset.bootstrapAPIKey.isEmpty {
            let presetConfig = CustomLLMConfig(
                isEnabled: true,
                baseURL: EchoLocalPreset.defaultBaseURL,
                model: EchoLocalPreset.defaultModel
            )
            self.llmConfig = presetConfig
            self.llmAPIKey = EchoLocalPreset.bootstrapAPIKey
            if let encoded = try? JSONEncoder().encode(presetConfig) {
                UserDefaults.standard.set(encoded, forKey: "echo.customLLM.config.v1")
            }
            EchoKeychainStore.saveAPIKey(EchoLocalPreset.bootstrapAPIKey)
            UserDefaults.standard.set(true, forKey: presetKey)
        } else {
            if let rawLLM = UserDefaults.standard.data(forKey: "echo.customLLM.config.v1"),
               let decoded = try? JSONDecoder().decode(CustomLLMConfig.self, from: rawLLM) {
                self.llmConfig = decoded
            }
            self.llmAPIKey = EchoKeychainStore.loadAPIKey()
        }

        let brainPresetKey = "echo.secondBrain.presetSeeded.v1"
        if !UserDefaults.standard.bool(forKey: brainPresetKey), !EchoLocalPreset.bootstrapBrainToken.isEmpty {
            let brainCfg = SecondBrainConfig(
                isEnabled: true,
                baseURL: EchoLocalPreset.defaultBrainBaseURL,
                autoSyncVerifiedMemories: true,
                saveAsKnowledgeCard: false
            )
            self.secondBrainConfig = brainCfg
            self.secondBrainToken = EchoLocalPreset.bootstrapBrainToken
            if let encoded = try? JSONEncoder().encode(brainCfg) {
                UserDefaults.standard.set(encoded, forKey: "echo.secondBrain.config.v1")
            }
            EchoKeychainStore.saveBrainToken(EchoLocalPreset.bootstrapBrainToken)
            UserDefaults.standard.set(true, forKey: brainPresetKey)
        } else {
            if let rawBrain = UserDefaults.standard.data(forKey: "echo.secondBrain.config.v1"),
               let decoded = try? JSONDecoder().decode(SecondBrainConfig.self, from: rawBrain) {
                self.secondBrainConfig = decoded
            }
            self.secondBrainToken = EchoKeychainStore.loadBrainToken()
        }
    }

    private var darwinObserverRegistered = false
    private static var activeModelForDarwin: EchoAppModel?

    nonisolated public static func defaultSharedDirectory() -> URL {
        // 体验切片期间（无签名）固定落入本机 Application Support/EchoMemory；正式签名后可挂载 iCloud 私有容器
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appendingPathComponent("EchoMemory", isDirectory: true)
    }

    public func bootstrap() async {
        registerDarwinStoreObserverIfNeeded()
        do {
            let loaded = try await store.load()
            ledger = loaded
            recomputeDerived()
            await refreshRepos()
            await reconcileNotifications()
            isLoaded = true
        } catch {
            isLoaded = true
        }
    }

    private func registerDarwinStoreObserverIfNeeded() {
        guard !darwinObserverRegistered else { return }
        darwinObserverRegistered = true
        Self.activeModelForDarwin = self
        let name = "app.echo.memory.storeUpdated" as CFString
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            nil,
            { _, _, _, _, _ in
                Task { @MainActor in
                    await EchoAppModel.activeModelForDarwin?.bootstrap()
                }
            },
            name,
            nil,
            .deliverImmediately
        )
    }

    public func markOnboardingDone() {
        hasCompletedOnboarding = true
        UserDefaults.standard.set(true, forKey: "echo.onboarding.completed.v1")
    }

    public func markPlaybookSeen() {
        hasSeenPlaybookGuide = true
        UserDefaults.standard.set(true, forKey: "echo.playbookGuide.seen.v1")
    }

    /// 新手指引最后一步「立刻体验」：若当前没有待打开回声，立即投放一条已到期的真实示例（含小约定），让用户立刻体验擦霜开封与沉淀第二大脑全流程
    public func seedQuickTryArrivedEcho() async {
        guard arrivedEchoes.isEmpty else { return }
        let now = Date()
        _ = await sealEcho(
            text: "我觉得这周把核心方案收尾完全来得及，难点主要在收口而不是开发本身。",
            kind: .estimate,
            trigger: .onDate(now.addingTimeInterval(-30)),
            topic: "本周核心方案收尾",
            confidence: .medium,
            stakeText: "按时搞定就奖励自己一杯好喝的手冲",
            estimatedDays: 3,
            source: "guide_try"
        )
    }

    public func setAppearance(_ pref: EchoAppearancePreference) {
        appearancePreference = pref
        UserDefaults.standard.set(pref.rawValue, forKey: "echo.appearance.v2")
    }

    public func saveLLMSettings(config: CustomLLMConfig, apiKey: String) {
        llmConfig = config
        llmAPIKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if let encoded = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(encoded, forKey: "echo.customLLM.config.v1")
        }
        EchoKeychainStore.saveAPIKey(llmAPIKey)
    }

    public func testLLMConnection() async {
        isTestingLLM = true
        defer { isTestingLLM = false }
        llmTestResult = await customLLM.testConnection(config: llmConfig, apiKey: llmAPIKey)
    }

    public var isCustomLLMReady: Bool {
        llmConfig.isEnabled && !llmAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && llmConfig.resolvedCompletionsURL() != nil
    }

    public var isSecondBrainReady: Bool {
        secondBrainConfig.isEnabled && !secondBrainToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && secondBrainConfig.endpointURL("/v1/health") != nil
    }

    public func saveSecondBrainSettings(config: SecondBrainConfig, token: String) {
        secondBrainConfig = config
        secondBrainToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if let encoded = try? JSONEncoder().encode(config) {
            UserDefaults.standard.set(encoded, forKey: "echo.secondBrain.config.v1")
        }
        EchoKeychainStore.saveBrainToken(secondBrainToken)
    }

    public func testSecondBrainConnection() async {
        isTestingSecondBrain = true
        defer { isTestingSecondBrain = false }
        secondBrainHealth = await secondBrain.checkHealth(config: secondBrainConfig, token: secondBrainToken)
    }

    public func syncEchoToSecondBrainCard(_ echo: EchoProjection) async {
        guard isSecondBrainReady, let judgment = echo.latestJudgment?.judgment else { return }
        let outcome = await secondBrain.sedimentVerifiedEcho(
            echo,
            judgment: judgment,
            reflection: echo.latestJudgment?.reflection,
            alsoSaveCard: true,
            config: secondBrainConfig,
            token: secondBrainToken
        )
        lastBrainSyncMessage = outcome.message
    }

    public func setQuickUnseal(_ enabled: Bool) {
        prefersQuickUnseal = enabled
        UserDefaults.standard.set(enabled, forKey: "echo.prefersQuickUnseal.v1")
    }

    public func setUnlockAllProgressive(_ enabled: Bool) {
        unlockAllProgressiveFeatures = enabled
        UserDefaults.standard.set(enabled, forKey: "echo.unlockAllProgressive.v1")
    }

    // MARK: - 渐进显露（Progressive Disclosure — P2-01 修复）

    public var daysSinceFirstUse: Int {
        guard let earliest = ledger.earliestEventDate else { return 0 }
        return max(0, Int(Date().timeIntervalSince(earliest) / 86400.0))
    }

    public var isStakeFeatureVisible: Bool {
        unlockAllProgressiveFeatures || daysSinceFirstUse >= 3 || pastJudgedEchoes.count >= 1
    }

    public var isTeaserCardVisible: Bool {
        unlockAllProgressiveFeatures || daysSinceFirstUse >= 7 || pastJudgedEchoes.count >= 2
    }

    public var isResonanceEligible: Bool {
        unlockAllProgressiveFeatures || (daysSinceFirstUse >= 14 && ledger.echoes.count >= 10)
    }

    // MARK: - 视图切片查询（严格隔离 isOnboardingDemo 防止污染主屏）

    public var arrivedEchoes: [EchoProjection] {
        let now = Date()
        return ledger.echoes.values
            .filter { echo in
                guard echo.isSealedInTransit && !echo.isOnboardingDemo else { return false }
                if case let .onDate(target) = echo.trigger {
                    return target <= now
                }
                return false
            }
            .sorted { $0.createdAt > $1.createdAt }
    }

    /// Mac 端可见的已归来回声：过滤掉用户点击「手机开」暂缓至晚间在手机细品的回声
    public var macArrivedEchoes: [EchoProjection] {
        let now = Date()
        return arrivedEchoes.filter { echo in
            guard let deferredUntil = echo.deferredOnMacUntil else { return true }
            return deferredUntil <= now
        }
    }

    public var inTransitEchoes: [EchoProjection] {
        let now = Date()
        return ledger.echoes.values
            .filter { echo in
                guard echo.isSealedInTransit && !echo.isOnboardingDemo else { return false }
                if case let .onDate(target) = echo.trigger {
                    return target > now
                }
                return false
            }
            .sorted { lhs, rhs in
                let lDate = Self.date(of: lhs.trigger) ?? .distantFuture
                let rDate = Self.date(of: rhs.trigger) ?? .distantFuture
                return lDate < rDate
            }
    }

    public var contextNotes: [EchoProjection] {
        ledger.echoes.values
            .filter { $0.kind == .note && $0.latestJudgment == nil && !$0.isOnboardingDemo }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public var pastJudgedEchoes: [EchoProjection] {
        ledger.echoes.values
            .filter { !$0.isOnboardingDemo && $0.latestJudgment != nil }
            .sorted { ($0.latestJudgment?.judgedAt ?? $0.createdAt) > ($1.latestJudgment?.judgedAt ?? $1.createdAt) }
    }

    public var thisWeekJudgedEchoes: [EchoProjection] {
        let cutoff = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return pastJudgedEchoes.filter { ($0.latestJudgment?.judgedAt ?? $0.createdAt) >= cutoff }
    }

    public var confidenceVaultEchoes: [EchoProjection] {
        pastJudgedEchoes.filter { echo in
            guard let j = echo.latestJudgment?.judgment else { return false }
            if echo.kind == .worry && j == .miss { return true }
            if echo.kind == .commitment && j == .hit { return true }
            if echo.kind == .prediction && j == .hit && echo.confidence == .low { return true }
            return false
        }
    }

    /// P2-02 修复：完整遍历多分支续集连载树，不再丢弃同源分支
    public var serializedThreads: [[EchoProjection]] {
        let all = Array(ledger.echoes.values).filter { !$0.isOnboardingDemo }
        let byPrev = Dictionary(grouping: all.compactMap { e in e.previousEchoId.map { ($0, e) } }, by: \.0)
        var chains: [[EchoProjection]] = []

        for root in all where root.previousEchoId == nil {
            guard let firstChildren = byPrev[root.id], !firstChildren.isEmpty else { continue }
            var collected: [EchoProjection] = [root]
            var queue: [UUID] = [root.id]
            var visited: Set<UUID> = [root.id]

            while !queue.isEmpty {
                let current = queue.removeFirst()
                let children = (byPrev[current] ?? []).map(\.1).sorted { $0.createdAt < $1.createdAt }
                for child in children where !visited.contains(child.id) {
                    visited.insert(child.id)
                    collected.append(child)
                    queue.append(child.id)
                }
            }
            if collected.count >= 2 {
                chains.append(collected)
            }
        }
        return chains.sorted { ($0.last?.createdAt ?? .distantPast) > ($1.last?.createdAt ?? .distantPast) }
    }

    public var nearestReturnLabel: String? {
        guard let first = inTransitEchoes.first,
              case let .onDate(date) = first.trigger else { return nil }
        return Self.friendlyDateLabel(date)
    }

    // MARK: - 顺手钩与写入动作

    public func fastHookProposal(for text: String) -> QuickHookProposal? {
        guard !QuickHookParser().isAutoCollapsed(consecutiveDismissCount: consecutiveHookDismissals) else {
            return nil
        }
        return hookAdvisor.fastProposal(for: text)
    }

    public func enhancedHookProposal(for text: String) async -> QuickHookProposal? {
        guard !QuickHookParser().isAutoCollapsed(consecutiveDismissCount: consecutiveHookDismissals) else {
            return nil
        }
        if isCustomLLMReady {
            isProposingHookLLM = true
            defer { isProposingHookLLM = false }
            if let remote = await customLLM.proposeHook(text: text, config: llmConfig, apiKey: llmAPIKey) {
                return remote
            }
        }
        return await hookAdvisor.enhancedProposal(for: text)
    }

    public func analyzeMemoryPatterns() async {
        guard isCustomLLMReady, (!pastJudgedEchoes.isEmpty || isSecondBrainReady) else { return }
        isAnalyzingMemory = true
        defer { isAnalyzingMemory = false }

        var brainContext: [String] = []
        if isSecondBrainReady {
            let topicQuery = pastJudgedEchoes.prefix(3).map(\.topic).joined(separator: " ")
            let query = topicQuery.isEmpty ? "复盘 决策 判断 反思" : topicQuery
            async let mems = secondBrain.recallMemories(query: query, limit: 5, config: secondBrainConfig, token: secondBrainToken)
            async let hits = secondBrain.search(query: query, limit: 4, config: secondBrainConfig, token: secondBrainToken)
            let (mList, hList) = await (mems, hits)
            for m in mList {
                brainContext.append("长期记忆：\(m.text.prefix(240))")
            }
            for h in hList {
                let snippet = h.excerpt.isEmpty ? h.summary : h.excerpt
                brainContext.append("资料「\(h.title)」：\(snippet.prefix(220))")
            }
        }

        memoryInsight = await customLLM.analyzeMemoryPatterns(
            pastEchoes: pastJudgedEchoes,
            secondBrainContext: brainContext,
            config: llmConfig,
            apiKey: llmAPIKey
        )
    }

    public func dismissHookSuggestion() {
        consecutiveHookDismissals += 1
    }

    /// 暗房照片落盘并提取 3 色主色调色板（视图层在未开封前仅渲染这 3 色光斑，彻底防剧透）
    public func storeDarkroomPhoto(_ imageData: Data) async -> (relativePath: String, palette3: [String])? {
        let palette = Self.extractDominantPalette3(from: imageData)
        guard let path = try? await store.saveMediaData(imageData, fileExtension: "jpg") else {
            return nil
        }
        return (path, palette)
    }

    public func storeVoiceAudio(from tempFileURL: URL) async -> String? {
        guard let data = try? Data(contentsOf: tempFileURL) else { return nil }
        return try? await store.saveMediaData(data, fileExtension: tempFileURL.pathExtension.isEmpty ? "m4a" : tempFileURL.pathExtension)
    }

    public func resolveMediaURL(relativePath: String?) -> URL? {
        guard let relativePath else { return nil }
        return store.directoryURL.appendingPathComponent(relativePath)
    }

    @discardableResult
    public func saveMomentOnly(
        text: String,
        source: String = "manual",
        envelope24: [Float]? = nil
    ) async -> UUID? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let momentId = UUID()
        do {
            _ = try await store.append(payload: .momentCreated(
                momentId: momentId,
                rawText: clean,
                source: source,
                palette3: nil,
                envelope24: envelope24
            ))
            ledger = await store.currentState()
            recomputeDerived()
            await checkResonanceIfEligible(text: clean, excluding: nil)
            return momentId
        } catch {
            return nil
        }
    }

    @discardableResult
    public func sealEcho(
        text: String,
        kind: EchoKind,
        trigger: ReturnTrigger,
        topic: String? = nil,
        confidence: ConfidenceTier? = nil,
        stakeText: String? = nil,
        isOvernight: Bool = false,
        isOnboardingDemo: Bool = false,
        estimatedDays: Double? = nil,
        previousEchoId: UUID? = nil,
        envelope24: [Float]? = nil,
        palette3: [String]? = nil,
        photoRelativePath: String? = nil,
        audioRelativePath: String? = nil,
        agentReadable: Bool = false,
        source: String = "app"
    ) async -> UUID? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }

        consecutiveHookDismissals = 0
        let momentId = UUID()
        let echoId = UUID()

        let parser = QuickHookParser()
        let resolvedTopic: String
        if let customTopic = topic?.trimmingCharacters(in: .whitespacesAndNewlines), !customTopic.isEmpty {
            resolvedTopic = customTopic
        } else {
            // P0-02 修复：绝不再截取前 12 字原话作为主题导致剧透
            resolvedTopic = parser.extractNonSpoilerTopic(from: clean, kind: kind)
        }

        do {
            _ = try await store.append(payload: .momentCreated(
                momentId: momentId,
                rawText: clean,
                source: source,
                palette3: palette3,
                envelope24: envelope24,
                photoRelativePath: photoRelativePath,
                audioRelativePath: audioRelativePath
            ))
            _ = try await store.append(payload: .echoSealed(
                echoId: echoId,
                momentId: momentId,
                kind: kind,
                trigger: trigger,
                topic: resolvedTopic,
                confidence: confidence,
                stakeText: stakeText?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false ? stakeText : nil,
                isOvernight: isOvernight,
                isOnboardingDemo: isOnboardingDemo,
                estimatedDays: estimatedDays,
                agentReadable: agentReadable
            ))
            if let prev = previousEchoId {
                _ = try await store.append(payload: .echoContinued(newEchoId: echoId, previousEchoId: prev))
            }
            ledger = await store.currentState()
            recomputeDerived()

            if isOnboardingDemo, case let .onDate(demoDate) = trigger {
                await scheduleDemoNotification(echoId: echoId, returnDate: demoDate)
            } else {
                await reconcileNotifications()
                await checkResonanceIfEligible(text: clean, excluding: echoId)
            }
            return echoId
        } catch {
            return nil
        }
    }

    public func recordOpen(echoId: UUID, openedEarly: Bool, currentView: String?) async {
        do {
            _ = try await store.append(payload: .echoOpened(
                echoId: echoId,
                openedEarly: openedEarly,
                currentViewBeforeOpen: currentView
            ))
            ledger = await store.currentState()
            recomputeDerived()
            await reconcileNotifications()
        } catch {}
    }

    public func submitJudgment(
        echoId: UUID,
        judgment: EchoJudgment,
        reflection: String?,
        actualDurationDays: Double? = nil,
        markAsMindFlip: Bool = false,
        alsoSaveBrainCard: Bool = false
    ) async {
        do {
            let trimmedRef = reflection?.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await store.append(payload: .echoJudged(
                echoId: echoId,
                judgment: judgment,
                reflection: trimmedRef?.isEmpty == false ? trimmedRef : nil,
                actualDurationDays: actualDurationDays
            ))
            if markAsMindFlip, let echo = ledger.echoes[echoId] {
                _ = try await store.append(payload: .stanceFlipped(
                    earlierMomentId: echo.momentId,
                    laterMomentId: echoId,
                    confirmedFlip: true
                ))
            }
            ledger = await store.currentState()
            recomputeDerived()
            await reconcileNotifications()

            // 已开封并由用户亲自记录结果后，可选自动沉淀至第二大脑（未开封绝不同步）
            if isSecondBrainReady,
               (secondBrainConfig.autoSyncVerifiedMemories || alsoSaveBrainCard),
               let updatedEcho = ledger.echoes[echoId] {
                let shouldSaveCard = alsoSaveBrainCard || secondBrainConfig.saveAsKnowledgeCard
                let outcome = await secondBrain.sedimentVerifiedEcho(
                    updatedEcho,
                    judgment: judgment,
                    reflection: trimmedRef,
                    alsoSaveCard: shouldSaveCard,
                    config: secondBrainConfig,
                    token: secondBrainToken
                )
                if outcome.ok {
                    lastBrainSyncMessage = outcome.message
                }
            }
        } catch {}
    }

    public func rescheduleEcho(echoId: UUID, addDays: Int) async {
        guard addDays > 0 else { return }
        let nextDate = Calendar.current.date(byAdding: .day, value: addDays, to: Date()) ?? Date()
        do {
            _ = try await store.append(payload: .echoRescheduled(echoId: echoId, newDate: nextDate))
            ledger = await store.currentState()
            recomputeDerived()
            await reconcileNotifications()
        } catch {}
    }

    /// P0-05 修复：Mac「手机开」不修改归来日也不污染改期次数，仅将其在 Mac 菜单栏暂缓至当晚 20:30（或次日）
    public func deferEchoToMobile(echoId: UUID) async {
        let cal = Calendar.current
        let now = Date()
        let tonight = cal.date(bySettingHour: 20, minute: 30, second: 0, of: now) ?? now.addingTimeInterval(3600 * 6)
        let until = tonight > now.addingTimeInterval(1800) ? tonight : now.addingTimeInterval(3600 * 12)
        do {
            _ = try await store.append(payload: .echoDeferredToMobile(echoId: echoId, until: until))
            ledger = await store.currentState()
            recomputeDerived()
        } catch {}
    }

    public func writeWrapUpHandoff(note: String, repoStatus: RepoLiveStatus?) async {
        let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        do {
            _ = try await store.append(payload: .handoffWritten(note: clean, gitSnapshot: repoStatus?.snapshot))
            ledger = await store.currentState()
            recomputeDerived()
        } catch {}
    }

    public func recordHelpEvent(reason: String) async {
        _ = try? await store.append(payload: .helpCounted(reason: reason))
        ledger = await store.currentState()
    }

    public func searchAskEcho(query: String) async {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        askLLMSummary = nil
        secondBrainSearchHits = []
        secondBrainMemoryHits = []
        askResults = await store.askEcho(query: clean)

        guard clean.count >= 2 else { return }
        let needLLM = isCustomLLMReady && !pastJudgedEchoes.isEmpty
        let needBrain = isSecondBrainReady
        guard needLLM || needBrain else { return }

        isAskingLLM = true
        defer { isAskingLLM = false }

        async let llmSynthesisTask: LLMAskSynthesis? = needLLM
            ? customLLM.askPastEchoes(query: clean, pastEchoes: pastJudgedEchoes, config: llmConfig, apiKey: llmAPIKey)
            : nil
        async let brainSearchTask: [SecondBrainSearchHit] = needBrain
            ? secondBrain.search(query: clean, limit: 5, config: secondBrainConfig, token: secondBrainToken)
            : []
        async let brainMemoryTask: [SecondBrainMemoryItem] = needBrain
            ? secondBrain.recallMemories(query: clean, limit: 4, config: secondBrainConfig, token: secondBrainToken)
            : []

        let (synthesis, bHits, bMems) = await (llmSynthesisTask, brainSearchTask, brainMemoryTask)
        secondBrainSearchHits = bHits
        secondBrainMemoryHits = bMems

        if let synthesis {
            askLLMSummary = synthesis.answerSummary
            var existingIds = Set(askResults.map(\.id))
            for id in synthesis.matchedEchoIds where !existingIds.contains(id) {
                if let echo = ledger.echoes[id] {
                    existingIds.insert(id)
                    askResults.append(AskEchoHit(
                        id: echo.id,
                        createdAt: echo.createdAt,
                        rawText: echo.rawText,
                        topic: echo.topic,
                        kind: echo.kind,
                        judgment: echo.latestJudgment?.judgment,
                        score: 90
                    ))
                }
            }
        }
    }

    public func exportFullArchive() async -> URL? {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("Echo_Export_\(stamp)", isDirectory: true)
        if let url = try? await store.exportOpenArchive(to: dest) {
            lastExportURL = url
            return url
        }
        return nil
    }

    /// 将完整导出目录（README.md + events.jsonl + echoes/*.md + media/*）通过系统 NSFileCoordinator(.forUploading) 打包为单一 .zip 供 iOS ShareLink 完整导出
    public func exportFullArchiveZip() async -> URL? {
        guard let folderURL = await exportFullArchive() else { return nil }
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        var zippedCopy: URL? = nil
        coordinator.coordinate(readingItemAt: folderURL, options: [.forUploading], error: &coordError) { zipURL in
            let target = FileManager.default.temporaryDirectory.appendingPathComponent("\(folderURL.lastPathComponent).zip")
            try? FileManager.default.removeItem(at: target)
            if (try? FileManager.default.copyItem(at: zipURL, to: target)) != nil {
                zippedCopy = target
            }
        }
        return zippedCopy ?? folderURL
    }

    // MARK: - Mac 授权仓库管理（P0-07 修复：严格成对释放安全作用域资源句柄并回写过期书签）

    public func registerRepo(url: URL, bookmarkData: Data? = nil) async {
        var repos = await store.loadRepos()
        let snap = gitReader.readSnapshot(at: url)
        let repoId = snap?.repoHash ?? url.standardizedFileURL.path
        let entry = RegisteredRepo(
            id: repoId,
            displayName: url.lastPathComponent,
            path: url.standardizedFileURL.path,
            bookmarkData: bookmarkData,
            lastActiveAt: snap?.lastCommitDate ?? Date()
        )
        repos.removeAll { $0.id == repoId || $0.path == entry.path }
        repos.insert(entry, at: 0)
        try? await store.saveRepos(repos)
        await refreshRepos()
    }

    public func refreshRepos() async {
        var repos = await store.loadRepos()
        let notes = contextNotes
        var list: [RepoLiveStatus] = []
        var didUpdateStaleBookmark = false
        let now = Date()

        for index in repos.indices {
            let repo = repos[index]
            let (snap, span, refreshedBookmark): (GitSnapshot?, Double?, Data?) = withSecurityScopedURL(for: repo) { url, updatedBookmark in
                let s = gitReader.readSnapshot(at: url)
                let sp = gitReader.readCommitSpanDays(at: url)
                return (s, sp, updatedBookmark)
            }
            if let refreshedBookmark {
                repos[index].bookmarkData = refreshedBookmark
                didUpdateStaleBookmark = true
            }
            let lastDate = snap?.lastCommitDate ?? repo.lastActiveAt ?? now
            let days = max(0, Int(now.timeIntervalSince(lastDate) / 86400.0))
            let matchedNote = notes.first {
                if case let .onRepoReturn(hash, name) = $0.trigger {
                    return hash == repo.id || name == repo.displayName
                }
                return false
            }
            list.append(RepoLiveStatus(
                id: repo.id,
                repo: repos[index],
                snapshot: snap,
                branchSpanDays: span,
                dormantNote: matchedNote,
                daysSinceActive: days
            ))
        }

        if didUpdateStaleBookmark {
            try? await store.saveRepos(repos)
        }
        repoStatuses = list.sorted { $0.daysSinceActive < $1.daysSinceActive }
    }

    /// 严格作用域闭环：确保每次 startAccessingSecurityScopedResource 都有对称 stopAccessing
    public func withSecurityScopedURL<T>(
        for repo: RegisteredRepo,
        body: (URL, Data?) -> T
    ) -> T {
        #if os(macOS)
        if let data = repo.bookmarkData {
            var isStale = false
            if let resolved = try? URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            ) {
                let accessed = resolved.startAccessingSecurityScopedResource()
                defer {
                    if accessed { resolved.stopAccessingSecurityScopedResource() }
                }
                var newBookmark: Data? = nil
                if isStale {
                    newBookmark = try? resolved.bookmarkData(
                        options: [.withSecurityScope],
                        includingResourceValuesForKeys: nil,
                        relativeTo: nil
                    )
                }
                return body(resolved, newBookmark)
            }
        }
        #endif
        return body(URL(fileURLWithPath: repo.path), nil)
    }

    public func seedRealisticSampleJourney() async {
        let now = Date()
        _ = await sealEcho(
            text: "感觉这次支付网关的重构两周肯定搞定，Webhook 幂等逻辑其实很清楚。",
            kind: .estimate,
            trigger: .onDate(now.addingTimeInterval(-60)),
            topic: "重构支付网关",
            confidence: .medium,
            stakeText: "如果又超期，周五复盘完请自己喝一杯手冲",
            estimatedDays: 14,
            source: "sample"
        )
        _ = await sealEcho(
            text: "担心下周发 TestFlight 大家用两天就卸掉了，尤其怕没人愿意设第一条回声。",
            kind: .worry,
            trigger: .onDate(now.addingTimeInterval(86400 * 6)),
            topic: "TestFlight 留存担心",
            confidence: .low,
            source: "sample"
        )
        _ = await sealEcho(
            text: "这次决定坚持本地优先加私有加密同步，不自建服务器。",
            kind: .decision,
            trigger: .onDate(now.addingTimeInterval(86400 * 28)),
            topic: "本地优先架构拍板",
            confidence: .high,
            agentReadable: true,
            source: "sample"
        )
    }

    // MARK: - 幂等每日通知重算（P1-05 修复：同日取最早到期时刻，绝不后发覆盖早间提醒）

    public func requestNotificationPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    public func reconcileNotifications() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests()
        let dailyIds = pending.map(\.identifier).filter { $0.hasPrefix("echo-daily-") }
        center.removePendingNotificationRequests(withIdentifiers: dailyIds)

        let now = Date()
        var earliestByDay: [String: Date] = [:]
        for echo in inTransitEchoes {
            guard case let .onDate(target) = echo.trigger, target > now else { continue }
            let key = Self.dayKey(target)
            if let existing = earliestByDay[key] {
                if target < existing { earliestByDay[key] = target }
            } else {
                earliestByDay[key] = target
            }
        }

        for (day, earliestDate) in earliestByDay.sorted(by: { $0.value < $1.value }).prefix(32) {
            let content = UNMutableNotificationContent()
            content.title = "回声"
            content.body = "过去的你有一句话回来了。"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: max(5, earliestDate.timeIntervalSinceNow),
                repeats: false
            )
            let req = UNNotificationRequest(identifier: "echo-daily-\(day)", content: content, trigger: trigger)
            try? await center.add(req)
        }
    }

    private func scheduleDemoNotification(echoId: UUID, returnDate: Date) async {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "回声"
        content.body = "刚才留下的 45 秒体验回声回来了。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: max(5, returnDate.timeIntervalSinceNow),
            repeats: false
        )
        let req = UNNotificationRequest(identifier: "echo-demo-\(echoId.uuidString)", content: content, trigger: trigger)
        try? await center.add(req)
    }

    private func recomputeDerived() {
        mirror = mirrorCalc.compute(from: ledger)
        rank = rankCalc.compute(from: ledger)
        upcomingMilestones = EchoMilestoneFinder.upcoming(in: ledger)
    }

    private func checkResonanceIfEligible(text: String, excluding: UUID?) async {
        guard isResonanceEligible else { return }
        let todayKey = Self.dayKey(Date())
        if UserDefaults.standard.string(forKey: "echo.lastResonanceDay") == todayKey {
            return
        }
        if let hit = await store.detectResonance(forNewText: text, excludingEchoId: excluding) {
            activeResonance = ResonanceBanner(targetEchoId: hit.echoId, daysRemaining: hit.daysRemaining)
            UserDefaults.standard.set(todayKey, forKey: "echo.lastResonanceDay")
        }
    }

    /// 从暗房照片字节提取 3 个代表性主色 Hex（仅作 3x1 极小降采样，耗时 <2ms，绝不泄漏原图像素）
    private static func extractDominantPalette3(from data: Data) -> [String] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return ["#8A7E72", "#C9A679", "#3B3733"]
        }
        var pixels = [UInt8](repeating: 0, count: 3 * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &pixels,
            width: 3,
            height: 1,
            bitsPerComponent: 8,
            bytesPerRow: 3 * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return ["#8A7E72", "#C9A679", "#3B3733"]
        }
        ctx.interpolationQuality = .medium
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: 3, height: 1))
        var result: [String] = []
        for i in 0..<3 {
            let r = pixels[i * 4]
            let g = pixels[i * 4 + 1]
            let b = pixels[i * 4 + 2]
            result.append(String(format: "#%02X%02X%02X", r, g, b))
        }
        return result
    }

    private static func date(of trigger: ReturnTrigger) -> Date? {
        if case let .onDate(d) = trigger { return d }
        return nil
    }

    private static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    nonisolated public static func friendlyDateLabel(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return "今天" }
        if cal.isDateInTomorrow(date) { return "明天" }
        let days = Int(ceil(date.timeIntervalSinceNow / 86400.0))
        let m = cal.component(.month, from: date)
        let d = cal.component(.day, from: date)
        if days <= 7 { return "\(max(1, days)) 天后 · \(m)月\(d)日" }
        return "\(m)月\(d)日"
    }
}
