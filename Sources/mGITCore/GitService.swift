import Foundation

public final class GitService: Sendable {
    public static let shared = GitService()
    private let runner: GitRunner

    public init(runner: GitRunner = .shared) {
        self.runner = runner
    }

    public func isGitRepository(at url: URL) async -> Bool {
        guard let res = try? await runner.runGit(["rev-parse", "--is-inside-work-tree"], in: url) else {
            return false
        }
        return res.exitCode == 0 && res.stdout.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

    public func status(in repoURL: URL) async throws -> RepoStatus {
        let statusRes = try await runner.runGit(["status", "--porcelain=v2", "--branch", "-uall"], in: repoURL)
        guard statusRes.exitCode == 0 else {
            throw GitError.commandFailed(statusRes.stderr)
        }
        async let unstagedStat = runner.runGit(["diff", "--numstat"], in: repoURL)
        async let stagedStat = runner.runGit(["diff", "--cached", "--numstat"], in: repoURL)
        var mergedStats: [String: (Int, Int)] = [:]
        if let u = try? await unstagedStat, u.exitCode == 0 {
            mergedStats = StatusParser.parseNumstat(u.stdout)
        }
        if let s = try? await stagedStat, s.exitCode == 0 {
            for (k, v) in StatusParser.parseNumstat(s.stdout) {
                let cur = mergedStats[k] ?? (0, 0)
                mergedStats[k] = (cur.0 + v.0, cur.1 + v.1)
            }
        }
        return StatusParser.parse(statusRes.stdout, numstats: mergedStats)
    }

    public func diff(for file: FileChange, in repoURL: URL, stagedOnly: Bool = false) async throws -> FileDiff {
        if file.kind == .untracked && !stagedOnly {
            let fileURL = repoURL.appendingPathComponent(file.path)
            if let data = try? Data(contentsOf: fileURL) {
                if data.prefix(4096).contains(0) {
                    return FileDiff(path: file.path, isBinary: true)
                }
                let text = String(decoding: data, as: UTF8.self)
                return DiffParser.untrackedFileDiff(path: file.path, content: text)
            }
            return FileDiff(path: file.path)
        }

        var args = ["diff", "--no-color", "-U3"]
        if stagedOnly || (file.isStaged && !file.hasUnstagedChanges) {
            args.append("--cached")
        }
        args.append("--")
        args.append(file.path)

        let res = try await runner.runGit(args, in: repoURL)
        if res.exitCode != 0 {
            throw GitError.commandFailed(res.stderr)
        }
        return DiffParser.parse(path: file.path, rawDiff: res.stdout)
    }

    public func rawDiff(in repoURL: URL, filePath: String? = nil, staged: Bool = false) async throws -> String {
        var args = ["diff", "--no-color"]
        if staged { args.append("--cached") }
        if let filePath {
            args.append("--")
            args.append(filePath)
        }
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout
    }

    public func stage(paths: [String], in repoURL: URL) async throws {
        try await runIndex(["add", "--"], paths: paths, in: repoURL)
    }

    public func unstage(paths: [String], in repoURL: URL) async throws {
        try await runIndex(["reset", "HEAD", "--"], paths: paths, in: repoURL)
    }

    public func stageAll(in repoURL: URL) async throws {
        let res = try await runner.runGit(["add", "-A"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func unstageAll(in repoURL: URL) async throws {
        let res = try await runner.runGit(["reset", "HEAD"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func stage(_ selection: PathSelection, in repoURL: URL) async throws {
        switch selection {
        case .all: try await stageAll(in: repoURL)
        case .paths(let paths): try await stage(paths: paths, in: repoURL)
        }
    }

    public func unstage(_ selection: PathSelection, in repoURL: URL) async throws {
        switch selection {
        case .all: try await unstageAll(in: repoURL)
        case .paths(let paths): try await unstage(paths: paths, in: repoURL)
        }
    }

    /// Une liste vide est une erreur, jamais « tout ».
    private func runIndex(_ command: [String], paths: [String], in repoURL: URL) async throws {
        guard !paths.isEmpty else { throw GitError.commandFailed("Aucun fichier indiqué.") }
        let res = try await runner.runGit(command + paths, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    /// Les chemins sont relatifs à `repoURL`, comme avec git, même depuis un sous-dossier.
    /// Un chemin sans modification fait échouer toute la demande avant d'écarter quoi que ce soit.
    public func discard(_ selection: PathSelection, in repoURL: URL) async throws {
        let top = URL(fileURLWithPath: try await revParse("--show-toplevel", in: repoURL))
        let prefix = try await revParse("--show-prefix", in: repoURL)
        let changes = try await status(in: top).changes
        var targets = changes
        if case .paths(let paths) = selection {
            let wanted = paths.map { Self.rootRelative($0, prefix: prefix, top: top) }
            let unknown = zip(paths, wanted).filter { pair in !changes.contains { $0.path == pair.1 } }.map(\.0)
            guard unknown.isEmpty else {
                throw GitError.commandFailed("Aucune modification pour : \(unknown.joined(separator: ", ")) (rien n'a été écarté).")
            }
            targets = changes.filter { wanted.contains($0.path) }
        }
        try await discard(files: targets, in: top)
    }

    private func revParse(_ option: String, in repoURL: URL) async throws -> String {
        let res = try await runner.runGit(["rev-parse", option], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.trimmingCharacters(in: .newlines)
    }

    private static func rootRelative(_ path: String, prefix: String, top: URL) -> String {
        if path.hasPrefix("/") {
            let full = URL(fileURLWithPath: path).resolvingSymlinksInPath().path
            let root = top.resolvingSymlinksInPath().path + "/"
            return full.hasPrefix(root) ? String(full.dropFirst(root.count)) : path
        }
        var parts: [Substring] = []
        for part in (prefix + path).split(separator: "/") where part != "." {
            if part != ".." {
                parts.append(part)
            } else if parts.popLast() == nil {
                return path
            }
        }
        return parts.joined(separator: "/")
    }

    /// Un nom commençant par « - » serait lu par git comme une option.
    private func checkRef(_ value: String) throws {
        if value.count > 1 && value.hasPrefix("-") { throw GitError.commandFailed("Nom invalide : \(value)") }
    }

    public func stageHunk(diff: FileDiff, hunk: DiffHunk, in repoURL: URL) async throws {
        let patch = DiffParser.patch(for: diff, hunk: hunk)
        let res = try await runner.runGit(["apply", "--cached", "--whitespace=nowarn", "-"], in: repoURL, stdin: patch)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func discardHunk(diff: FileDiff, hunk: DiffHunk, in repoURL: URL) async throws {
        let patch = DiffParser.patch(for: diff, hunk: hunk)
        let res = try await runner.runGit(["apply", "-R", "--whitespace=nowarn", "-"], in: repoURL, stdin: patch)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func discard(files: [FileChange], in repoURL: URL) async throws {
        let tracked = files.filter { $0.kind != .untracked }.map(\.path)
        let untracked = files.filter { $0.kind == .untracked }.map(\.path)

        if !tracked.isEmpty {
            // Noms exacts : sans cela « a[1].txt » est un motif qui écarterait aussi « a1.txt ».
            let res = try await runner.runGit(["--literal-pathspecs", "checkout", "--"] + tracked, in: repoURL)
            guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        }
        for path in untracked {
            let target = repoURL.appendingPathComponent(path)
            try? FileManager.default.removeItem(at: target)
        }
    }

    public func commit(summary: String, description: String = "", amend: Bool = false, in repoURL: URL) async throws {
        let trimmedSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSummary.isEmpty else {
            throw GitError.commandFailed("Le résumé du commit ne peut pas être vide.")
        }
        var args = ["commit"]
        if amend { args.append("--amend") }
        args.append(contentsOf: ["-m", trimmedSummary])
        let trimmedDesc = description.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedDesc.isEmpty {
            args.append(contentsOf: ["-m", trimmedDesc])
        }
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func undoLastCommit(in repoURL: URL) async throws {
        let res = try await runner.runGit(["reset", "--soft", "HEAD~1"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func log(limit: Int = 50, in repoURL: URL) async throws -> [CommitItem] {
        let sep = "\u{1F}"
        let rec = "\u{1E}"
        let format = ["%H", "%h", "%s", "%b", "%an", "%ae", "%cr", "%aI"].joined(separator: sep) + rec
        let res = try await runner.runGit(["log", "-n", "\(limit)", "--pretty=format:\(format)"], in: repoURL)
        if res.exitCode != 0 {
            if res.stderr.contains("does not have any commits") { return [] }
            throw GitError.commandFailed(res.stderr)
        }

        var commits: [CommitItem] = []
        for rawRecord in res.stdout.split(separator: Character(rec)) {
            let fields = rawRecord.split(separator: Character(sep), omittingEmptySubsequences: false).map {
                String($0).trimmingCharacters(in: .newlines)
            }
            guard fields.count >= 8 else { continue }
            commits.append(CommitItem(
                sha: fields[0],
                shortSha: fields[1],
                subject: fields[2],
                body: fields[3],
                authorName: fields[4],
                authorEmail: fields[5],
                relativeDate: fields[6],
                isoDate: fields[7]
            ))
        }
        return commits
    }

    public func showCommitDiff(sha: String, in repoURL: URL) async throws -> FileDiff {
        try checkRef(sha)
        let res = try await runner.runGit(["show", "--no-color", "--format=", sha], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return DiffParser.parse(path: sha, rawDiff: res.stdout)
    }

    public func revertCommit(sha: String, in repoURL: URL) async throws {
        let res = try await runner.runGit(["revert", "--no-edit", sha], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func branches(in repoURL: URL) async throws -> [BranchItem] {
        let format = "%(HEAD)|%(refname:short)|%(upstream:short)|%(committerdate:relative)"
        let res = try await runner.runGit(["for-each-ref", "--sort=-committerdate", "--format=\(format)", "refs/heads"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 4 else { return nil }
            return BranchItem(
                name: parts[1],
                isCurrent: parts[0] == "*",
                isRemote: false,
                upstream: parts[2].isEmpty ? nil : parts[2],
                lastCommitDate: parts[3]
            )
        }
    }

    public func createBranch(named name: String, checkout: Bool = true, in repoURL: URL) async throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw GitError.commandFailed("Nom de branche vide.") }
        let args = checkout ? ["checkout", "-b", clean] : ["branch", clean]
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func checkoutBranch(named name: String, in repoURL: URL) async throws {
        try checkRef(name)
        let res = try await runner.runGit(["checkout", name, "--"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func mergeBranch(named name: String, in repoURL: URL) async throws {
        try checkRef(name)
        let res = try await runner.runGit(["merge", name], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func deleteBranch(named name: String, force: Bool = false, in repoURL: URL) async throws {
        try checkRef(name)
        let res = try await runner.runGit(["branch", force ? "-D" : "-d", name], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func stashList(in repoURL: URL) async throws -> [StashItem] {
        let res = try await runner.runGit(["stash", "list", "--pretty=format:%gd|%gs|%cr"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 3 else { return nil }
            return StashItem(ref: parts[0], message: parts[1], relativeDate: parts[2])
        }
    }

    public func stashPush(message: String? = nil, in repoURL: URL) async throws {
        var args = ["stash", "push", "-u"]
        if let message, !message.isEmpty {
            args.append(contentsOf: ["-m", message])
        }
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func stashPop(in repoURL: URL) async throws {
        let res = try await runner.runGit(["stash", "pop"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func fetch(in repoURL: URL) async throws {
        let res = try await runner.runGit(["fetch", "--prune"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func pull(in repoURL: URL) async throws {
        let res = try await runner.runGit(["pull", "--ff-only"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func push(in repoURL: URL, setUpstreamBranch: String? = nil) async throws {
        let args: [String]
        if let branch = setUpstreamBranch {
            args = ["push", "-u", "origin", branch]
        } else {
            args = ["push"]
        }
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func clone(url: String, into destination: URL) async throws {
        try checkRef(url)
        let res = try await runner.runGit(["clone", url, destination.path], in: destination.deletingLastPathComponent())
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func initRepository(at destination: URL) async throws {
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let res = try await runner.runGit(["init", "-b", "main"], in: destination)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func globalGitUser() async -> (name: String, email: String) {
        let name = (try? await runner.runGit(["config", "--global", "user.name"], in: nil))?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let email = (try? await runner.runGit(["config", "--global", "user.email"], in: nil))?.stdout.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return (name, email)
    }

    public func ghAccountStatus() async -> String {
        guard let res = try? await runner.runGH(["auth", "status"], in: nil) else {
            return "gh non installé"
        }
        let combined = res.stdout + "\n" + res.stderr
        if res.exitCode == 0 {
            for line in combined.split(whereSeparator: \.isNewline) {
                if line.contains("Logged in to") {
                    return String(line).trimmingCharacters(in: .whitespaces)
                }
            }
            return "Connecté"
        }
        return "Non connecté"
    }

    public func listPullRequests(in repoURL: URL) async throws -> [PullRequestItem] {
        let res = try await runner.runGH(
            ["pr", "list", "--state", "open", "--json", "number,title,body,state,author,headRefName,baseRefName,url,statusCheckRollup"],
            in: repoURL
        )
        guard res.exitCode == 0 else {
            throw GitError.commandFailed(res.stderr)
        }
        guard let data = res.stdout.data(using: .utf8),
              let rawArray = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return rawArray.compactMap { item in
            guard let number = item["number"] as? Int,
                  let title = item["title"] as? String else { return nil }
            let authorObj = item["author"] as? [String: Any]
            let author = authorObj?["login"] as? String ?? ""
            let checks = item["statusCheckRollup"] as? [[String: Any]] ?? []
            let checksState: String
            if checks.isEmpty {
                checksState = "NONE"
            } else if checks.contains(where: { ($0["conclusion"] as? String) == "FAILURE" }) {
                checksState = "FAILURE"
            } else if checks.allSatisfy({ ($0["conclusion"] as? String) == "SUCCESS" }) {
                checksState = "SUCCESS"
            } else {
                checksState = "PENDING"
            }
            return PullRequestItem(
                number: number,
                title: title,
                body: item["body"] as? String ?? "",
                state: item["state"] as? String ?? "OPEN",
                author: author,
                headRefName: item["headRefName"] as? String ?? "",
                baseRefName: item["baseRefName"] as? String ?? "main",
                url: item["url"] as? String ?? "",
                checksState: checksState
            )
        }
    }

    public func createPullRequest(title: String, body: String, base: String, in repoURL: URL) async throws -> String {
        let res = try await runner.runGH(
            ["pr", "create", "--title", title, "--body", body, "--base", base],
            in: repoURL
        )
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Mapping visuel & commandes GitUp

    public func commitGraph(limit: Int = 120, in repoURL: URL) async throws -> CommitGraph {
        let sep = "\u{1F}"
        let rec = "\u{1E}"
        let format = ["%H", "%h", "%P", "%s", "%an", "%cr", "%D"].joined(separator: sep) + rec
        let res = try await runner.runGit(
            ["log", "--all", "--topo-order", "-n", "\(limit)", "--pretty=format:\(format)"],
            in: repoURL
        )
        if res.exitCode != 0 {
            if res.stderr.contains("does not have any commits") { return CommitGraph() }
            throw GitError.commandFailed(res.stderr)
        }
        return GraphLayout.build(from: res.stdout)
    }

    public func headSha(in repoURL: URL) async -> String? {
        guard let res = try? await runner.runGit(["rev-parse", "HEAD"], in: repoURL),
              res.exitCode == 0 else { return nil }
        let s = res.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }

    public func createBranch(named name: String, at targetSha: String, checkout: Bool = true, in repoURL: URL) async throws {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw GitError.commandFailed("Nom de branche vide.") }
        let args = checkout ? ["checkout", "-b", clean, targetSha] : ["branch", clean, targetSha]
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func cherryPick(sha: String, in repoURL: URL) async throws {
        try checkRef(sha)
        let res = try await runner.runGit(["cherry-pick", sha], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func rebase(onto target: String, in repoURL: URL) async throws {
        try checkRef(target)
        let res = try await runner.runGit(["rebase", target], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr.isEmpty ? res.stdout : res.stderr) }
    }

    public func reset(to target: String, mode: String = "soft", in repoURL: URL) async throws {
        try checkRef(target)
        let flag: String
        switch mode.lowercased() {
        case "mixed": flag = "--mixed"
        case "hard": flag = "--hard"
        default: flag = "--soft"
        }
        let res = try await runner.runGit(["reset", flag, target, "--"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func squashLast(count: Int, message: String, in repoURL: URL) async throws {
        guard count >= 2 else { throw GitError.commandFailed("Il faut au moins 2 commits pour un squash.") }
        let resetRes = try await runner.runGit(["reset", "--soft", "HEAD~\(count)"], in: repoURL)
        guard resetRes.exitCode == 0 else { throw GitError.commandFailed(resetRes.stderr) }
        try await commit(summary: message, in: repoURL)
    }

    public func listTags(in repoURL: URL) async throws -> [TagItem] {
        let res = try await runner.runGit(
            ["tag", "-l", "--sort=-creatordate", "--format=%(refname:short)|%(objectname:short)|%(contents:subject)"],
            in: repoURL
        )
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2 else { return nil }
            return TagItem(name: parts[0], shortSha: parts[1], subject: parts.count > 2 ? parts[2] : "")
        }
    }

    public func createTag(named name: String, at sha: String? = nil, in repoURL: URL) async throws {
        try checkRef(name)
        try checkRef(sha ?? "")
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { throw GitError.commandFailed("Nom de tag vide.") }
        var args = ["tag", clean]
        if let sha, !sha.isEmpty { args.append(sha) }
        let res = try await runner.runGit(args, in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func deleteTag(named name: String, in repoURL: URL) async throws {
        try checkRef(name)
        let res = try await runner.runGit(["tag", "-d", name], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
    }

    public func reflog(limit: Int = 25, in repoURL: URL) async throws -> [ReflogEntry] {
        let sep = "\u{1F}"
        let rec = "\u{1E}"
        let format = ["%gd", "%H", "%h", "%gs", "%cr"].joined(separator: sep) + rec
        let res = try await runner.runGit(["reflog", "-n", "\(limit)", "--pretty=format:\(format)"], in: repoURL)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return res.stdout.split(separator: Character(rec)).compactMap { raw in
            let fields = raw.split(separator: Character(sep), omittingEmptySubsequences: false).map {
                String($0).trimmingCharacters(in: .newlines)
            }
            guard fields.count >= 5 else { return nil }
            return ReflogEntry(
                selector: fields[0],
                sha: fields[1],
                shortSha: fields[2],
                action: fields[3],
                relativeDate: fields[4]
            )
        }
    }
}
