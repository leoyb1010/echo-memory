import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

/// 双层端侧顺手钩顾问：
/// 第 1 层：0ms 确定性 QuickHookParser（全机型保底，永不卡顿）
/// 第 2 层：iOS 26+/27 & macOS 26+/27 Apple 端侧 FoundationModels 结构化增强（≤3.5s 超时自动放弃，绝不篡改隔夜 09:30）
public struct OnDeviceHookAdvisor: Sendable {
    private let deterministic = QuickHookParser()

    public init() {}

    public func fastProposal(for text: String, now: Date = Date()) -> QuickHookProposal? {
        deterministic.propose(for: text, now: now)
    }

    public func enhancedProposal(for text: String, now: Date = Date()) async -> QuickHookProposal? {
        let baseline = deterministic.propose(for: text, now: now)
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 6 else { return baseline }

        #if canImport(FoundationModels)
        if #available(iOS 26.0, macOS 26.0, *) {
            if let enhanced = await runFoundationModelWithTimeout(text: trimmed, now: now, fallback: baseline) {
                return enhanced
            }
        }
        #endif
        return baseline
    }

    #if canImport(FoundationModels)
    @available(iOS 26.0, macOS 26.0, *)
    @Generable
    struct StructuredHookExtraction: Sendable {
        @Guide(description: "是否包含值得设回声的预言、估时、承诺、担心或决定")
        var shouldPropose: Bool

        @Guide(description: "类型之一：预言、估时、承诺、担心、决定、问题")
        var kindLabel: String

        @Guide(description: "建议多少天后回来，范围 1 到 90 的整数；若适合明早看则填 1")
        var suggestedDays: Int

        @Guide(description: "极简 4 到 8 个字的中性主题，绝不要剧透具体预测结论，也绝不包含人名")
        var topic: String
    }

    @available(iOS 26.0, macOS 26.0, *)
    private func runFoundationModelWithTimeout(
        text: String,
        now: Date,
        fallback: QuickHookProposal?
    ) async -> QuickHookProposal? {
        guard SystemLanguageModel.default.availability == .available else {
            return fallback
        }

        return await withTaskGroup(of: QuickHookProposal?.self) { group in
            group.addTask {
                do {
                    let session = LanguageModelSession(
                        instructions: """
                        你是「回声」的端侧分类助手。只从用户这一句话里识别是否包含判断、估时、承诺、担心或决定。
                        严格克制：纯流水账或转述他人时不提议（shouldPropose = false）。
                        主题必须简短中性，不含人名、不含结论剧透。
                        """
                    )
                    let response = try await session.respond(
                        to: "用户刚才说：「\(text)」",
                        generating: StructuredHookExtraction.self
                    )
                    let extracted = response.content
                    guard extracted.shouldPropose else { return fallback }

                    let mappedKind = EchoKind(rawValue: extracted.kindLabel) ?? fallback?.kind ?? .prediction
                    let clampedDays = max(1, min(90, extracted.suggestedDays))
                    let calendar = Calendar.current
                    let hour = calendar.component(.hour, from: now)
                    let isNightWindow = (hour >= 22 || hour < 3)

                    let safeTopic = PrivacyRedactor().redact(extracted.topic).redactedText
                    let resolvedTopic = safeTopic.isEmpty
                        ? (fallback?.suggestedTopic ?? deterministic.extractNonSpoilerTopic(from: text, kind: mappedKind, date: now))
                        : safeTopic

                    // P1-04 修复：严禁将隔夜回声（明早 09:30）覆盖为次日深夜 23:30
                    if let fb = fallback, fb.isOvernightSuggestion || (isNightWindow && clampedDays == 1) {
                        let morning = fb.isOvernightSuggestion ? fb.returnDate : EchoDateCalculator.nextMorningNineThirty(from: now, calendar: calendar)
                        let m = calendar.component(.month, from: morning)
                        let d = calendar.component(.day, from: morning)
                        return QuickHookProposal(
                            kind: mappedKind,
                            returnDate: morning,
                            displayDateLabel: "明早 09:30 · \(m)月\(d)日",
                            isOvernightSuggestion: true,
                            estimatedDays: fb.estimatedDays,
                            suggestedTopic: resolvedTopic
                        )
                    }

                    let targetDate = calendar.date(byAdding: .day, value: clampedDays, to: now) ?? now
                    let m = calendar.component(.month, from: targetDate)
                    let d = calendar.component(.day, from: targetDate)

                    return QuickHookProposal(
                        kind: mappedKind,
                        returnDate: targetDate,
                        displayDateLabel: "\(clampedDays) 天后 · \(m)月\(d)日",
                        isOvernightSuggestion: false,
                        estimatedDays: mappedKind == .estimate ? Double(clampedDays) : fallback?.estimatedDays,
                        suggestedTopic: resolvedTopic
                    )
                } catch {
                    return fallback
                }
            }

            group.addTask {
                try? await Task.sleep(nanoseconds: 3_500_000_000)
                return fallback
            }

            let first = await group.next() ?? fallback
            group.cancelAll()
            return first
        }
    }
    #endif
}
