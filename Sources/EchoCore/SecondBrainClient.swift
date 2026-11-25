import Foundation

/// 连接 Mac mini「第二大脑（Leo资料库网关）」的配置（Token 加密存储于系统 Keychain）
public struct SecondBrainConfig: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var baseURL: String
    /// 仅在用户亲手打开并记录结果后自动沉淀为长期记忆（未到期的回声绝不上传）
    public var autoSyncVerifiedMemories: Bool
    /// 是否默认同时生成一条结构化知识卡
    public var saveAsKnowledgeCard: Bool

    public init(
        isEnabled: Bool = false,
        baseURL: String = "",
        autoSyncVerifiedMemories: Bool = true,
        saveAsKnowledgeCard: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.baseURL = baseURL
        self.autoSyncVerifiedMemories = autoSyncVerifiedMemories
        self.saveAsKnowledgeCard = saveAsKnowledgeCard
    }

    public func endpointURL(_ path: String) -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, EndpointSecurity.isAllowed(trimmed) else { return nil }
        let root = trimmed.hasSuffix("/") ? String(trimmed.dropLast()) : trimmed
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        if root.hasSuffix("/v1") && cleanPath.hasPrefix("/v1/") {
            return URL(string: root + String(cleanPath.dropFirst(3)))
        }
        return URL(string: root + cleanPath)
    }
}

public struct SecondBrainHealth: Equatable, Sendable {
    public let ok: Bool
    public let version: String
    public let filesCount: Int
    public let cardsCount: Int
    public let vectorsCount: Int
    public let semanticReady: Bool
    public let latencyMs: Int
    public let message: String

    public init(
        ok: Bool,
        version: String = "",
        filesCount: Int = 0,
        cardsCount: Int = 0,
        vectorsCount: Int = 0,
        semanticReady: Bool = false,
        latencyMs: Int = 0,
        message: String
    ) {
        self.ok = ok
        self.version = version
        self.filesCount = filesCount
        self.cardsCount = cardsCount
        self.vectorsCount = vectorsCount
        self.semanticReady = semanticReady
        self.latencyMs = latencyMs
        self.message = message
    }
}

public struct SecondBrainSearchHit: Equatable, Sendable, Identifiable {
    public let id: String
    public let type: String
    public let title: String
    public let category: String
    public let project: String
    public let summary: String
    public let excerpt: String
    public let webURL: String?

    public init(
        id: String,
        type: String,
        title: String,
        category: String,
        project: String,
        summary: String,
        excerpt: String,
        webURL: String?
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.category = category
        self.project = project
        self.summary = summary
        self.excerpt = excerpt
        self.webURL = webURL
    }
}

public struct SecondBrainMemoryItem: Equatable, Sendable, Identifiable {
    public let id: String
    public let text: String
    public let project: String
    public let createdAt: String
    public let score: Double?

    public init(id: String, text: String, project: String, createdAt: String, score: Double? = nil) {
        self.id = id
        self.text = text
        self.project = project
        self.createdAt = createdAt
        self.score = score
    }
}

public struct SecondBrainSyncOutcome: Equatable, Sendable {
    public let ok: Bool
    public let memoryId: String?
    public let cardId: String?
    public let message: String
}

/// 第二大脑（Leo资料库网关 v2.4）双向连接客户端
/// 铁律：严禁发送未到期/未开封的回声；仅同步已开封定形的记忆沉淀与用户主动发起的搜索/分析。
public struct SecondBrainClient: Sendable {
    public init() {}

    /// 1. 连通性与知识库实时状态检查（GET /v1/health）
    public func checkHealth(config: SecondBrainConfig, token: String) async -> SecondBrainHealth {
        guard let url = config.endpointURL("/v1/health") else {
            return SecondBrainHealth(ok: false, message: "第二大脑地址格式无效")
        }
        let cleanToken = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty else {
            return SecondBrainHealth(ok: false, message: "请先填写设备令牌")
        }
        let start = Date()
        do {
            let data = try await sendRequest(url: url, method: "GET", token: cleanToken, timeout: 15)
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            let decoded = try JSONDecoder().decode(HealthResponse.self, from: data)
            let files = decoded.archive?.files ?? 0
            let cards = decoded.archive?.cards ?? 0
            let vectors = decoded.semantic?.vectors ?? 0
            let ready = decoded.semantic?.ready ?? false
            return SecondBrainHealth(
                ok: decoded.ok,
                version: decoded.version ?? "",
                filesCount: files,
                cardsCount: cards,
                vectorsCount: vectors,
                semanticReady: ready,
                latencyMs: ms,
                message: "已连通（\(ms) ms · \(files) 份资料 · \(cards) 张知识卡）"
            )
        } catch {
            let ms = Int(Date().timeIntervalSince(start) * 1000)
            return SecondBrainHealth(ok: false, latencyMs: ms, message: "连接失败：\(error.localizedDescription)")
        }
    }

    /// 2. 混合语义检索第二大脑资料与知识卡（GET /v1/search?mode=hybrid&understand=1）
    public func search(
        query: String,
        limit: Int = 6,
        config: SecondBrainConfig,
        token: String
    ) async -> [SecondBrainSearchHit] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard config.isEnabled,
              !clean.isEmpty,
              let base = config.endpointURL("/v1/search"),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }

        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)
        comps?.queryItems = [
            URLQueryItem(name: "q", value: clean),
            URLQueryItem(name: "scope", value: "all"),
            URLQueryItem(name: "mode", value: "hybrid"),
            URLQueryItem(name: "limit", value: String(max(1, min(20, limit)))),
            URLQueryItem(name: "include_private", value: "1"),
            URLQueryItem(name: "understand", value: "1")
        ]
        guard let finalURL = comps?.url else { return [] }

        do {
            let data = try await sendRequest(url: finalURL, method: "GET", token: token, timeout: 15)
            let decoded = try JSONDecoder().decode(SearchResponse.self, from: data)
            return decoded.items.map { item in
                SecondBrainSearchHit(
                    id: item.id,
                    type: item.type ?? "file",
                    title: item.title ?? "未命名资料",
                    category: item.category ?? "",
                    project: item.project ?? "",
                    summary: item.summary ?? "",
                    excerpt: item.match?.excerpt ?? item.summary ?? "",
                    webURL: item.web_url
                )
            }
        } catch {
            return []
        }
    }

    /// 3. 按语义召回第二大脑长期记忆（GET /v1/memory/recall）
    public func recallMemories(
        query: String,
        project: String? = nil,
        limit: Int = 6,
        config: SecondBrainConfig,
        token: String
    ) async -> [SecondBrainMemoryItem] {
        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard config.isEnabled,
              !clean.isEmpty,
              let base = config.endpointURL("/v1/memory/recall"),
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return []
        }
        var comps = URLComponents(url: base, resolvingAgainstBaseURL: false)
        var items = [
            URLQueryItem(name: "q", value: clean),
            URLQueryItem(name: "limit", value: String(max(1, min(20, limit))))
        ]
        if let project, !project.isEmpty {
            items.append(URLQueryItem(name: "project", value: project))
        }
        comps?.queryItems = items
        guard let finalURL = comps?.url else { return [] }

        do {
            let data = try await sendRequest(url: finalURL, method: "GET", token: token, timeout: 15)
            let decoded = try JSONDecoder().decode(MemoryListResponse.self, from: data)
            return decoded.items.map {
                SecondBrainMemoryItem(id: $0.id, text: $0.text, project: $0.project ?? "", createdAt: $0.at ?? "", score: $0.score)
            }
        } catch {
            return []
        }
    }

    /// 4. 沉淀一条已开封定形的回声到第二大脑长期记忆（POST /v1/memory，自动向量化）+ 可选生成知识卡（POST /v1/cards）
    public func sedimentVerifiedEcho(
        _ echo: EchoProjection,
        judgment: EchoJudgment,
        reflection: String?,
        alsoSaveCard: Bool,
        config: SecondBrainConfig,
        token: String
    ) async -> SecondBrainSyncOutcome {
        // 硬防剧透守卫：未开封或 Demo 绝不写入第二大脑
        guard !echo.isOnboardingDemo,
              config.isEnabled,
              !token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return SecondBrainSyncOutcome(ok: false, memoryId: nil, cardId: nil, message: "未满足同步条件")
        }

        let judgmentLabel: String = {
            switch judgment {
            case .hit: return "说中了"
            case .miss: return "没说中"
            case .insufficient: return "还不好说"
            case .worldChanged: return "情况变了"
            }
        }()

        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "yyyy-MM-dd"
        let createdStr = dateFmt.string(from: echo.createdAt)
        let todayStr = dateFmt.string(from: Date())
        let redactor = PrivacyRedactor()
        let safeRaw = redactor.redact(echo.rawText).redactedText
        let safeTopic = redactor.redact(echo.topic).redactedText
        let cleanRef = redactor.redact(reflection?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "").redactedText

        var memoryLines = [
            "【回声记忆沉淀｜\(echo.kind.rawValue)｜\(judgmentLabel)】",
            "主题：\(safeTopic)",
            "写下日期：\(createdStr) → 验证日期：\(todayStr)",
            "当时原话：「\(safeRaw)」"
        ]
        if let conf = echo.confidence {
            memoryLines.append("当时把握：\(conf.rawValue)")
        }
        if !cleanRef.isEmpty {
            memoryLines.append("事后复盘：\(cleanRef)")
        }
        let memoryText = memoryLines.joined(separator: "\n")

        var savedMemoryId: String? = nil
        var savedCardId: String? = nil

        if let memURL = config.endpointURL("/v1/memory") {
            let body = try? JSONEncoder().encode(RememberRequest(text: memoryText, project: "echo"))
            if let data = try? await sendRequest(url: memURL, method: "POST", token: token, body: body, timeout: 20),
               let resp = try? JSONDecoder().decode(RememberResponse.self, from: data) {
                savedMemoryId = resp.id
            }
        }

        if alsoSaveCard, let cardURL = config.endpointURL("/v1/cards") {
            let cardBody = """
            ## 当时的判断（\(createdStr)）
            > \(safeRaw)

            - **类型**：\(echo.kind.rawValue)
            - **验证结果（\(todayStr)）**：\(judgmentLabel)
            \(echo.confidence.map { "- **当时把握**：\($0.rawValue)" } ?? "")
            \(cleanRef.isEmpty ? "" : "\n## 事后心得\n\(cleanRef)\n")
            """
            let reqBody = try? JSONEncoder().encode(CreateCardRequest(
                title: "回声沉淀：\(safeTopic)",
                body: cardBody,
                category: "回声沉淀",
                status: "confirmed",
                sources: []
            ))
            let idemp = "echo-card-\(echo.id.uuidString.lowercased())"
            if let data = try? await sendRequest(
                url: cardURL,
                method: "POST",
                token: token,
                body: reqBody,
                extraHeaders: ["Idempotency-Key": idemp],
                timeout: 20
            ), let resp = try? JSONDecoder().decode(CardResponse.self, from: data) {
                savedCardId = resp.id
            }
        }

        if savedMemoryId != nil || savedCardId != nil {
            let detail = savedCardId != nil ? "已沉淀至第二大脑并生成知识卡" : "已沉淀至第二大脑长期记忆"
            return SecondBrainSyncOutcome(ok: true, memoryId: savedMemoryId, cardId: savedCardId, message: detail)
        }
        return SecondBrainSyncOutcome(ok: false, memoryId: nil, cardId: nil, message: "同步第二大脑失败")
    }

    // MARK: - HTTP Transport

    private func sendRequest(
        url: URL,
        method: String,
        token: String,
        body: Data? = nil,
        extraHeaders: [String: String] = [:],
        timeout: TimeInterval
    ) async throws -> Data {
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.httpBody = body
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        for (k, v) in extraHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        let (data, response) = try await URLSession.shared.data(for: req)
        guard let http = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200..<300).contains(http.statusCode) else {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "EchoSecondBrain", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "HTTP \(http.statusCode) · \(msg.prefix(120))"])
        }
        return data
    }

    private struct HealthResponse: Decodable {
        struct Archive: Decodable {
            let files: Int?
            let documents: Int?
            let chunks: Int?
            let cards: Int?
        }
        struct Semantic: Decodable {
            let ready: Bool?
            let vectors: Int?
        }
        let ok: Bool
        let version: String?
        let archive: Archive?
        let semantic: Semantic?
    }

    private struct SearchResponse: Decodable {
        struct Item: Decodable {
            struct Match: Decodable {
                let locator: String?
                let excerpt: String?
            }
            let id: String
            let type: String?
            let title: String?
            let category: String?
            let project: String?
            let summary: String?
            let web_url: String?
            let match: Match?
        }
        let items: [Item]
    }

    private struct MemoryListResponse: Decodable {
        struct Item: Decodable {
            let id: String
            let text: String
            let project: String?
            let at: String?
            let score: Double?
        }
        let items: [Item]
    }

    private struct RememberRequest: Encodable {
        let text: String
        let project: String
    }

    private struct RememberResponse: Decodable {
        let id: String?
        let duplicate: Bool?
        let embedded: Bool?
    }

    private struct CreateCardRequest: Encodable {
        let title: String
        let body: String
        let category: String
        let status: String
        let sources: [String]
    }

    private struct CardResponse: Decodable {
        let id: String?
    }
}
