import AppIntents
import EchoCore
import Foundation
import UserNotifications

/// iOS 27 / macOS 27 原生 App Intents（P1-05 修复：精准采用顺手钩解析日期、调度通知并发送 Darwin 通知让前台重载）
public struct SealEchoIntent: AppIntent {
    public static let title: LocalizedStringResource = "留一声回声给未来"
    public static let description = IntentDescription("快速对未来的自己说一句话，自动识别时间并写入本地回声事件流。")
    public static let openAppWhenRun: Bool = false

    @Parameter(title: "想对未来说的话")
    public var statement: String

    @Parameter(title: "几天后回来（留空则自动识别）", default: nil)
    public var daysLater: Int?

    public init() {}

    public init(statement: String, daysLater: Int? = nil) {
        self.statement = statement
        self.daysLater = daysLater
    }

    public func perform() async throws -> some IntentResult & ProvidesDialog {
        let store = EchoEventStore(directoryURL: EchoAppModel.defaultSharedDirectory())
        _ = try? await store.load()

        let now = Date()
        let parser = QuickHookParser()
        let proposal = parser.propose(for: statement, now: now)

        let targetDate: Date
        let isOvernight: Bool
        if let explicitDays = daysLater, explicitDays > 0 {
            targetDate = Calendar.current.date(byAdding: .day, value: explicitDays, to: now) ?? now
            isOvernight = false
        } else if let prop = proposal {
            targetDate = prop.returnDate
            isOvernight = prop.isOvernightSuggestion
        } else {
            targetDate = Calendar.current.date(byAdding: .day, value: 3, to: now) ?? now
            isOvernight = false
        }

        let kind = proposal?.kind ?? .prediction
        let topic = proposal?.suggestedTopic ?? parser.extractNonSpoilerTopic(from: statement, kind: kind, date: now)

        let momentId = UUID()
        let echoId = UUID()
        _ = try await store.append(payload: .momentCreated(
            momentId: momentId,
            rawText: statement,
            source: "app_intent",
            palette3: nil,
            envelope24: nil
        ))
        _ = try await store.append(payload: .echoSealed(
            echoId: echoId,
            momentId: momentId,
            kind: kind,
            trigger: .onDate(targetDate),
            topic: topic,
            confidence: nil,
            stakeText: nil,
            isOvernight: isOvernight,
            isOnboardingDemo: false,
            estimatedDays: kind == .estimate ? max(0.5, targetDate.timeIntervalSince(now) / 86400.0) : nil
        ))

        // 调度本地通知（不含原话正文）
        let content = UNMutableNotificationContent()
        content.title = "回声"
        content.body = "过去的你有一句话回来了。"
        content.sound = .default
        let c = Calendar.current.dateComponents([.year, .month, .day], from: targetDate)
        let dayKey = "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
        let req = UNNotificationRequest(
            identifier: "echo-daily-\(dayKey)",
            content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: max(5, targetDate.timeIntervalSinceNow), repeats: false)
        )
        try? await UNUserNotificationCenter.current().add(req)

        // 通知前台 App 重载事件流
        let notifyName = CFNotificationName("app.echo.memory.storeUpdated" as CFString)
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), notifyName, nil, nil, true)

        let label = EchoAppModel.friendlyDateLabel(targetDate)
        return .result(dialog: "已封存。它会在 \(label) 回来找你。")
    }
}

public struct EchoAppShortcuts: AppShortcutsProvider {
    public static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SealEchoIntent(),
            phrases: [
                "用 \(.applicationName) 留一句回声",
                "对 \(.applicationName) 说一句话"
            ],
            shortTitle: "留一声回声",
            systemImageName: "dot.radiowaves.left.and.right"
        )
    }
}
