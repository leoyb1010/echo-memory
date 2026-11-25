import Foundation

public enum EchoKind: String, Codable, Sendable, CaseIterable {
    case prediction = "预言"
    case estimate = "估时"
    case commitment = "承诺"
    case worry = "担心"
    case decision = "决定"
    case question = "问题"
    case note = "留言"
}

public enum ConfidenceTier: String, Codable, Sendable, CaseIterable {
    case low = "有点把握"
    case medium = "挺有把握"
    case high = "非常确定"
}

public enum EchoJudgment: String, Codable, Sendable, CaseIterable {
    case hit = "成立"
    case miss = "不成立"
    case insufficient = "证据不足"
    case worldChanged = "世界变了"

    public var badgeGlyph: String {
        switch self {
        case .hit: return "●"
        case .miss: return "○"
        case .insufficient: return "◌"
        case .worldChanged: return "◇"
        }
    }
}

public enum ReturnTrigger: Codable, Sendable, Equatable {
    case onDate(Date)
    case onRepoReturn(repoHash: String, repoDisplayName: String)
    case onPersonMeet(personAlias: String)
    case unscheduled
}

public enum EchoDateCalculator {
    /// 统一夜航跨零点计算：00:00–08:59 指向当天 09:30；09:00–23:59 指向次日 09:30
    public static func nextMorningNineThirty(from date: Date = Date(), calendar: Calendar = .current) -> Date {
        let hour = calendar.component(.hour, from: date)
        let baseDay = hour >= 9
            ? (calendar.date(byAdding: .day, value: 1, to: date) ?? date)
            : date
        return calendar.date(bySettingHour: 9, minute: 30, second: 0, of: baseDay) ?? baseDay
    }
}

public struct GitSnapshot: Codable, Sendable, Equatable {
    public let repoHash: String
    public let repoName: String
    public let branchName: String
    public let lastCommitShort: String
    public let lastCommitDate: Date?
    public let lastCommitSummary: String?
    public let dirtyFileCount: Int

    public init(
        repoHash: String,
        repoName: String,
        branchName: String,
        lastCommitShort: String,
        lastCommitDate: Date? = nil,
        lastCommitSummary: String? = nil,
        dirtyFileCount: Int = 0
    ) {
        self.repoHash = repoHash
        self.repoName = repoName
        self.branchName = branchName
        self.lastCommitShort = lastCommitShort
        self.lastCommitDate = lastCommitDate
        self.lastCommitSummary = lastCommitSummary
        self.dirtyFileCount = dirtyFileCount
    }
}

public struct JudgmentRecord: Codable, Sendable, Equatable {
    public let eventId: UUID
    public let deviceId: String
    public let judgedAt: Date
    public let judgment: EchoJudgment
    public let reflection: String?
    public let actualDurationDays: Double?

    public init(
        eventId: UUID,
        deviceId: String,
        judgedAt: Date,
        judgment: EchoJudgment,
        reflection: String? = nil,
        actualDurationDays: Double? = nil
    ) {
        self.eventId = eventId
        self.deviceId = deviceId
        self.judgedAt = judgedAt
        self.judgment = judgment
        self.reflection = reflection
        self.actualDurationDays = actualDurationDays
    }
}

public struct MomentMetadata: Sendable, Equatable {
    public let date: Date
    public let text: String
    public let palette3: [String]?
    public let envelope24: [Float]?
    public let photoRelativePath: String?
    public let audioRelativePath: String?
}

public enum EchoEventPayload: Codable, Sendable, Equatable {
    case momentCreated(
        momentId: UUID,
        rawText: String,
        source: String,
        palette3: [String]?,
        envelope24: [Float]?,
        photoRelativePath: String? = nil,
        audioRelativePath: String? = nil
    )
    case echoSealed(
        echoId: UUID,
        momentId: UUID,
        kind: EchoKind,
        trigger: ReturnTrigger,
        topic: String,
        confidence: ConfidenceTier?,
        stakeText: String?,
        isOvernight: Bool,
        isOnboardingDemo: Bool,
        estimatedDays: Double?,
        agentReadable: Bool = false
    )
    case echoRescheduled(echoId: UUID, newDate: Date)
    case echoDeferredToMobile(echoId: UUID, until: Date)
    case echoOpened(echoId: UUID, openedEarly: Bool, currentViewBeforeOpen: String?)
    case echoJudged(
        echoId: UUID,
        judgment: EchoJudgment,
        reflection: String?,
        actualDurationDays: Double?
    )
    case echoContinued(newEchoId: UUID, previousEchoId: UUID)
    case stanceFlipped(earlierMomentId: UUID, laterMomentId: UUID, confirmedFlip: Bool)
    case handoffWritten(note: String, gitSnapshot: GitSnapshot?)
    case helpCounted(reason: String)
}

public struct EchoEventEnvelope: Codable, Sendable, Equatable, Identifiable {
    public let id: UUID
    public let deviceId: String
    public let localSeq: Int
    public let timestamp: Date
    public let payload: EchoEventPayload

    public init(
        id: UUID = UUID(),
        deviceId: String,
        localSeq: Int,
        timestamp: Date = Date(),
        payload: EchoEventPayload
    ) {
        self.id = id
        self.deviceId = deviceId
        self.localSeq = localSeq
        self.timestamp = timestamp
        self.payload = payload
    }
}

public struct EchoProjection: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let momentId: UUID
    public let createdAt: Date
    public let rawText: String
    public var palette3: [String]?
    public var envelope24: [Float]?
    public var photoRelativePath: String?
    public var audioRelativePath: String?
    public var kind: EchoKind
    public var trigger: ReturnTrigger
    public var topic: String
    public var confidence: ConfidenceTier?
    public var stakeText: String?
    public var isOvernight: Bool
    public var isOnboardingDemo: Bool
    public var estimatedDays: Double?
    public var agentReadable: Bool
    public var rescheduleCount: Int
    public var deferredOnMacUntil: Date?
    public var openedAt: Date?
    public var openedEarly: Bool
    public var currentViewBeforeOpen: String?
    public var judgmentHistory: [JudgmentRecord]
    public var previousEchoId: UUID?

    public init(
        id: UUID,
        momentId: UUID,
        createdAt: Date,
        rawText: String,
        palette3: [String]? = nil,
        envelope24: [Float]? = nil,
        photoRelativePath: String? = nil,
        audioRelativePath: String? = nil,
        kind: EchoKind,
        trigger: ReturnTrigger,
        topic: String,
        confidence: ConfidenceTier? = nil,
        stakeText: String? = nil,
        isOvernight: Bool = false,
        isOnboardingDemo: Bool = false,
        estimatedDays: Double? = nil,
        agentReadable: Bool = false,
        rescheduleCount: Int = 0,
        deferredOnMacUntil: Date? = nil,
        openedAt: Date? = nil,
        openedEarly: Bool = false,
        currentViewBeforeOpen: String? = nil,
        judgmentHistory: [JudgmentRecord] = [],
        previousEchoId: UUID? = nil
    ) {
        self.id = id
        self.momentId = momentId
        self.createdAt = createdAt
        self.rawText = rawText
        self.palette3 = palette3
        self.envelope24 = envelope24
        self.photoRelativePath = photoRelativePath
        self.audioRelativePath = audioRelativePath
        self.kind = kind
        self.trigger = trigger
        self.topic = topic
        self.confidence = confidence
        self.stakeText = stakeText
        self.isOvernight = isOvernight
        self.isOnboardingDemo = isOnboardingDemo
        self.estimatedDays = estimatedDays
        self.agentReadable = agentReadable
        self.rescheduleCount = rescheduleCount
        self.deferredOnMacUntil = deferredOnMacUntil
        self.openedAt = openedAt
        self.openedEarly = openedEarly
        self.currentViewBeforeOpen = currentViewBeforeOpen
        self.judgmentHistory = judgmentHistory
        self.previousEchoId = previousEchoId
    }

    public var latestJudgment: JudgmentRecord? {
        judgmentHistory.sorted { $0.judgedAt < $1.judgedAt }.last
    }

    public var isSealedInTransit: Bool {
        openedAt == nil && latestJudgment == nil
    }
}

public struct EchoLedgerState: Sendable {
    public private(set) var seenEventIds: Set<UUID> = []
    public private(set) var rawMoments: [UUID: MomentMetadata] = [:]
    public private(set) var echoes: [UUID: EchoProjection] = [:]
    public private(set) var latestHandoff: (date: Date, note: String, git: GitSnapshot?)?
    public private(set) var confirmedStanceFlips: [(earlier: UUID, later: UUID, date: Date)] = []
    public private(set) var northStarHelpCount: Int = 0
    public private(set) var earliestEventDate: Date? = nil

    public init() {}

    /// 幂等并集合并（遵循时间戳 → 同设备 localSeq → 因果事件序 → UUID 确定性排序，彻底杜绝同秒回放倒置）
    public mutating func apply(_ events: [EchoEventEnvelope]) {
        let sorted = events.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp {
                return lhs.timestamp < rhs.timestamp
            }
            if lhs.deviceId == rhs.deviceId && lhs.localSeq != rhs.localSeq {
                return lhs.localSeq < rhs.localSeq
            }
            let lRank = Self.causalRank(lhs.payload)
            let rRank = Self.causalRank(rhs.payload)
            if lRank != rRank {
                return lRank < rRank
            }
            return lhs.id.uuidString < rhs.id.uuidString
        }

        for event in sorted where !seenEventIds.contains(event.id) {
            seenEventIds.insert(event.id)
            if earliestEventDate == nil || event.timestamp < earliestEventDate! {
                earliestEventDate = event.timestamp
            }

            switch event.payload {
            case let .momentCreated(momentId, rawText, _, palette3, envelope24, photoPath, audioPath):
                rawMoments[momentId] = MomentMetadata(
                    date: event.timestamp,
                    text: rawText,
                    palette3: palette3,
                    envelope24: envelope24,
                    photoRelativePath: photoPath,
                    audioRelativePath: audioPath
                )

            case let .echoSealed(
                echoId, momentId, kind, trigger, topic,
                confidence, stakeText, isOvernight, isOnboardingDemo, estimatedDays, agentReadable
            ):
                let meta = rawMoments[momentId]
                echoes[echoId] = EchoProjection(
                    id: echoId,
                    momentId: momentId,
                    createdAt: meta?.date ?? event.timestamp,
                    rawText: meta?.text ?? "",
                    palette3: meta?.palette3,
                    envelope24: meta?.envelope24,
                    photoRelativePath: meta?.photoRelativePath,
                    audioRelativePath: meta?.audioRelativePath,
                    kind: kind,
                    trigger: trigger,
                    topic: topic,
                    confidence: confidence,
                    stakeText: stakeText,
                    isOvernight: isOvernight,
                    isOnboardingDemo: isOnboardingDemo,
                    estimatedDays: estimatedDays,
                    agentReadable: agentReadable
                )

            case let .echoRescheduled(echoId, newDate):
                guard var item = echoes[echoId] else { continue }
                item.trigger = .onDate(newDate)
                item.rescheduleCount += 1
                echoes[echoId] = item

            case let .echoDeferredToMobile(echoId, until):
                guard var item = echoes[echoId] else { continue }
                item.deferredOnMacUntil = until
                echoes[echoId] = item

            case let .echoOpened(echoId, openedEarly, currentView):
                guard var item = echoes[echoId] else { continue }
                item.openedAt = event.timestamp
                item.openedEarly = openedEarly
                if let currentView, !currentView.isEmpty {
                    item.currentViewBeforeOpen = currentView
                }
                echoes[echoId] = item

            case let .echoJudged(echoId, judgment, reflection, actualDurationDays):
                guard var item = echoes[echoId] else { continue }
                let record = JudgmentRecord(
                    eventId: event.id,
                    deviceId: event.deviceId,
                    judgedAt: event.timestamp,
                    judgment: judgment,
                    reflection: reflection,
                    actualDurationDays: actualDurationDays
                )
                item.judgmentHistory.append(record)
                echoes[echoId] = item
                if !item.isOnboardingDemo {
                    northStarHelpCount += 1
                }

            case let .echoContinued(newEchoId, previousEchoId):
                guard var item = echoes[newEchoId] else { continue }
                item.previousEchoId = previousEchoId
                echoes[newEchoId] = item

            case let .stanceFlipped(earlier, later, confirmed):
                if confirmed {
                    confirmedStanceFlips.append((earlier, later, event.timestamp))
                }

            case let .handoffWritten(note, git):
                latestHandoff = (event.timestamp, note, git)

            case .helpCounted:
                northStarHelpCount += 1
            }
        }
    }

    private static func causalRank(_ payload: EchoEventPayload) -> Int {
        switch payload {
        case .momentCreated: return 0
        case .echoSealed: return 1
        case .echoContinued: return 2
        case .echoRescheduled, .echoDeferredToMobile: return 3
        case .echoOpened: return 4
        case .echoJudged: return 5
        case .stanceFlipped: return 6
        case .handoffWritten, .helpCounted: return 7
        }
    }

    public func renderMarkdown(for echoId: UUID) -> String? {
        guard let item = echoes[echoId] else { return nil }
        let iso = ISO8601DateFormatter()
        var lines: [String] = [
            "---",
            "id: \(item.id.uuidString)",
            "kind: \(item.kind.rawValue)",
            "topic: \(item.topic)",
            "created_at: \(iso.string(from: item.createdAt))",
            "sealed_in_transit: \(item.isSealedInTransit)",
            "agent_readable: \(item.agentReadable)"
        ]
        if let conf = item.confidence {
            lines.append("confidence: \(conf.rawValue)")
        }
        if let stake = item.stakeText {
            lines.append("stake: \(stake)")
        }
        if let prev = item.previousEchoId {
            lines.append("previous_echo_id: \(prev.uuidString)")
        }
        lines.append("---")
        lines.append("")
        lines.append("## 当时的原话")
        lines.append("> \(item.rawText)")
        if let view = item.currentViewBeforeOpen {
            lines.append("")
            lines.append("## 开封前的看法")
            lines.append(view)
        }
        if let latest = item.latestJudgment {
            lines.append("")
            lines.append("## 判定：\(latest.judgment.badgeGlyph) \(latest.judgment.rawValue)")
            if let reflection = latest.reflection {
                lines.append("- 沉淀：\(reflection)")
            }
            if item.judgmentHistory.count > 1 {
                lines.append("- 多端判定历史：共 \(item.judgmentHistory.count) 条记录（已完整保留）")
            }
        }
        return lines.joined(separator: "\n")
    }
}
