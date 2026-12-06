import Foundation

public enum GraphLayout {
    /// Parse `git log --all --topo-order` et calcule les pistes (lanes) et arêtes du graphe façon GitUp.
    public static func build(from rawOutput: String) -> CommitGraph {
        let sep = "\u{1F}"
        let rec = "\u{1E}"
        var rawNodes: [GraphNode] = []

        for record in rawOutput.split(separator: Character(rec)) {
            let fields = record.split(separator: Character(sep), omittingEmptySubsequences: false).map {
                String($0).trimmingCharacters(in: .newlines)
            }
            guard fields.count >= 7 else { continue }
            let sha = fields[0]
            let shortSha = fields[1]
            let parents = fields[2].split(separator: " ").map(String.init)
            let subject = fields[3]
            let author = fields[4]
            let relDate = fields[5]
            let (refs, isHead) = parseDecorations(fields[6])

            rawNodes.append(GraphNode(
                sha: sha,
                shortSha: shortSha,
                parents: parents,
                subject: subject,
                authorName: author,
                relativeDate: relDate,
                refs: refs,
                row: rawNodes.count,
                lane: 0,
                colorIndex: 0,
                isHead: isHead
            ))
        }

        guard !rawNodes.isEmpty else { return CommitGraph() }

        // Attribution topologique des pistes (lanes)
        var activeLanes: [String?] = []
        var shaToRow: [String: Int] = [:]
        var nodes = rawNodes
        var maxLanes = 1

        for i in 0..<nodes.count {
            let sha = nodes[i].sha
            shaToRow[sha] = i

            let lane: Int
            if let existing = activeLanes.firstIndex(of: sha) {
                lane = existing
            } else if let empty = activeLanes.firstIndex(where: { $0 == nil }) {
                lane = empty
                activeLanes[empty] = sha
            } else {
                lane = activeLanes.count
                activeLanes.append(sha)
            }

            nodes[i].row = i
            nodes[i].lane = lane
            nodes[i].colorIndex = lane % 6

            // Remplacer ce SHA dans les pistes actives par son premier parent
            if let firstParent = nodes[i].parents.first {
                if activeLanes.contains(firstParent) {
                    activeLanes[lane] = nil
                } else {
                    activeLanes[lane] = firstParent
                }
            } else {
                activeLanes[lane] = nil
            }

            // Nettoyer les éventuels doublons de ce SHA dans d'autres pistes
            for j in 0..<activeLanes.count where j != lane && activeLanes[j] == sha {
                activeLanes[j] = nil
            }

            // Assigner les parents secondaires (merges) à des pistes libres
            for extraParent in nodes[i].parents.dropFirst() {
                if !activeLanes.contains(extraParent) {
                    if let empty = activeLanes.firstIndex(where: { $0 == nil }) {
                        activeLanes[empty] = extraParent
                    } else {
                        activeLanes.append(extraParent)
                    }
                }
            }

            // Couper les pistes nil de fin
            while activeLanes.last == Optional<String>.none {
                activeLanes.removeLast()
            }
            maxLanes = max(maxLanes, max(lane + 1, activeLanes.count))
        }

        // Construire les arêtes vers les parents présents dans la fenêtre du graphe
        var edges: [GraphEdge] = []
        for node in nodes {
            for (pIdx, parentSha) in node.parents.enumerated() {
                guard let parentRow = shaToRow[parentSha] else { continue }
                let parentNode = nodes[parentRow]
                let color = pIdx == 0 ? node.colorIndex : parentNode.colorIndex
                edges.append(GraphEdge(
                    fromRow: node.row,
                    fromLane: node.lane,
                    toRow: parentRow,
                    toLane: parentNode.lane,
                    colorIndex: color
                ))
            }
        }

        return CommitGraph(nodes: nodes, edges: edges, maxLanes: maxLanes)
    }

    private static func parseDecorations(_ raw: String) -> ([GitRefBadge], Bool) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ([], false) }

        var badges: [GitRefBadge] = []
        var isHead = false

        for token in trimmed.split(separator: ",").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if token == "HEAD" {
                isHead = true
                badges.append(GitRefBadge(name: "HEAD", kind: .head))
            } else if token.hasPrefix("HEAD -> ") {
                isHead = true
                let branch = String(token.dropFirst("HEAD -> ".count))
                badges.append(GitRefBadge(name: branch, kind: .head))
            } else if token.hasPrefix("tag: ") {
                let tag = String(token.dropFirst("tag: ".count))
                badges.append(GitRefBadge(name: tag, kind: .tag))
            } else if token.contains("/") {
                badges.append(GitRefBadge(name: token, kind: .remoteBranch))
            } else if !token.isEmpty {
                badges.append(GitRefBadge(name: token, kind: .localBranch))
            }
        }
        return (badges, isHead)
    }
}
