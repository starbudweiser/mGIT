import AppKit
import Darwin
import Foundation
import mGITCore

final class MCPBridgeServer: @unchecked Sendable {
    static let shared = MCPBridgeServer()

    private let queue = DispatchQueue(label: "fr.stephan.mgit.bridge", qos: .userInitiated)
    private var serverFD: Int32 = -1
    private var running = false

    private init() {}

    func start() {
        queue.async { [weak self] in
            self?.startLocked()
        }
    }

    func stop() {
        queue.async { [weak self] in
            guard let self else { return }
            self.running = false
            if self.serverFD >= 0 {
                close(self.serverFD)
                self.serverFD = -1
            }
            unlink(AppPaths.socketPath)
            Task { @MainActor in
                AppState.shared.mcpBridgeRunning = false
            }
        }
    }

    private func startLocked() {
        guard !running else { return }
        let path = AppPaths.socketPath
        unlink(path)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        guard path.utf8.count < maxLen else {
            close(fd)
            return
        }
        _ = path.withCString { cstr in
            withUnsafeMutablePointer(to: &addr.sun_path.0) { dest in
                strncpy(dest, cstr, maxLen - 1)
            }
        }

        let bound = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bound == 0 else {
            close(fd)
            return
        }
        chmod(path, 0o600)
        guard listen(fd, 16) == 0 else {
            close(fd)
            return
        }

        serverFD = fd
        running = true
        Task { @MainActor in
            AppState.shared.mcpBridgeRunning = true
        }

        while running {
            let clientFD = accept(fd, nil, nil)
            if clientFD < 0 {
                if !running { break }
                continue
            }
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                self?.handleClient(fd: clientFD)
            }
        }
    }

    private func handleClient(fd: Int32) {
        defer { close(fd) }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = read(fd, &buffer, buffer.count)
            if n > 0 {
                data.append(buffer, count: n)
                if buffer.prefix(n).contains(0x0A) { break }
            } else {
                break
            }
        }

        let response: BridgeResponse
        if let req = try? JSONDecoder().decode(BridgeRequest.self, from: data) {
            let sem = DispatchSemaphore(value: 0)
            var result = BridgeResponse(ok: false, error: "Erreur interne")
            Task {
                result = await self.dispatch(req)
                sem.signal()
            }
            sem.wait()
            response = result
        } else {
            response = BridgeResponse(ok: false, error: "Requête JSON invalide.")
        }

        if var out = try? JSONEncoder().encode(response) {
            out.append(0x0A)
            _ = out.withUnsafeBytes { raw in
                write(fd, raw.baseAddress, out.count)
            }
        }
    }

    private func dispatch(_ req: BridgeRequest) async -> BridgeResponse {
        let git = GitService.shared
        let store = RepoStore.shared

        func resolveRepoURL() async -> URL? {
            if let explicit = req.params["repo"], !explicit.isEmpty {
                if let found = store.resolve(query: explicit) { return found.url }
                let expanded = (explicit as NSString).expandingTildeInPath
                if FileManager.default.fileExists(atPath: expanded) {
                    return URL(fileURLWithPath: expanded)
                }
            }
            return await MainActor.run { AppState.shared.currentRepo?.url }
        }

        func requireGuardIfNeeded(action: String, detail: String) async -> Bool {
            let needsGuard = await MainActor.run {
                AppState.shared.mcpConfirmDestructive && req.source == "mcp" && req.params["force"] != "true"
            }
            guard needsGuard else { return true }
            let hasVisibleWindow = await MainActor.run {
                NSApp.windows.contains { $0.isVisible && $0.level == .normal }
            }
            // En mode silencieux sans fenêtre visible, ne pas bloquer indéfiniment ni exécuter sans accord
            guard hasVisibleWindow else { return false }
            return await withCheckedContinuation { cont in
                Task { @MainActor in
                    AppState.shared.pendingGuard = PendingAgentGuard(
                        source: req.source,
                        action: action,
                        detail: detail
                    ) { allowed in
                        cont.resume(returning: allowed)
                    }
                }
            }
        }

        func encodeJSON<T: Encodable>(_ value: T) -> String? {
            guard let data = try? JSONEncoder().encode(value) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        do {
            let resp: BridgeResponse
            switch req.action {
            case "list_repos":
                let repos = store.load()
                resp = BridgeResponse(ok: true, message: "\(repos.count) dépôt(s)", jsonPayload: encodeJSON(repos))

            case "select_repo":
                guard let target = req.params["repo"], !target.isEmpty else {
                    throw GitError.commandFailed("Paramètre 'repo' requis.")
                }
                let url = store.resolve(query: target)?.url ?? URL(fileURLWithPath: (target as NSString).expandingTildeInPath)
                guard await git.isGitRepository(at: url) else {
                    throw GitError.invalidRepository(url.path)
                }
                let repo = store.addRepository(at: url)
                await MainActor.run { AppState.shared.selectRepository(repo) }
                resp = BridgeResponse(ok: true, message: "Dépôt actif : \(repo.name)", jsonPayload: encodeJSON(repo))

            case "add_repo":
                guard let path = req.params["path"], !path.isEmpty else {
                    throw GitError.commandFailed("Paramètre 'path' requis.")
                }
                let url = URL(fileURLWithPath: (path as NSString).expandingTildeInPath)
                guard await git.isGitRepository(at: url) else { throw GitError.invalidRepository(url.path) }
                let repo = store.addRepository(at: url)
                await MainActor.run { AppState.shared.selectRepository(repo) }
                resp = BridgeResponse(ok: true, message: "Dépôt ajouté : \(repo.name)", jsonPayload: encodeJSON(repo))

            case "clone_repo":
                guard let urlStr = req.params["url"], !urlStr.isEmpty,
                      let destPath = req.params["destination"], !destPath.isEmpty else {
                    throw GitError.commandFailed("Paramètres 'url' et 'destination' requis.")
                }
                let dest = URL(fileURLWithPath: (destPath as NSString).expandingTildeInPath)
                try await git.clone(url: urlStr, into: dest)
                let repo = store.addRepository(at: dest)
                await MainActor.run { AppState.shared.selectRepository(repo) }
                resp = BridgeResponse(ok: true, message: "Cloné : \(repo.name)", jsonPayload: encodeJSON(repo))

            case "open_view":
                let view = req.params["view"] ?? "changes"
                let file = req.params["file"]
                await MainActor.run {
                    if view == "hide" {
                        (NSApp.delegate as? AppDelegate)?.hideMainWindow()
                        return
                    }
                    if view == "show" {
                        (NSApp.delegate as? AppDelegate)?.showMainWindow()
                        return
                    }
                    switch view {
                    case "history": AppState.shared.paneMode = .history
                    case "map", "graph":
                        AppState.shared.paneMode = .map
                        Task { await AppState.shared.refreshAll() }
                    case "prs", "pull_requests":
                        AppState.shared.paneMode = .pullRequests
                        Task { await AppState.shared.loadPullRequests() }
                    default: AppState.shared.paneMode = .changes
                    }
                    if let file, let match = AppState.shared.status.changes.first(where: { $0.path == file }) {
                        Task { await AppState.shared.loadDiff(for: match) }
                    }
                }
                resp = BridgeResponse(ok: true, message: "Vue ouverte : \(view)")

            case "agent_logs":
                let limit = Int(req.params["limit"] ?? "20") ?? 20
                let logs = AppPaths.readAgentLogs(limit: limit)
                resp = BridgeResponse(ok: true, message: "\(logs.count) entrée(s)", jsonPayload: encodeJSON(logs))

            case "graph":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let limit = Int(req.params["limit"] ?? "120") ?? 120
                let graph = try await git.commitGraph(limit: limit, in: url)
                resp = BridgeResponse(ok: true, message: "\(graph.nodes.count) commits · \(graph.maxLanes) pistes", jsonPayload: encodeJSON(graph))

            case "cherry_pick":
                guard let url = await resolveRepoURL(), let sha = req.params["sha"] else {
                    throw GitError.commandFailed("Paramètre 'sha' requis.")
                }
                try await git.cherryPick(sha: sha, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Cherry-pick effectué : \(sha)")

            case "rebase":
                guard let url = await resolveRepoURL(), let target = req.params["target"] else {
                    throw GitError.commandFailed("Paramètre 'target' requis.")
                }
                guard await requireGuardIfNeeded(action: "rebase", detail: target) else { throw GitError.cancelled }
                try await git.rebase(onto: target, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Rebase terminé sur \(target)")

            case "reset":
                guard let url = await resolveRepoURL(), let target = req.params["target"] else {
                    throw GitError.commandFailed("Paramètre 'target' requis.")
                }
                let mode = req.params["mode"] ?? "soft"
                if mode != "soft" {
                    guard await requireGuardIfNeeded(action: "reset --\(mode)", detail: target) else { throw GitError.cancelled }
                }
                try await git.reset(to: target, mode: mode, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Reset --\(mode) vers \(target)")

            case "squash":
                guard let url = await resolveRepoURL(), let msg = req.params["message"] else {
                    throw GitError.commandFailed("Paramètre 'message' requis.")
                }
                let count = Int(req.params["count"] ?? "2") ?? 2
                try await git.squashLast(count: count, message: msg, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Squash de \(count) commits effectué")

            case "list_tags":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let tags = try await git.listTags(in: url)
                resp = BridgeResponse(ok: true, message: "\(tags.count) tag(s)", jsonPayload: encodeJSON(tags))

            case "create_tag":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                try await git.createTag(named: name, at: req.params["sha"], in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Tag créé : \(name)")

            case "delete_tag":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                guard await requireGuardIfNeeded(action: "delete_tag", detail: name) else { throw GitError.cancelled }
                try await git.deleteTag(named: name, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Tag supprimé : \(name)")

            case "reflog":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let limit = Int(req.params["limit"] ?? "25") ?? 25
                let entries = try await git.reflog(limit: limit, in: url)
                resp = BridgeResponse(ok: true, message: "\(entries.count) entrées reflog", jsonPayload: encodeJSON(entries))

            case "status":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let st = try await git.status(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "\(st.branch) · \(st.changes.count) changement(s)", jsonPayload: encodeJSON(st))

            case "diff":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let staged = req.params["staged"] == "true"
                let raw = try await git.rawDiff(in: url, filePath: req.params["file"], staged: staged)
                resp = BridgeResponse(ok: true, message: raw, jsonPayload: encodeJSON(["diff": raw]))

            case "log":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let limit = Int(req.params["limit"] ?? "20") ?? 20
                let items = try await git.log(limit: limit, in: url)
                resp = BridgeResponse(ok: true, message: "\(items.count) commit(s)", jsonPayload: encodeJSON(items))

            case "show_commit":
                guard let url = await resolveRepoURL(), let sha = req.params["sha"] else {
                    throw GitError.commandFailed("Paramètre 'sha' requis.")
                }
                let diff = try await git.showCommitDiff(sha: sha, in: url)
                resp = BridgeResponse(ok: true, message: sha, jsonPayload: encodeJSON(diff))

            case "stage":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let paths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                try await git.stage(paths: paths, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Fichiers indexés")

            case "unstage":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let paths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                try await git.unstage(paths: paths, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Fichiers désindexés")

            case "discard":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let rawPaths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                guard await requireGuardIfNeeded(action: "discard", detail: rawPaths.joined(separator: ", ")) else {
                    throw GitError.cancelled
                }
                let st = try await git.status(in: url)
                let targets = rawPaths.isEmpty ? st.changes : st.changes.filter { rawPaths.contains($0.path) }
                try await git.discard(files: targets, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Modifications écartées")

            case "commit":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let msg = req.params["message"] ?? ""
                let desc = req.params["description"] ?? ""
                let amend = req.params["amend"] == "true"
                try await git.commit(summary: msg, description: desc, amend: amend, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Commit créé : \(msg)")

            case "undo_last_commit":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                try await git.undoLastCommit(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Dernier commit annulé")

            case "list_branches":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let list = try await git.branches(in: url)
                resp = BridgeResponse(ok: true, message: "\(list.count) branche(s)", jsonPayload: encodeJSON(list))

            case "create_branch":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                try await git.createBranch(named: name, checkout: req.params["checkout"] != "false", in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Branche créée : \(name)")

            case "checkout_branch":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                try await git.checkoutBranch(named: name, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Branche active : \(name)")

            case "merge_branch":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                try await git.mergeBranch(named: name, in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Branche fusionnée : \(name)")

            case "delete_branch":
                guard let url = await resolveRepoURL(), let name = req.params["name"] else {
                    throw GitError.commandFailed("Paramètre 'name' requis.")
                }
                guard await requireGuardIfNeeded(action: "delete_branch", detail: name) else {
                    throw GitError.cancelled
                }
                try await git.deleteBranch(named: name, force: req.params["force"] == "true", in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Branche supprimée : \(name)")

            case "stash_list":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let list = try await git.stashList(in: url)
                resp = BridgeResponse(ok: true, message: "\(list.count) stash(s)", jsonPayload: encodeJSON(list))

            case "stash_push":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                try await git.stashPush(message: req.params["message"], in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Modifications remisées")

            case "stash_pop":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                try await git.stashPop(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Stash restauré")

            case "fetch":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                try await git.fetch(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Fetch terminé")

            case "pull":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                try await git.pull(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Pull terminé")

            case "push":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                guard await requireGuardIfNeeded(action: "push", detail: url.lastPathComponent) else {
                    throw GitError.cancelled
                }
                try await git.push(in: url)
                await AppState.shared.refreshAll()
                resp = BridgeResponse(ok: true, message: "Push terminé")

            case "list_prs":
                guard let url = await resolveRepoURL() else { throw GitError.invalidRepository("Aucun dépôt actif") }
                let prs = try await git.listPullRequests(in: url)
                resp = BridgeResponse(ok: true, message: "\(prs.count) PR(s)", jsonPayload: encodeJSON(prs))

            case "create_pr":
                guard let url = await resolveRepoURL(), let title = req.params["title"] else {
                    throw GitError.commandFailed("Paramètre 'title' requis.")
                }
                let prURL = try await git.createPullRequest(
                    title: title,
                    body: req.params["body"] ?? "",
                    base: req.params["base"] ?? "main",
                    in: url
                )
                resp = BridgeResponse(ok: true, message: prURL, jsonPayload: encodeJSON(["url": prURL]))

            default:
                throw GitError.commandFailed("Action inconnue : \(req.action)")
            }

            await MainActor.run {
                AppState.shared.recordMCPLog(source: req.source, method: req.action, summary: resp.message ?? "", succeeded: true)
            }
            return resp
        } catch {
            let errText = error.localizedDescription
            await MainActor.run {
                AppState.shared.recordMCPLog(source: req.source, method: req.action, summary: errText, succeeded: false)
            }
            return BridgeResponse(ok: false, error: errText)
        }
    }
}
