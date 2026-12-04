import Foundation

public struct RegisteredRepo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let displayName: String
    public let path: String
    public var bookmarkData: Data?
    public var lastActiveAt: Date?

    public init(
        id: String,
        displayName: String,
        path: String,
        bookmarkData: Data? = nil,
        lastActiveAt: Date? = nil
    ) {
        self.id = id
        self.displayName = displayName
        self.path = path
        self.bookmarkData = bookmarkData
        self.lastActiveAt = lastActiveAt
    }
}

public struct AskEchoHit: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let createdAt: Date
    public let rawText: String
    public let topic: String
    public let kind: EchoKind?
    public let judgment: EchoJudgment?
    public let score: Int

    public init(
        id: UUID,
        createdAt: Date,
        rawText: String,
        topic: String,
        kind: EchoKind?,
        judgment: EchoJudgment?,
        score: Int
    ) {
        self.id = id
        self.createdAt = createdAt
        self.rawText = rawText
        self.topic = topic
        self.kind = kind
        self.judgment = judgment
        self.score = score
    }
}

/// 线程安全只追加 JSONL 事件流持久层（NSFileCoordinator 跨进程安全 + 损坏行隔离备份 + 严格防剧透检索）
public actor EchoEventStore {
    nonisolated public let directoryURL: URL
    nonisolated public let eventsFileURL: URL
    nonisolated public let reposFileURL: URL
    nonisolated public let mediaDirectoryURL: URL
    public private(set) var corruptedLineCount: Int = 0

    private var cachedEvents: [EchoEventEnvelope] = []
    private var state = EchoLedgerState()
    private var deviceId: String
    private var localSeq: Int = 0
    /// Residual-P1-02：记录 load() 是否跑过，冷启动直接追加时先读盘
    private var hasLoaded = false

    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    public init(directoryURL: URL, deviceId: String = HostIdentifier.current) {
        self.directoryURL = directoryURL
        self.eventsFileURL = directoryURL.appendingPathComponent("events.jsonl")
        self.reposFileURL = directoryURL.appendingPathComponent("repos.json")
        self.mediaDirectoryURL = directoryURL.appendingPathComponent("media", isDirectory: true)
        self.deviceId = deviceId

        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.sortedKeys]
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec
    }

    public func load() throws -> EchoLedgerState {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: mediaDirectoryURL, withIntermediateDirectories: true)
        guard FileManager.default.fileExists(atPath: eventsFileURL.path) else {
            cachedEvents = []
            state = EchoLedgerState()
            localSeq = 0
            corruptedLineCount = 0
            hasLoaded = true
            return state
        }

        let raw = try coordinatedReadString(at: eventsFileURL)
        var parsed: [EchoEventEnvelope] = []
        var corrupted: [String] = []

        for line in raw.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if let data = trimmed.data(using: .utf8),
               let envelope = try? decoder.decode(EchoEventEnvelope.self, from: data) {
                parsed.append(envelope)
            } else {
                corrupted.append(trimmed)
            }
        }

        corruptedLineCount = corrupted.count
        if !corrupted.isEmpty {
            let quarantineURL = directoryURL.appendingPathComponent("events.corrupted.log")
            let dump = corrupted.joined(separator: "\n") + "\n"
            try? dump.write(to: quarantineURL, atomically: true, encoding: .utf8)
        }

        cachedEvents = parsed
        localSeq = parsed.filter { $0.deviceId == deviceId }.map(\.localSeq).max() ?? 0
        state = EchoLedgerState()
        state.apply(parsed)
        hasLoaded = true
        return state
    }

    private func ensureLoaded() throws {
        if !hasLoaded { _ = try load() }
    }

    @discardableResult
    public func append(payload: EchoEventPayload, at timestamp: Date = Date()) throws -> EchoEventEnvelope {
        try ensureLoaded()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        localSeq += 1
        let envelope = EchoEventEnvelope(
            deviceId: deviceId,
            localSeq: localSeq,
            timestamp: timestamp,
            payload: payload
        )

        let lineData = try encoder.encode(envelope)
        guard var line = String(data: lineData, encoding: .utf8) else {
            throw CocoaError(.fileWriteUnknown)
        }
        line.append("\n")

        try coordinatedAppend(line: line, to: eventsFileURL)
        cachedEvents.append(envelope)
        state.apply([envelope])
        return envelope
    }

    /// 落盘本地暗房照片或留声文件，返回相对路径
    public func saveMediaData(_ data: Data, fileExtension: String) throws -> String {
        try FileManager.default.createDirectory(at: mediaDirectoryURL, withIntermediateDirectories: true)
        let name = "\(UUID().uuidString).\(fileExtension)"
        let url = mediaDirectoryURL.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return "media/\(name)"
    }

    public func mediaURL(for relativePath: String) -> URL {
        directoryURL.appendingPathComponent(relativePath)
    }

    public func currentState() -> EchoLedgerState { state }
    public func allEvents() -> [EchoEventEnvelope] { cachedEvents }

    /// 问回声第一步：严格屏蔽一切未开封/未触发回声（含情境留言）以零漏检防止剧透
    public func askEcho(query: String, limit: Int = 12) -> [AskEchoHit] {
        try? ensureLoaded()
        let tokens = tokenize(query)
        guard !tokens.isEmpty else { return [] }

        var hits: [AskEchoHit] = []
        var coveredMoments = Set<UUID>()

        for echo in state.echoes.values {
            coveredMoments.insert(echo.momentId)
            // P0-02 红线：所有在路上/未触发回声（包括情境留言）均不得出现在检索结果中
            if echo.isSealedInTransit { continue }
            if echo.isOnboardingDemo { continue }

            let haystack = "\(echo.topic) \(echo.rawText) \(echo.latestJudgment?.reflection ?? "")".lowercased()
            let score = tokens.reduce(0) { acc, tok in
                acc + (haystack.contains(tok) ? max(1, tok.count) : 0)
            }
            if score > 0 {
                hits.append(AskEchoHit(
                    id: echo.id,
                    createdAt: echo.createdAt,
                    rawText: echo.rawText,
                    topic: echo.topic,
                    kind: echo.kind,
                    judgment: echo.latestJudgment?.judgment,
                    score: score
                ))
            }
        }

        for (momentId, meta) in state.rawMoments where !coveredMoments.contains(momentId) {
            let haystack = meta.text.lowercased()
            let score = tokens.reduce(0) { acc, tok in
                acc + (haystack.contains(tok) ? max(1, tok.count) : 0)
            }
            if score > 0 {
                hits.append(AskEchoHit(
                    id: momentId,
                    createdAt: meta.date,
                    rawText: meta.text,
                    topic: String(meta.text.prefix(12)),
                    kind: nil,
                    judgment: nil,
                    score: score
                ))
            }
        }

        return hits
            .sorted { $0.score == $1.score ? $0.createdAt > $1.createdAt : $0.score > $1.score }
            .prefix(limit)
            .map { $0 }
    }

    /// 遥相呼应检测：仅在本地比对高实体重叠，绝不返回原话内容
    public func detectResonance(forNewText text: String, excludingEchoId: UUID? = nil) -> (echoId: UUID, daysRemaining: Int)? {
        let newTokens = Set(tokenize(text).filter { $0.count >= 2 && !Self.stopWords.contains($0) })
        guard !newTokens.isEmpty else { return nil }

        let now = Date()
        var best: (UUID, Int, Int)? = nil

        for echo in state.echoes.values where echo.isSealedInTransit && !echo.isOnboardingDemo {
            if echo.id == excludingEchoId { continue }
            guard case let .onDate(targetDate) = echo.trigger else { continue }
            let daysLeft = Int(ceil(targetDate.timeIntervalSince(now) / 86400.0))
            guard daysLeft >= 2 else { continue }

            let targetTokens = Set(tokenize("\(echo.topic) \(echo.rawText)").filter { $0.count >= 2 && !Self.stopWords.contains($0) })
            let overlap = newTokens.intersection(targetTokens).count
            if overlap >= 1 {
                if best.map({ overlap > $0.2 }) ?? true {
                    best = (echo.id, daysLeft, overlap)
                }
            }
        }
        return best.map { ($0.0, $0.1) }
    }

    /// 开放格式全量无损导出（安全文件名清洗 + 含原始媒体与完整事件流）
    public func exportOpenArchive(to destinationFolder: URL, includeSpoilerWarning: Bool = true) throws -> URL {
        try FileManager.default.createDirectory(at: destinationFolder, withIntermediateDirectories: true)
        let mdFolder = destinationFolder.appendingPathComponent("echoes", isDirectory: true)
        try FileManager.default.createDirectory(at: mdFolder, withIntermediateDirectories: true)

        if FileManager.default.fileExists(atPath: eventsFileURL.path) {
            let destEvents = destinationFolder.appendingPathComponent("events.jsonl")
            if FileManager.default.fileExists(atPath: destEvents.path) {
                try FileManager.default.removeItem(at: destEvents)
            }
            try FileManager.default.copyItem(at: eventsFileURL, to: destEvents)
        }

        if FileManager.default.fileExists(atPath: mediaDirectoryURL.path) {
            let destMedia = destinationFolder.appendingPathComponent("media", isDirectory: true)
            if FileManager.default.fileExists(atPath: destMedia.path) {
                try FileManager.default.removeItem(at: destMedia)
            }
            try? FileManager.default.copyItem(at: mediaDirectoryURL, to: destMedia)
        }

        if includeSpoilerWarning {
            let readme = """
            # 回声（Echo）个人记忆开放导出包

            - 导出时间：\(ISO8601DateFormatter().string(from: Date()))
            - 剧透提示：本导出包含所有在路上未开封的回声原话，直接翻阅可能会剧透。
            - 重建保证：`events.jsonl` 为完整只追加事件流，可由任意工具重放重建完整状态。
            """
            try readme.write(to: destinationFolder.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
        }

        let redactor = PrivacyRedactor()
        for echo in state.echoes.values where !echo.isOnboardingDemo {
            if let md = state.renderMarkdown(for: echo.id) {
                let sanitized = sanitizeFileName(redactor.redact(echo.topic).redactedText)
                let fileName = "\(echo.id.uuidString.prefix(8))_\(sanitized).md"
                try md.write(to: mdFolder.appendingPathComponent(fileName), atomically: true, encoding: .utf8)
            }
        }
        return destinationFolder
    }

    public func loadRepos() -> [RegisteredRepo] {
        guard let data = try? Data(contentsOf: reposFileURL),
              let decoded = try? decoder.decode([RegisteredRepo].self, from: data) else {
            return []
        }
        return decoded
    }

    public func saveRepos(_ repos: [RegisteredRepo]) throws {
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let data = try encoder.encode(repos)
        try data.write(to: reposFileURL, options: .atomic)
    }

    // MARK: - 跨进程文件协调与分词

    private func coordinatedReadString(at url: URL) throws -> String {
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        var readResult: Result<String, Error> = .failure(CocoaError(.fileReadUnknown))
        coordinator.coordinate(readingItemAt: url, options: [], error: &coordError) { coordURL in
            readResult = Result { try String(contentsOf: coordURL, encoding: .utf8) }
        }
        if let coordError { throw coordError }
        return try readResult.get()
    }

    private func coordinatedAppend(line: String, to url: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordError: NSError?
        var writeError: Error?
        coordinator.coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { coordURL in
            do {
                if !FileManager.default.fileExists(atPath: coordURL.path) {
                    try line.write(to: coordURL, atomically: true, encoding: .utf8)
                } else {
                    let handle = try FileHandle(forUpdating: coordURL)
                    defer { try? handle.close() }
                    let endOffset = try handle.seekToEnd()
                    // 若崩溃导致末尾缺少换行，自动补换行保护 JSONL 行完整性
                    if endOffset > 0 {
                        try handle.seek(toOffset: endOffset - 1)
                        if let lastByte = try handle.read(upToCount: 1), lastByte != Data("\n".utf8) {
                            try handle.seekToEnd()
                            try handle.write(contentsOf: Data("\n".utf8))
                        } else {
                            try handle.seekToEnd()
                        }
                    }
                    if let appendData = line.data(using: .utf8) {
                        try handle.write(contentsOf: appendData)
                    }
                }
            } catch {
                writeError = error
            }
        }
        if let coordError { throw coordError }
        if let writeError { throw writeError }
    }

    private func sanitizeFileName(_ raw: String) -> String {
        let forbidden = CharacterSet(charactersIn: "/:\\\n\r\t\"*?<>|.")
        let parts = raw.components(separatedBy: forbidden).filter { !$0.isEmpty }
        let joined = parts.joined(separator: "_")
        return joined.isEmpty ? "echo" : String(joined.prefix(24))
    }

    private func tokenize(_ text: String) -> [String] {
        let lower = text.lowercased()
        var result: [String] = []

        let asciiWords = lower.split { !($0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-")) }
        result.append(contentsOf: asciiWords.map(String.init).filter { $0.count >= 2 })

        let cjkRuns = lower.split { scalar in
            guard let first = scalar.unicodeScalars.first else { return true }
            return !(0x4E00...0x9FFF).contains(first.value)
        }
        for run in cjkRuns {
            let chars = Array(run)
            if chars.count == 1 {
                result.append(String(chars))
            } else if chars.count >= 2 {
                result.append(String(chars))
                for i in 0..<(chars.count - 1) {
                    result.append(String(chars[i...i + 1]))
                }
            }
        }
        return result
    }

    private static let stopWords: Set<String> = [
        "今天", "明天", "昨天", "感觉", "觉得", "可能", "应该", "这个", "那个", "一下", "什么", "怎么", "如果", "自己", "我们", "项目", "工作"
    ]
}

public enum HostIdentifier {
    public static var current: String {
        #if os(macOS)
        return "mac-\(ProcessInfo.processInfo.hostName)"
        #else
        let key = "echo.device.uniqueId.v1"
        if let existing = UserDefaults.standard.string(forKey: key), !existing.isEmpty {
            return existing
        }
        let created = "ios-\(UUID().uuidString.prefix(8))"
        UserDefaults.standard.set(created, forKey: key)
        return created
        #endif
    }
}
