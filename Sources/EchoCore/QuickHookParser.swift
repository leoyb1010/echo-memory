import Foundation

public struct QuickHookProposal: Sendable, Equatable {
    public let kind: EchoKind
    public let returnDate: Date
    public let displayDateLabel: String
    public let isOvernightSuggestion: Bool
    public let estimatedDays: Double?
    public let suggestedTopic: String
}

/// 0ms 确定性「顺手钩」解析引擎（全机型保底 + 完整中文数词/周几消歧/NSDataDetector + 无剧透主题 + 夜航跨零点一致）
public struct QuickHookParser: Sendable {
    public let consecutiveDismissLimit: Int

    public init(consecutiveDismissLimit: Int = 5) {
        self.consecutiveDismissLimit = consecutiveDismissLimit
    }

    public func isAutoCollapsed(consecutiveDismissCount: Int) -> Bool {
        consecutiveDismissCount >= consecutiveDismissLimit
    }

    public func propose(
        for text: String,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> QuickHookProposal? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else { return nil }

        let hour = calendar.component(.hour, from: now)
        let isNightDriftWindow = (hour >= 22 || hour < 3)

        // 1. 显式隔夜/明早关键词
        if trimmed.hasPrefix("明早：") || trimmed.hasPrefix("明早:") || trimmed.contains("明早再看") {
            let morning = EchoDateCalculator.nextMorningNineThirty(from: now, calendar: calendar)
            return QuickHookProposal(
                kind: .question,
                returnDate: morning,
                displayDateLabel: formatExplicitLabel(prefix: "明早 09:30", date: morning, calendar: calendar),
                isOvernightSuggestion: true,
                estimatedDays: 0.5,
                suggestedTopic: extractNonSpoilerTopic(from: trimmed, kind: .question, date: now, calendar: calendar)
            )
        }

        // 2. 识别显式日期 / 星期几 / 相对天数 / NSDataDetector
        let explicitTarget = parseExplicitTargetDate(in: trimmed, now: now, calendar: calendar)
        let parsedDays: Double? = explicitTarget?.days ?? parseDurationDays(in: trimmed)

        // 3. 识别意图类型
        let detectedKind = detectKind(in: trimmed, hasDuration: parsedDays != nil)

        // 4. 深夜夜航优先（22:00-03:00 情绪/冲动/灵感且无明确远期时间时）
        if isNightDriftWindow && parsedDays == nil && containsLateNightImpulseCue(trimmed) {
            let morning = EchoDateCalculator.nextMorningNineThirty(from: now, calendar: calendar)
            let k = detectedKind ?? .worry
            return QuickHookProposal(
                kind: k,
                returnDate: morning,
                displayDateLabel: formatExplicitLabel(prefix: "明早 09:30", date: morning, calendar: calendar),
                isOvernightSuggestion: true,
                estimatedDays: nil,
                suggestedTopic: extractNonSpoilerTopic(from: trimmed, kind: k, date: now, calendar: calendar)
            )
        }

        guard let kind = detectedKind else { return nil }

        let targetDate: Date
        let prefixLabel: String
        let finalDays: Double

        if let explicit = explicitTarget {
            targetDate = explicit.date
            prefixLabel = explicit.prefix
            finalDays = explicit.days
        } else {
            let daysToAdd: Double
            switch kind {
            case .estimate: daysToAdd = parsedDays ?? 3
            case .worry: daysToAdd = parsedDays ?? 7
            case .prediction: daysToAdd = parsedDays ?? 14
            case .commitment: daysToAdd = parsedDays ?? 3
            case .decision: daysToAdd = parsedDays ?? 30
            case .question: daysToAdd = parsedDays ?? 7
            case .note: return nil
            }
            finalDays = daysToAdd
            targetDate = calendar.date(byAdding: .second, value: Int(daysToAdd * 86400), to: now) ?? now
            prefixLabel = daysToAdd == floor(daysToAdd) ? "\(Int(daysToAdd)) 天后" : String(format: "%.1f 天后", daysToAdd)
        }

        return QuickHookProposal(
            kind: kind,
            returnDate: targetDate,
            displayDateLabel: formatExplicitLabel(prefix: prefixLabel, date: targetDate, calendar: calendar),
            isOvernightSuggestion: false,
            estimatedDays: kind == .estimate ? finalDays : nil,
            suggestedTopic: extractNonSpoilerTopic(from: trimmed, kind: kind, date: now, calendar: calendar)
        )
    }

    private func detectKind(in text: String, hasDuration: Bool) -> EchoKind? {
        let estimateCues = ["搞定", "做完", "写完", "上线", "重构", "开发", "修完", "工期", "能完", "收尾", "交付"]
        let worryCues = ["担心", "怕", "焦虑", "万一", "慌", "悬", "崩", "炸"]
        let commitmentCues = ["答应", "承诺", "一定给", "回复他", "回复她", "发给", "交稿"]
        let decisionCues = ["决定", "选了", "放弃", "改用", "不用", "拍板"]
        let predictionCues = ["赌", "猜", "预感", "肯定会", "一定会", "会涨", "会跌", "判断", "肯定"]

        if hasDuration && estimateCues.contains(where: { text.contains($0) }) {
            return .estimate
        }
        if worryCues.contains(where: { text.contains($0) }) {
            return .worry
        }
        if commitmentCues.contains(where: { text.contains($0) }) {
            return .commitment
        }
        if decisionCues.contains(where: { text.contains($0) }) {
            return .decision
        }
        if predictionCues.contains(where: { text.contains($0) }) {
            return .prediction
        }
        return nil
    }

    private func containsLateNightImpulseCue(_ text: String) -> Bool {
        let cues = ["想买", "辞职", "算了", "气死", "睡不着", "突然想到", "点子", "灵感", "纠结", "要不要"]
        return cues.contains { text.contains($0) }
    }

    /// 解析「明天 / 后天 / 大后天 / 本周末 / 下周X / 这周X」与系统 NSDataDetector
    private func parseExplicitTargetDate(
        in text: String,
        now: Date,
        calendar: Calendar
    ) -> (date: Date, prefix: String, days: Double)? {
        if text.contains("大后天") {
            let d = calendar.date(byAdding: .day, value: 3, to: now) ?? now
            return (d, "大后天", 3)
        }
        if text.contains("后天") {
            let d = calendar.date(byAdding: .day, value: 2, to: now) ?? now
            return (d, "后天", 2)
        }
        if text.contains("明天") {
            let d = calendar.date(byAdding: .day, value: 1, to: now) ?? now
            return (d, "明天", 1)
        }

        // 解析「下周X / 这周X / 本周X / 周X」（周日=1, 周一=2 ... 周六=7）
        let weekdayMap: [Character: Int] = ["日": 1, "天": 1, "一": 2, "二": 3, "三": 4, "四": 5, "五": 6, "六": 7]
        let wkPattern = #"(下周|这周|本周|周)([一二三四五六日天])"#
        if let regex = try? NSRegularExpression(pattern: wkPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let modRange = Range(match.range(at: 1), in: text),
           let dayRange = Range(match.range(at: 2), in: text),
           let targetChar = text[dayRange].first,
           let targetWeekday = weekdayMap[targetChar] {
            let mod = String(text[modRange])
            let currentWeekday = calendar.component(.weekday, from: now) // Sun=1, Mon=2..Sat=7
            // 转换为以周一为 1..周日为 7 的 ISO 序，彻底消除中国口语“周日说下周三”歧义
            let curISO = currentWeekday == 1 ? 7 : currentWeekday - 1
            let tgtISO = targetWeekday == 1 ? 7 : targetWeekday - 1

            let offsetDays: Int
            if mod == "下周" {
                offsetDays = (7 - curISO) + tgtISO
            } else {
                let diff = tgtISO - curISO
                offsetDays = diff > 0 ? diff : (diff + 7)
            }
            let targetDate = calendar.date(byAdding: .day, value: offsetDays, to: now) ?? now
            return (targetDate, "\(mod)\(targetChar)", Double(offsetDays))
        }

        // 系统 NSDataDetector 兜底（如「12月31日」「2027-01-15」）
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let matches = detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            if let firstDate = matches.first?.date, firstDate > now.addingTimeInterval(3600) {
                let days = max(1, ceil(firstDate.timeIntervalSince(now) / 86400.0))
                return (firstDate, "\(Int(days)) 天后", days)
            }
        }
        return nil
    }

    private func parseDurationDays(in text: String) -> Double? {
        if text.contains("半天") { return 0.5 }
        if text.contains("半个月") { return 15 }

        // 阿拉伯数字 + 单位
        let arabicPattern = #"(\d+(?:\.\d+)?)\s*(天|日|周|个?星期|个?月)"#
        if let regex = try? NSRegularExpression(pattern: arabicPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let numRange = Range(match.range(at: 1), in: text),
           let unitRange = Range(match.range(at: 2), in: text),
           let val = Double(text[numRange]) {
            let unit = String(text[unitRange])
            if unit == "天" || unit == "日" { return val }
            if unit.contains("周") || unit.contains("星期") { return val * 7 }
            if unit.contains("月") { return val * 30 }
        }

        // 中文数词（一至十、两、半）+ 单位
        let cnPattern = #"([一二两三四五六七八九十]+)\s*(天|日|周|个?星期|个?月)"#
        if let regex = try? NSRegularExpression(pattern: cnPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let numRange = Range(match.range(at: 1), in: text),
           let unitRange = Range(match.range(at: 2), in: text),
           let val = parseChineseNumber(String(text[numRange])) {
            let unit = String(text[unitRange])
            if unit == "天" || unit == "日" { return val }
            if unit.contains("周") || unit.contains("星期") { return val * 7 }
            if unit.contains("月") { return val * 30 }
        }
        return nil
    }

    private func parseChineseNumber(_ s: String) -> Double? {
        let digits: [Character: Int] = [
            "一": 1, "二": 2, "两": 2, "三": 3, "四": 4,
            "五": 5, "六": 6, "七": 7, "八": 8, "九": 9
        ]
        if s == "十" { return 10 }
        if s.count == 1, let v = digits[s.first!] { return Double(v) }
        if s.hasPrefix("十"), s.count == 2, let tail = digits[s.last!] { return Double(10 + tail) }
        if s.hasSuffix("十"), s.count == 2, let head = digits[s.first!] { return Double(head * 10) }
        if s.count == 3, s[s.index(after: s.startIndex)] == "十",
           let head = digits[s.first!], let tail = digits[s.last!] {
            return Double(head * 10 + tail)
        }
        return nil
    }

    private func formatExplicitLabel(prefix: String, date: Date, calendar: Calendar) -> String {
        let month = calendar.component(.month, from: date)
        let day = calendar.component(.day, from: date)
        return "\(prefix) · \(month)月\(day)日"
    }

    /// P0-02 防剧透主题生成：绝不把整句短预言原文直接截成主题，且自动过脱敏
    public func extractNonSpoilerTopic(
        from text: String,
        kind: EchoKind,
        date: Date = Date(),
        calendar: Calendar = .current
    ) -> String {
        let redacted = PrivacyRedactor().redact(text).redactedText
        // 优先提取「关于X」或书名号/引号中的核心标的
        let quotePatterns = [#"「([^」]{2,12})」"#, #"关于([^\s，。！？]{2,10})"#]
        for pat in quotePatterns {
            if let regex = try? NSRegularExpression(pattern: pat),
               let m = regex.firstMatch(in: redacted, range: NSRange(redacted.startIndex..., in: redacted)),
               let r = Range(m.range(at: 1), in: redacted) {
                let candidate = String(redacted[r])
                if candidate.count < redacted.count - 3 {
                    return candidate
                }
            }
        }
        // 默认中性无剧透主题（用户在封存卡片主题栏可自由改写）
        let m = calendar.component(.month, from: date)
        let d = calendar.component(.day, from: date)
        return "\(m)月\(d)日的\(kind.rawValue)"
    }
}
