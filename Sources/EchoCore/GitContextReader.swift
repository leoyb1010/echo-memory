import CryptoKit
import Foundation

/// 沙盒友好型、零子进程纯 Swift `.git/` 只读现场解析器
/// 支持标准仓库、Git Worktree（`.git` 文件指针）、GC 后 `packed-refs`、当前分支精确开发跨度与轻量改动文件计数
public struct GitContextReader: Sendable {
    public init() {}

    public func readSnapshot(at repoRootURL: URL) -> GitSnapshot? {
        guard let resolved = resolveGitDirectory(at: repoRootURL) else { return nil }
        let headFile = resolved.gitDir.appendingPathComponent("HEAD")
        guard let headContent = try? String(contentsOf: headFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines) else {
            return nil
        }

        let repoName = repoRootURL.lastPathComponent
        let repoHash = sha256Short(repoRootURL.standardizedFileURL.path)

        let branchName: String
        var commitFullHash: String?

        if headContent.hasPrefix("ref: ") {
            let refPath = String(headContent.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
            branchName = refPath.replacingOccurrences(of: "refs/heads/", with: "")
            // 1. 先查散落 ref 文件，2. 查公共 gitDir 的散落 ref，3. 查 packed-refs
            commitFullHash = readLooseRef(refPath, in: resolved.gitDir)
                ?? readLooseRef(refPath, in: resolved.commonDir)
                ?? readPackedRef(refPath, in: resolved.commonDir)
        } else {
            branchName = "detached"
            commitFullHash = headContent
        }

        let logInfo = readLatestBranchOrHeadLog(branchName: branchName, gitDir: resolved.gitDir, commonDir: resolved.commonDir)
        let resolvedShort = String((commitFullHash ?? logInfo?.hash ?? "unknown").prefix(7))
        let dirtyCount = estimateDirtyFileCount(repoRoot: repoRootURL, gitDir: resolved.gitDir)

        return GitSnapshot(
            repoHash: repoHash,
            repoName: repoName,
            branchName: branchName,
            lastCommitShort: resolvedShort,
            lastCommitDate: logInfo?.date,
            lastCommitSummary: logInfo?.message,
            dirtyFileCount: dirtyCount
        )
    }

    /// 精确计算当前分支的实际开发天数跨度：优先读 `.git/logs/refs/heads/<branch>`，无分支日志时回退 `logs/HEAD`
    public func readCommitSpanDays(at repoRootURL: URL) -> Double? {
        guard let resolved = resolveGitDirectory(at: repoRootURL),
              let snap = readSnapshot(at: repoRootURL) else { return nil }

        let branchLog = resolved.commonDir.appendingPathComponent("logs/refs/heads/\(snap.branchName)")
        let headLog = resolved.gitDir.appendingPathComponent("logs/HEAD")

        let logURL = FileManager.default.fileExists(atPath: branchLog.path) ? branchLog : headLog
        guard let raw = try? String(contentsOf: logURL, encoding: .utf8) else { return nil }
        let timestamps = raw
            .split(separator: "\n")
            .compactMap { parseReflogLine(String($0))?.date }
        guard let first = timestamps.first, let last = timestamps.last else { return nil }
        return max(0, last.timeIntervalSince(first) / 86400.0)
    }

    // MARK: - 内部解析辅助

    private func resolveGitDirectory(at repoRootURL: URL) -> (gitDir: URL, commonDir: URL)? {
        let dotGit = repoRootURL.appendingPathComponent(".git")
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: dotGit.path, isDirectory: &isDir) else {
            return nil
        }

        if isDir.boolValue {
            return (dotGit, dotGit)
        }

        // Git Worktree / Submodule：`.git` 是一个包含 `gitdir: <path>` 的文本文件
        guard let content = try? String(contentsOf: dotGit, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              content.hasPrefix("gitdir:") else {
            return nil
        }
        let rawPath = content.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
        let gitDir = rawPath.hasPrefix("/")
            ? URL(fileURLWithPath: rawPath, isDirectory: true)
            : repoRootURL.appendingPathComponent(rawPath, isDirectory: true).standardizedFileURL

        let commondirFile = gitDir.appendingPathComponent("commondir")
        if let relCommon = try? String(contentsOf: commondirFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !relCommon.isEmpty {
            let commonDir = gitDir.appendingPathComponent(relCommon, isDirectory: true).standardizedFileURL
            return (gitDir, commonDir)
        }
        return (gitDir, gitDir)
    }

    private func readLooseRef(_ refPath: String, in dir: URL) -> String? {
        let refFile = dir.appendingPathComponent(refPath)
        guard let hash = try? String(contentsOf: refFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines),
              !hash.isEmpty else {
            return nil
        }
        return hash
    }

    private func readPackedRef(_ refPath: String, in commonDir: URL) -> String? {
        let packedFile = commonDir.appendingPathComponent("packed-refs")
        guard let content = try? String(contentsOf: packedFile, encoding: .utf8) else { return nil }
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") || trimmed.hasPrefix("^") { continue }
            let parts = trimmed.split(separator: " ", maxSplits: 1)
            if parts.count == 2 && String(parts[1]) == refPath {
                return String(parts[0])
            }
        }
        return nil
    }

    private func readLatestBranchOrHeadLog(
        branchName: String,
        gitDir: URL,
        commonDir: URL
    ) -> (hash: String, date: Date, message: String)? {
        let candidates = [
            commonDir.appendingPathComponent("logs/refs/heads/\(branchName)"),
            gitDir.appendingPathComponent("logs/HEAD")
        ]
        for url in candidates {
            if let raw = try? String(contentsOf: url, encoding: .utf8),
               let lastLine = raw.split(separator: "\n").last,
               let parsed = parseReflogLine(String(lastLine)) {
                return parsed
            }
        }
        return nil
    }

    /// 轻量只读改动文件估算：比对工作区文件 mtime 与 `.git/index` mtime（跳过隐藏目录/构建产物，上限 400 文件，<3ms）
    private func estimateDirtyFileCount(repoRoot: URL, gitDir: URL) -> Int {
        let indexFile = gitDir.appendingPathComponent("index")
        guard let indexAttrs = try? FileManager.default.attributesOfItem(atPath: indexFile.path),
              let indexMtime = indexAttrs[.modificationDate] as? Date else {
            return 0
        }
        let ignoredDirs: Set<String> = [".git", ".build", "DerivedData", "node_modules", ".swiftpm", "Pods"]
        guard let enumerator = FileManager.default.enumerator(
            at: repoRoot,
            includingPropertiesForKeys: [.isDirectoryKey, .contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return 0 }

        var scanned = 0
        var modified = 0
        for case let fileURL as URL in enumerator {
            if ignoredDirs.contains(fileURL.lastPathComponent) {
                enumerator.skipDescendants()
                continue
            }
            scanned += 1
            if scanned > 400 { break }
            guard let vals = try? fileURL.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey]),
                  vals.isDirectory == false,
                  let mtime = vals.contentModificationDate else { continue }
            if mtime > indexMtime.addingTimeInterval(1.0) {
                modified += 1
            }
        }
        return modified
    }

    private func parseReflogLine(_ line: String) -> (hash: String, date: Date, message: String)? {
        let tabParts = line.split(separator: "\t", maxSplits: 1)
        let meta = String(tabParts.first ?? "")
        let message = tabParts.count > 1 ? String(tabParts[1]) : ""
        let tokens = meta.split(separator: " ")
        guard tokens.count >= 5 else { return nil }
        let newSha = String(tokens[1])
        guard let unixSeconds = TimeInterval(tokens[tokens.count - 2]) else { return nil }
        return (newSha, Date(timeIntervalSince1970: unixSeconds), message)
    }

    private func sha256Short(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8))
        return digest.prefix(6).map { String(format: "%02x", $0) }.joined()
    }
}
