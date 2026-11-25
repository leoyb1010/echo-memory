import Foundation

/// 用户可选的自定义 OpenAI 兼容模型配置（默认关闭；用户填写或预置自定义接口后开启，全部出站文本强制经 PrivacyRedactor 零泄漏脱敏）
public struct CustomLLMConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var baseURL: String
    public var model: String

    public init(
        isEnabled: Bool = false,
        baseURL: String = "https://cliproxy.leoyuan.top/v1",
        model: String = "gemini-4-hydrogen-xhigh"
    ) {
        self.isEnabled = isEnabled
        self.baseURL = baseURL
        self.model = model
    }

    /// 规范化补全 `/chat/completions` 接口路径，兼容填根路径、`/v1` 或完整路径
    public func resolvedCompletionsURL() -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        if normalized.hasSuffix("/chat/completions") {
            return URL(string: normalized)
        }
        return URL(string: "\(normalized)/chat/completions")
    }
}

public struct LLMAskSynthesis: Equatable, Sendable {
    public let answerSummary: String
    public let matchedEchoIds: [UUID]

    public init(answerSummary: String, matchedEchoIds: [UUID]) {
        self.answerSummary = answerSummary
        self.matchedEchoIds = matchedEchoIds
    }
}

public struct LLMMemoryInsight: Equatable, Sendable {
    public let headline: String
    public let observations: [String]
    public let blindSpotQuestion: String

    public init(headline: String, observations: [String], blindSpotQuestion: String) {
        self.headline = headline
        self.observations = observations
        self.blindSpotQuestion = blindSpotQuestion
    }
}

public struct LLMConnectionResult: Equatable, Sendable {
    public let ok: Bool
    public let latencyMs: Int
    public let message: String

    public init(ok: Bool, latencyMs: Int, message: String) {
        self.ok = ok
        self.latencyMs = latencyMs
        self.message = message
    }
}

/// 严格隐私守卫的自定义 OpenAI-Compatible 模型客户端（已针对推理型模型如 gemini-4-hydrogen-xhigh 优化超时与 token 预算）
public struct CustomLLMClient: Sendable {
    private let redactor = PrivacyRedactor()
    private let deterministic = QuickHookParser()

    public init() {}

    /// 1. 连通性探测（测试 Base URL + Key + Model 真实往返与延迟）
    public func testConnection(config: CustomLLMConfig, apiKey: String) async -> LLMConnectionResult {
        guard let url = config.resolvedCompletionsURL() else {
            return LLMConnectionResult(ok: false, latencyMs: 0, message: "接口地址格式无效")
        }
        let cleanKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanKey.isEmpty else {
            return LLMConnectionResult(ok: false, latencyMs: 0, message: "请先填写 API Key")
        }
        let start = Date()
        do {
            let reply = try await sendChatCompletion(
                url: url,
                apiKey: cleanKey,
                model: config.model.trimmingCharacters(in: .whitespacesAndNewlines),
                systemPrompt: "你是连通性探针，直接回复 OK。",
                userPrompt: "ping",
                maxTokens: 128,
                timeoutSeconds: 25
            )
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let preview = reply.trimmingCharacters(in: .whitespacesAndNewlines)
            return LLMConnectionResult(ok: true, latencyMs: ms, message: "已连通（\(ms) ms · \(preview.prefix(18))）")
        } catch {
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            return LLMConnectionResult(ok: false, latencyMs: ms, message: "连接失败：\(error.localizedDescription)")
        }
    }

    /// 2. 语义级「顺手钩」增强：出站前经 PrivacyRedactor 脱敏，返回严格无剧透中性主题与建议归来天数
    public func proposeHook(
        text: String,
        now: Date = Date(),
        config: CustomLLMConfig,
        apiKey: String
    ) async -> QuickHookProposal? {
        guard config.isEnabled,
              let url = config.resolvedCompletionsURL(),
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let safeText = redactor.redact(text).redactedText
        guard safeText.count >= 6 else { return nil }

        let systemPrompt = """
        你是个人记忆应用「回声（Echo）」的语义解析助手。
        请分析用户这句话是否包含值得未来回看验证的预言、估时、承诺、担心、决定或问题。
        仅返回严格 JSON（不要 markdown 代码块），格式如下：
        {"shouldPropose":true,"kindLabel":"预言|估时|承诺|担心|决定|问题","suggestedDays":7,"topic":"4到8字中性无剧透主题"}
        硬性原则：
        1. topic 绝对不能包含具体预测结果或结论剧透，只概括这件事的主题领域（例如「新方案推进节奏」「支付网关联调」）；
        2. 纯日常寒暄或流水账返回 {"shouldPropose":false,"kindLabel":"预言","suggestedDays":3,"topic":""}。
        """

        do {
            let raw = try await sendChatCompletion(
                url: url,
                apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                model: config.model,
                systemPrompt: systemPrompt,
                userPrompt: "用户刚才说：「\(safeText)」",
                maxTokens: 320,
                timeoutSeconds: 18
            )
            guard let jsonData = extractJSONObject(from: raw),
                  let parsed = try? JSONDecoder().decode(HookJSON.self, from: jsonData),
                  parsed.shouldPropose else {
                return nil
            }

            let kind = EchoKind(rawValue: parsed.kindLabel) ?? .prediction
            let days = max(1, min(365, parsed.suggestedDays))
            let calendar = Calendar.current
            let hour = calendar.component(.hour, from: now)
            let isNightWindow = (hour >= 22 || hour < 3)
            let safeTopic = redactor.redact(parsed.topic).redactedText
            let topic = safeTopic.isEmpty
                ? deterministic.extractNonSpoilerTopic(from: text, kind: kind, date: now)
                : String(safeTopic.prefix(16))

            if isNightWindow && days == 1 {
                let morning = EchoDateCalculator.nextMorningNineThirty(from: now, calendar: calendar)
                let m = calendar.component(.month, from: morning)
                let d = calendar.component(.day, from: morning)
                return QuickHookProposal(
                    kind: kind,
                    returnDate: morning,
                    displayDateLabel: "明早 09:30 · \(m)月\(d)日",
                    isOvernightSuggestion: true,
                    estimatedDays: kind == .estimate ? 0.5 : nil,
                    suggestedTopic: topic
                )
            }

            let target = calendar.date(byAdding: .day, value: days, to: now) ?? now
            let m = calendar.component(.month, from: target)
            let d = calendar.component(.day, from: target)
            return QuickHookProposal(
                kind: kind,
                returnDate: target,
                displayDateLabel: "\(days) 天后 · \(m)月\(d)日",
                isOvernightSuggestion: false,
                estimatedDays: kind == .estimate ? Double(days) : nil,
                suggestedTopic: topic
            )
        } catch {
            return nil
        }
    }

    /// 3. 语义级「问回声」：仅搜索已开封定形的过去原话（绝不触碰未开封回声），全部脱敏后检索并严格克制引用
    public func askPastEchoes(
        query: String,
        pastEchoes: [EchoProjection],
        config: CustomLLMConfig,
        apiKey: String
    ) async -> LLMAskSynthesis? {
        let cleanQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard config.isEnabled,
              !cleanQuery.isEmpty,
              !pastEchoes.isEmpty,
              let url = config.resolvedCompletionsURL(),
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let candidates = Array(pastEchoes.prefix(36))
        let safeQuery = redactor.redact(cleanQuery).redactedText
        let corpusLines = candidates.enumerated().map { idx, echo in
            let safeRaw = redactor.redact(echo.rawText).redactedText
            let judgment = echo.latestJudgment?.judgment.rawValue ?? "未定形"
            return "[\(idx)] (\(echo.kind.rawValue)·\(judgment)) 主题:\(echo.topic) | 原话:\(safeRaw)"
        }.joined(separator: "\n")

        let systemPrompt = """
        你是「回声（Echo）」的记忆检索镜。用户正在问过去的自己。
        严格边界：
        1. 只能依据下面提供的历史原话回答，绝不编造、绝不替用户做价值评判或人生说教；
        2. 如果没有相关记录，indices 返回 []，summary 返回「你之前没跟我聊过这个。」；
        3. 若有相关记录，返回最相关的编号数组 indices（最多 5 条）及 1 到 2 句克制、忠于原话的对照梳理；
        4. 仅返回严格 JSON：{"indices":[0,2],"summary":"..."}。
        """

        do {
            let raw = try await sendChatCompletion(
                url: url,
                apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                model: config.model,
                systemPrompt: systemPrompt,
                userPrompt: "用户提问：\(safeQuery)\n\n历史已开封记录：\n\(corpusLines)",
                maxTokens: 600,
                timeoutSeconds: 25
            )
            guard let data = extractJSONObject(from: raw),
                  let parsed = try? JSONDecoder().decode(AskJSON.self, from: data) else {
                return nil
            }
            let ids = parsed.indices.compactMap { idx -> UUID? in
                guard idx >= 0 && idx < candidates.count else { return nil }
                return candidates[idx].id
            }
            return LLMAskSynthesis(answerSummary: parsed.summary, matchedEchoIds: ids)
        } catch {
            return nil
        }
    }

    /// 4. 主动触发式「跨库记忆规律分析」：融合已开封定形的回声记录 + 第二大脑相关背景资料（均自动脱敏）
    public func analyzeMemoryPatterns(
        pastEchoes: [EchoProjection],
        secondBrainContext: [String] = [],
        config: CustomLLMConfig,
        apiKey: String
    ) async -> LLMMemoryInsight? {
        guard config.isEnabled,
              (!pastEchoes.isEmpty || !secondBrainContext.isEmpty),
              let url = config.resolvedCompletionsURL(),
              !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }

        let sample = Array(pastEchoes.prefix(30))
        let lines = sample.enumerated().map { idx, echo in
            let safeRaw = redactor.redact(echo.rawText).redactedText
            let j = echo.latestJudgment?.judgment.rawValue ?? "未定形"
            let ref = echo.latestJudgment?.reflection.map { redactor.redact($0).redactedText } ?? ""
            return "[\(idx)] 类型:\(echo.kind.rawValue) | 把握:\(echo.confidence?.rawValue ?? "未标") | 结论:\(j) | 原话:\(safeRaw) | 沉淀:\(ref)"
        }.joined(separator: "\n")

        let brainSection: String = {
            guard !secondBrainContext.isEmpty else { return "" }
            let redactedBrain = secondBrainContext.prefix(8).enumerated().map { idx, item in
                "[\(idx)] \(redactor.redact(item).redactedText)"
            }.joined(separator: "\n")
            return "\n\n关联的第二大脑长期知识与记忆：\n\(redactedBrain)"
        }()

        let systemPrompt = """
        你是「回声（Echo）」的记忆分析镜。请结合用户已验证的历史判断记录（以及可选的第二大脑长期资料），输出客观、清晰、易懂、有洞察力的规律观察。
        严禁鸡汤、严禁居高临下说教，语言自然平实不要堆砌专业术语。
        仅返回严格 JSON：
        {"headline":"10到18字核心认知画像","observations":["观察1（结合具体类型或跨库关联）","观察2"],"blindSpotQuestion":"一句留给用户自己思考的犀利反问"}
        """

        do {
            let raw = try await sendChatCompletion(
                url: url,
                apiKey: apiKey.trimmingCharacters(in: .whitespacesAndNewlines),
                model: config.model,
                systemPrompt: systemPrompt,
                userPrompt: "用户已验证的回声记录（共 \(sample.count) 条）：\n\(lines)\(brainSection)",
                maxTokens: 700,
                timeoutSeconds: 28
            )
            guard let data = extractJSONObject(from: raw),
                  let parsed = try? JSONDecoder().decode(InsightJSON.self, from: data) else {
                return nil
            }
            return LLMMemoryInsight(
                headline: parsed.headline,
                observations: Array(parsed.observations.prefix(3)),
                blindSpotQuestion: parsed.blindSpotQuestion
            )
        } catch {
            return nil
        }
    }

    // MARK: - OpenAI Compatible HTTP Transport

    private func sendChatCompletion(
        url: URL,
        apiKey: String,
        model: String,
        systemPrompt: String,
        userPrompt: String,
        maxTokens: Int,
        timeoutSeconds: TimeInterval
    ) async throws -> String {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeoutSeconds
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")

        let payload = ChatRequest(
            model: model.isEmpty ? "gemini-4-hydrogen-xhigh" : model,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: userPrompt)
            ],
            temperature: 0.2,
            max_tokens: maxTokens
        )
        req.httpBody = try JSONEncoder().encode(payload)

        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let errText = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(
                domain: "EchoCustomLLM",
                code: http.statusCode,
                userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode) · \(errText.prefix(120))"]
            )
        }

        let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
        if let content = decoded.choices.first?.message.content, !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return content
        }
        throw NSError(domain: "EchoCustomLLM", code: -1, userInfo: [NSLocalizedDescriptionKey: "模型未返回有效文本内容"])
    }

    /// 提取模型响应中的 JSON 对象，兼容模型包裹 ```json ... ``` 的情况
    public func extractJSONObject(from text: String) -> Data? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start <= end else {
            return nil
        }
        return String(text[start...end]).data(using: .utf8)
    }

    private struct ChatRequest: Encodable {
        struct Msg: Encodable {
            let role: String
            let content: String
        }
        let model: String
        let messages: [Msg]
        let temperature: Double
        let max_tokens: Int
    }

    private struct ChatResponse: Decodable {
        struct Choice: Decodable {
            struct Msg: Decodable {
                let content: String?
                let reasoning_content: String?
            }
            let message: Msg
        }
        let choices: [Choice]
    }

    private struct HookJSON: Decodable {
        let shouldPropose: Bool
        let kindLabel: String
        let suggestedDays: Int
        let topic: String
    }

    private struct AskJSON: Decodable {
        let indices: [Int]
        let summary: String
    }

    private struct InsightJSON: Decodable {
        let headline: String
        let observations: [String]
        let blindSpotQuestion: String
    }
}
