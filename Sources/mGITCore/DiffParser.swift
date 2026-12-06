import Foundation

public enum DiffParser {
    public static func parse(path: String, rawDiff: String) -> FileDiff {
        if rawDiff.contains("Binary files ") || rawDiff.contains("GIT binary patch") {
            return FileDiff(path: path, isBinary: true)
        }

        var rawHeader: [String] = []
        var hunks: [DiffHunk] = []
        var currentHeader: String?
        var currentOldStart = 0
        var currentOldCount = 0
        var currentNewStart = 0
        var currentNewCount = 0
        var oldLine = 0
        var newLine = 0
        var currentLines: [DiffLine] = []
        var lineCounter = 0
        var totalAdd = 0
        var totalDel = 0

        func flushHunk() {
            if let header = currentHeader {
                hunks.append(DiffHunk(
                    id: hunks.count,
                    header: header,
                    oldStart: currentOldStart,
                    oldCount: currentOldCount,
                    newStart: currentNewStart,
                    newCount: currentNewCount,
                    lines: currentLines
                ))
                currentLines = []
                currentHeader = nil
            }
        }

        let lines = rawDiff.components(separatedBy: "\n")
        for line in lines {
            if line.hasPrefix("diff --git") || line.hasPrefix("index ")
                || line.hasPrefix("--- ") || line.hasPrefix("+++ ")
                || line.hasPrefix("new file mode") || line.hasPrefix("deleted file mode")
                || line.hasPrefix("old mode") || line.hasPrefix("new mode")
                || line.hasPrefix("rename from") || line.hasPrefix("rename to") {
                if currentHeader == nil {
                    rawHeader.append(line)
                }
                continue
            }

            if line.hasPrefix("@@ ") {
                flushHunk()
                currentHeader = line
                let parsed = parseHunkHeader(line)
                currentOldStart = parsed.0
                currentOldCount = parsed.1
                currentNewStart = parsed.2
                currentNewCount = parsed.3
                oldLine = currentOldStart
                newLine = currentNewStart
                continue
            }

            guard currentHeader != nil else { continue }
            if line.hasPrefix("\\ No newline at end of file") {
                continue
            }

            if line.hasPrefix("+") {
                lineCounter += 1
                totalAdd += 1
                currentLines.append(DiffLine(
                    id: lineCounter,
                    kind: .addition,
                    oldLineNumber: nil,
                    newLineNumber: newLine,
                    content: String(line.dropFirst())
                ))
                newLine += 1
            } else if line.hasPrefix("-") {
                lineCounter += 1
                totalDel += 1
                currentLines.append(DiffLine(
                    id: lineCounter,
                    kind: .deletion,
                    oldLineNumber: oldLine,
                    newLineNumber: nil,
                    content: String(line.dropFirst())
                ))
                oldLine += 1
            } else if line.hasPrefix(" ") {
                lineCounter += 1
                currentLines.append(DiffLine(
                    id: lineCounter,
                    kind: .context,
                    oldLineNumber: oldLine,
                    newLineNumber: newLine,
                    content: String(line.dropFirst())
                ))
                oldLine += 1
                newLine += 1
            }
        }

        flushHunk()

        return FileDiff(
            path: path,
            isBinary: false,
            rawHeader: rawHeader,
            hunks: hunks,
            additions: totalAdd,
            deletions: totalDel
        )
    }

    /// Construit un diff synthétique pour un fichier non suivi (untracked).
    public static func untrackedFileDiff(path: String, content: String) -> FileDiff {
        let rawLines = content.components(separatedBy: "\n")
        var diffLines: [DiffLine] = []
        for (idx, line) in rawLines.enumerated() {
            diffLines.append(DiffLine(
                id: idx + 1,
                kind: .addition,
                oldLineNumber: nil,
                newLineNumber: idx + 1,
                content: line
            ))
        }
        let hunk = DiffHunk(
            id: 0,
            header: "@@ -0,0 +1,\(rawLines.count) @@ \(path)",
            oldStart: 0,
            oldCount: 0,
            newStart: 1,
            newCount: rawLines.count,
            lines: diffLines
        )
        return FileDiff(
            path: path,
            isBinary: false,
            rawHeader: ["--- /dev/null", "+++ b/\(path)"],
            hunks: [hunk],
            additions: rawLines.count,
            deletions: 0
        )
    }

    /// Projette un hunk unifié en lignes côte à côte.
    public static func splitRows(for hunk: DiffHunk) -> [SplitDiffRow] {
        var rows: [SplitDiffRow] = []
        var idx = 0
        var rowId = 0

        while idx < hunk.lines.count {
            let line = hunk.lines[idx]
            if line.kind == .context {
                rowId += 1
                rows.append(SplitDiffRow(id: rowId, left: line, right: line))
                idx += 1
            } else {
                var dels: [DiffLine] = []
                var adds: [DiffLine] = []
                while idx < hunk.lines.count && hunk.lines[idx].kind == .deletion {
                    dels.append(hunk.lines[idx])
                    idx += 1
                }
                while idx < hunk.lines.count && hunk.lines[idx].kind == .addition {
                    adds.append(hunk.lines[idx])
                    idx += 1
                }
                let count = max(dels.count, adds.count)
                for i in 0..<count {
                    rowId += 1
                    let l = i < dels.count ? dels[i] : nil
                    let r = i < adds.count ? adds[i] : nil
                    rows.append(SplitDiffRow(id: rowId, left: l, right: r))
                }
            }
        }
        return rows
    }

    /// Reconstruit un patch git valide pour un seul hunk (permet `git apply --cached` ou `-R`).
    public static func patch(for diff: FileDiff, hunk: DiffHunk) -> String {
        var out: [String] = []
        if diff.rawHeader.isEmpty {
            out.append("diff --git a/\(diff.path) b/\(diff.path)")
            out.append("--- a/\(diff.path)")
            out.append("+++ b/\(diff.path)")
        } else {
            out.append(contentsOf: diff.rawHeader)
        }
        out.append(hunk.header)
        for line in hunk.lines {
            switch line.kind {
            case .context: out.append(" " + line.content)
            case .addition: out.append("+" + line.content)
            case .deletion: out.append("-" + line.content)
            }
        }
        return out.joined(separator: "\n") + "\n"
    }

    private static func parseHunkHeader(_ header: String) -> (Int, Int, Int, Int) {
        // @@ -42,10 +42,16 @@ ...
        let parts = header.split(separator: " ")
        guard parts.count >= 3 else { return (1, 0, 1, 0) }
        let oldRange = parseRange(String(parts[1].dropFirst()))
        let newRange = parseRange(String(parts[2].dropFirst()))
        return (oldRange.0, oldRange.1, newRange.0, newRange.1)
    }

    private static func parseRange(_ token: String) -> (Int, Int) {
        let pieces = token.split(separator: ",")
        let start = Int(pieces.first ?? "1") ?? 1
        let count = pieces.count > 1 ? (Int(pieces[1]) ?? 1) : 1
        return (start, count)
    }
}
