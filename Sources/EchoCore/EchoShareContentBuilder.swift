import Foundation

public struct TeaserSealCardData: Sendable, Equatable {
    public let serialCode: String
    public let safeTopic: String
    public let revealDateLabel: String
    public let kind: EchoKind
    public let hasStake: Bool
}

public struct WeeklyVersionCardData: Sendable, Equatable {
    public let versionTag: String
    public let added: [String]
    public let fixed: [String]
    public let dropped: [String]
    public let reconsidered: [String]
}

/// 所有外发分享卡片的统一脱敏构造器（强制经过 PrivacyRedactor，杜绝主题与小注泄密）
public struct EchoShareContentBuilder: Sendable {
    private let redactor: PrivacyRedactor

    public init(knownPersonNames: [String] = []) {
        self.redactor = PrivacyRedactor(knownPersonNames: knownPersonNames)
    }

    public func buildTeaserSeal(for echo: EchoProjection, serialNumber: Int) -> TeaserSealCardData {
        let safeTopic = redactor.redact(echo.topic).redactedText
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy.MM.dd"
        let dateLabel: String
        if case let .onDate(d) = echo.trigger {
            dateLabel = formatter.string(from: d)
        } else {
            dateLabel = "待情境触发"
        }
        return TeaserSealCardData(
            serialCode: String(format: "#%03d", max(1, serialNumber)),
            safeTopic: safeTopic,
            revealDateLabel: dateLabel,
            kind: echo.kind,
            hasStake: (echo.stakeText?.isEmpty == false)
        )
    }

    public func buildWeeklyVersionCard(
        weekTag: String,
        selectedJudgedEchoes: [EchoProjection],
        manualAdded: [String] = []
    ) -> WeeklyVersionCardData {
        var added = manualAdded.map { redactor.redact($0).redactedText }
        var fixed: [String] = []
        var dropped: [String] = []
        var reconsidered: [String] = []

        for echo in selectedJudgedEchoes {
            let safeTopic = redactor.redact(echo.topic).redactedText
            let safeReflection = echo.latestJudgment?.reflection.map { redactor.redact($0).redactedText }
            let summaryLine = safeReflection.map { "\(safeTopic)：\($0)" } ?? safeTopic

            switch echo.latestJudgment?.judgment {
            case .hit:
                if echo.kind == .commitment {
                    fixed.append(summaryLine)
                } else {
                    added.append(summaryLine)
                }
            case .miss:
                reconsidered.append(summaryLine)
            case .worldChanged:
                dropped.append(summaryLine)
            case .insufficient, nil:
                break
            }
        }

        return WeeklyVersionCardData(
            versionTag: weekTag,
            added: added,
            fixed: fixed,
            dropped: dropped,
            reconsidered: reconsidered
        )
    }
}
