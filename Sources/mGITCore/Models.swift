import Foundation

public struct Repository: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var path: String
    public var lastOpened: Date

    public init(id: UUID = UUID(), name: String, path: String, lastOpened: Date = Date()) {
        self.id = id
        self.name = name
        self.path = path
        self.lastOpened = lastOpened
    }

    public var url: URL { URL(fileURLWithPath: path) }

    public var monogram: String {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return "GT" }
        let chars = Array(cleaned)
        if chars.count >= 2 {
            return String(chars[0]) + String(chars[1])
        }
        return String(chars[0]).uppercased()
    }
}

public enum FileChangeKind: String, Codable, Hashable, Sendable {
    case modified = "M"
    case added = "A"
    case deleted = "D"
    case renamed = "R"
    case untracked = "?"
    case conflicted = "U"
}

public struct FileChange: Identifiable, Codable, Hashable, Sendable {
    public var id: String { path }
    public var path: String
    public var oldPath: String?
    public var kind: FileChangeKind
    public var isStaged: Bool
    public var hasUnstagedChanges: Bool
    public var additions: Int
    public var deletions: Int

    public init(
        path: String,
        oldPath: String? = nil,
        kind: FileChangeKind,
        isStaged: Bool,
        hasUnstagedChanges: Bool,
        additions: Int = 0,
        deletions: Int = 0
    ) {
        self.path = path
        self.oldPath = oldPath
        self.kind = kind
        self.isStaged = isStaged
        self.hasUnstagedChanges = hasUnstagedChanges
        self.additions = additions
        self.deletions = deletions
    }

    public var directoryPart: String {
        let ns = path as NSString
        let dir = ns.deletingLastPathComponent
        return dir.isEmpty ? "" : dir + "/"
    }

    public var fileNamePart: String {
        (path as NSString).lastPathComponent
    }
}

public struct RepoStatus: Codable, Hashable, Sendable {
    public var branch: String
    public var upstream: String?
    public var ahead: Int
    public var behind: Int
    public var changes: [FileChange]

    public init(
        branch: String = "main",
        upstream: String? = nil,
        ahead: Int = 0,
        behind: Int = 0,
        changes: [FileChange] = []
    ) {
        self.branch = branch
        self.upstream = upstream
        self.ahead = ahead
        self.behind = behind
        self.changes = changes
    }
}

public enum DiffLineKind: String, Codable, Hashable, Sendable {
    case context
    case addition
    case deletion
}

public struct DiffLine: Identifiable, Codable, Hashable, Sendable {
    public var id: Int
    public var kind: DiffLineKind
    public var oldLineNumber: Int?
    public var newLineNumber: Int?
    public var content: String

    public init(id: Int, kind: DiffLineKind, oldLineNumber: Int?, newLineNumber: Int?, content: String) {
        self.id = id
        self.kind = kind
        self.oldLineNumber = oldLineNumber
        self.newLineNumber = newLineNumber
        self.content = content
    }
}

public struct DiffHunk: Identifiable, Codable, Hashable, Sendable {
    public var id: Int
    public var header: String
    public var oldStart: Int
    public var oldCount: Int
    public var newStart: Int
    public var newCount: Int
    public var lines: [DiffLine]

    public init(
        id: Int,
        header: String,
        oldStart: Int,
        oldCount: Int,
        newStart: Int,
        newCount: Int,
        lines: [DiffLine]
    ) {
        self.id = id
        self.header = header
        self.oldStart = oldStart
        self.oldCount = oldCount
        self.newStart = newStart
        self.newCount = newCount
        self.lines = lines
    }
}

public struct FileDiff: Codable, Hashable, Sendable {
    public var path: String
    public var isBinary: Bool
    public var rawHeader: [String]
    public var hunks: [DiffHunk]
    public var additions: Int
    public var deletions: Int

    public init(
        path: String,
        isBinary: Bool = false,
        rawHeader: [String] = [],
        hunks: [DiffHunk] = [],
        additions: Int = 0,
        deletions: Int = 0
    ) {
        self.path = path
        self.isBinary = isBinary
        self.rawHeader = rawHeader
        self.hunks = hunks
        self.additions = additions
        self.deletions = deletions
    }
}

public struct SplitDiffRow: Identifiable, Hashable, Sendable {
    public var id: Int
    public var left: DiffLine?
    public var right: DiffLine?

    public init(id: Int, left: DiffLine?, right: DiffLine?) {
        self.id = id
        self.left = left
        self.right = right
    }
}

public struct CommitItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { sha }
    public var sha: String
    public var shortSha: String
    public var subject: String
    public var body: String
    public var authorName: String
    public var authorEmail: String
    public var relativeDate: String
    public var isoDate: String

    public init(
        sha: String,
        shortSha: String,
        subject: String,
        body: String = "",
        authorName: String,
        authorEmail: String,
        relativeDate: String,
        isoDate: String = ""
    ) {
        self.sha = sha
        self.shortSha = shortSha
        self.subject = subject
        self.body = body
        self.authorName = authorName
        self.authorEmail = authorEmail
        self.relativeDate = relativeDate
        self.isoDate = isoDate
    }

    public var authorInitial: String {
        String(authorName.trimmingCharacters(in: .whitespaces).prefix(1)).uppercased()
    }
}

public struct BranchItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var isCurrent: Bool
    public var isRemote: Bool
    public var upstream: String?
    public var lastCommitDate: String

    public init(
        name: String,
        isCurrent: Bool,
        isRemote: Bool = false,
        upstream: String? = nil,
        lastCommitDate: String = ""
    ) {
        self.name = name
        self.isCurrent = isCurrent
        self.isRemote = isRemote
        self.upstream = upstream
        self.lastCommitDate = lastCommitDate
    }
}

public struct StashItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { ref }
    public var ref: String
    public var message: String
    public var relativeDate: String

    public init(ref: String, message: String, relativeDate: String) {
        self.ref = ref
        self.message = message
        self.relativeDate = relativeDate
    }
}

public struct PullRequestItem: Identifiable, Codable, Hashable, Sendable {
    public var id: Int { number }
    public var number: Int
    public var title: String
    public var body: String
    public var state: String
    public var author: String
    public var headRefName: String
    public var baseRefName: String
    public var url: String
    public var checksState: String

    public init(
        number: Int,
        title: String,
        body: String = "",
        state: String = "OPEN",
        author: String = "",
        headRefName: String = "",
        baseRefName: String = "main",
        url: String = "",
        checksState: String = "PENDING"
    ) {
        self.number = number
        self.title = title
        self.body = body
        self.state = state
        self.author = author
        self.headRefName = headRefName
        self.baseRefName = baseRefName
        self.url = url
        self.checksState = checksState
    }
}

public struct MCPLogEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var timestamp: Date
    public var source: String
    public var method: String
    public var summary: String
    public var succeeded: Bool

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        source: String,
        method: String,
        summary: String,
        succeeded: Bool
    ) {
        self.id = id
        self.timestamp = timestamp
        self.source = source
        self.method = method
        self.summary = summary
        self.succeeded = succeeded
    }
}

public struct BridgeRequest: Codable, Sendable {
    public var source: String
    public var action: String
    public var params: [String: String]

    public init(source: String = "cli", action: String, params: [String: String] = [:]) {
        self.source = source
        self.action = action
        self.params = params
    }
}

public struct BridgeResponse: Codable, Sendable {
    public var ok: Bool
    public var message: String?
    public var jsonPayload: String?
    public var error: String?

    public init(ok: Bool, message: String? = nil, jsonPayload: String? = nil, error: String? = nil) {
        self.ok = ok
        self.message = message
        self.jsonPayload = jsonPayload
        self.error = error
    }
}

public enum GitRefKind: String, Codable, Hashable, Sendable {
    case head
    case localBranch
    case remoteBranch
    case tag
}

public struct GitRefBadge: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(kind.rawValue):\(name)" }
    public var name: String
    public var kind: GitRefKind

    public init(name: String, kind: GitRefKind) {
        self.name = name
        self.kind = kind
    }
}

public struct GraphEdge: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(fromRow):\(fromLane)->\(toRow):\(toLane)" }
    public var fromRow: Int
    public var fromLane: Int
    public var toRow: Int
    public var toLane: Int
    public var colorIndex: Int

    public init(fromRow: Int, fromLane: Int, toRow: Int, toLane: Int, colorIndex: Int) {
        self.fromRow = fromRow
        self.fromLane = fromLane
        self.toRow = toRow
        self.toLane = toLane
        self.colorIndex = colorIndex
    }
}

public struct GraphNode: Identifiable, Codable, Hashable, Sendable {
    public var id: String { sha }
    public var sha: String
    public var shortSha: String
    public var parents: [String]
    public var subject: String
    public var authorName: String
    public var relativeDate: String
    public var refs: [GitRefBadge]
    public var row: Int
    public var lane: Int
    public var colorIndex: Int
    public var isHead: Bool

    public init(
        sha: String,
        shortSha: String,
        parents: [String],
        subject: String,
        authorName: String,
        relativeDate: String,
        refs: [GitRefBadge] = [],
        row: Int = 0,
        lane: Int = 0,
        colorIndex: Int = 0,
        isHead: Bool = false
    ) {
        self.sha = sha
        self.shortSha = shortSha
        self.parents = parents
        self.subject = subject
        self.authorName = authorName
        self.relativeDate = relativeDate
        self.refs = refs
        self.row = row
        self.lane = lane
        self.colorIndex = colorIndex
        self.isHead = isHead
    }
}

public struct CommitGraph: Codable, Hashable, Sendable {
    public var nodes: [GraphNode]
    public var edges: [GraphEdge]
    public var maxLanes: Int

    public init(nodes: [GraphNode] = [], edges: [GraphEdge] = [], maxLanes: Int = 1) {
        self.nodes = nodes
        self.edges = edges
        self.maxLanes = maxLanes
    }
}

public struct ReflogEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: String { "\(selector):\(shortSha)" }
    public var selector: String
    public var sha: String
    public var shortSha: String
    public var action: String
    public var relativeDate: String

    public init(selector: String, sha: String, shortSha: String, action: String, relativeDate: String) {
        self.selector = selector
        self.sha = sha
        self.shortSha = shortSha
        self.action = action
        self.relativeDate = relativeDate
    }
}

public struct TagItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { name }
    public var name: String
    public var shortSha: String
    public var subject: String

    public init(name: String, shortSha: String, subject: String) {
        self.name = name
        self.shortSha = shortSha
        self.subject = subject
    }
}
