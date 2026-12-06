import Foundation

public enum StatusParser {
    /// Parse `git status --porcelain=v2 --branch -uall` output.
    public static func parse(_ output: String, numstats: [String: (Int, Int)] = [:]) -> RepoStatus {
        var branch = "HEAD"
        var upstream: String?
        var ahead = 0
        var behind = 0
        var changes: [FileChange] = []

        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            if line.hasPrefix("# branch.head ") {
                branch = String(line.dropFirst("# branch.head ".count))
            } else if line.hasPrefix("# branch.upstream ") {
                upstream = String(line.dropFirst("# branch.upstream ".count))
            } else if line.hasPrefix("# branch.ab ") {
                let parts = line.dropFirst("# branch.ab ".count).split(separator: " ")
                for part in parts {
                    if part.hasPrefix("+"), let v = Int(part.dropFirst()) {
                        ahead = v
                    } else if part.hasPrefix("-"), let v = Int(part.dropFirst()) {
                        behind = v
                    }
                }
            } else if line.hasPrefix("1 ") {
                // 1 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <path>
                let components = line.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: false)
                guard components.count >= 9 else { continue }
                let xy = Array(components[1])
                let x = xy.first ?? "."
                let y = xy.count > 1 ? xy[1] : "."
                let path = unquote(String(components[8]))
                let kind = changeKind(x: x, y: y)
                let stats = numstats[path] ?? (0, 0)
                changes.append(FileChange(
                    path: path,
                    kind: kind,
                    isStaged: x != ".",
                    hasUnstagedChanges: y != ".",
                    additions: stats.0,
                    deletions: stats.1
                ))
            } else if line.hasPrefix("2 ") {
                // 2 <XY> <sub> <mH> <mI> <mW> <hH> <hI> <X><score> <path><tab><origPath>
                let components = line.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: false)
                guard components.count >= 10 else { continue }
                let xy = Array(components[1])
                let x = xy.first ?? "."
                let y = xy.count > 1 ? xy[1] : "."
                let paths = String(components[9]).split(separator: "\t", maxSplits: 1)
                let newPath = unquote(String(paths.first ?? ""))
                let oldPath = paths.count > 1 ? unquote(String(paths[1])) : nil
                let stats = numstats[newPath] ?? (0, 0)
                changes.append(FileChange(
                    path: newPath,
                    oldPath: oldPath,
                    kind: .renamed,
                    isStaged: x != ".",
                    hasUnstagedChanges: y != ".",
                    additions: stats.0,
                    deletions: stats.1
                ))
            } else if line.hasPrefix("u ") {
                let components = line.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: false)
                guard components.count >= 11 else { continue }
                let path = unquote(String(components[10]))
                let stats = numstats[path] ?? (0, 0)
                changes.append(FileChange(
                    path: path,
                    kind: .conflicted,
                    isStaged: false,
                    hasUnstagedChanges: true,
                    additions: stats.0,
                    deletions: stats.1
                ))
            } else if line.hasPrefix("? ") {
                let path = unquote(String(line.dropFirst(2)))
                let stats = numstats[path] ?? (0, 0)
                changes.append(FileChange(
                    path: path,
                    kind: .untracked,
                    isStaged: false,
                    hasUnstagedChanges: true,
                    additions: stats.0,
                    deletions: stats.1
                ))
            }
        }

        return RepoStatus(branch: branch, upstream: upstream, ahead: ahead, behind: behind, changes: changes)
    }

    public static func parseNumstat(_ output: String) -> [String: (Int, Int)] {
        var result: [String: (Int, Int)] = [:]
        for line in output.split(whereSeparator: \.isNewline) {
            let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { continue }
            let add = Int(parts[0]) ?? 0
            let del = Int(parts[1]) ?? 0
            let path = unquote(String(parts[2]))
            let existing = result[path] ?? (0, 0)
            result[path] = (existing.0 + add, existing.1 + del)
        }
        return result
    }

    private static func changeKind(x: Character, y: Character) -> FileChangeKind {
        let code = x != "." ? x : y
        switch code {
        case "A": return .added
        case "D": return .deleted
        case "R", "C": return .renamed
        case "U": return .conflicted
        default: return .modified
        }
    }

    private static func unquote(_ path: String) -> String {
        guard path.hasPrefix("\""), path.hasSuffix("\""), path.count >= 2 else { return path }
        return String(path.dropFirst().dropLast())
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }
}
