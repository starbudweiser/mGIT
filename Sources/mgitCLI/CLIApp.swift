import Foundation
import mGITCore

@main
enum mgitCLIMain {
    static func main() async {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let cmd = args.first else {
            printUsage()
            exit(0)
        }

        if cmd == "mcp" {
            await MCPStdioServer.run()
            exit(0)
        }

        if cmd == "-h" || cmd == "--help" || cmd == "help" {
            printUsage()
            exit(0)
        }

        let jsonOutput = args.contains("--json")
        let cleanArgs = args.filter { $0 != "--json" }
        let response = await executeCLI(args: cleanArgs)

        if jsonOutput {
            if let payload = response.jsonPayload, response.ok {
                print(payload)
            } else if let data = try? JSONEncoder().encode(response), let text = String(data: data, encoding: .utf8) {
                print(text)
            }
        } else if response.ok {
            if let msg = response.message, !msg.isEmpty {
                print(msg)
            }
        } else {
            FileHandle.standardError.write(Data("Erreur : \(response.error ?? "inconnue")\n".utf8))
            exit(1)
        }
    }

    static func executeCLI(args: [String]) async -> BridgeResponse {
        guard let cmd = args.first else { return BridgeResponse(ok: false, error: "Commande manquante.") }
        let rest = Array(args.dropFirst())
        let cwd = FileManager.default.currentDirectoryPath

        func flagValue(_ name: String) -> String? {
            guard let idx = rest.firstIndex(of: name), idx + 1 < rest.count else { return nil }
            return rest[idx + 1]
        }

        let repoParam = flagValue("--repo") ?? cwd
        var request: BridgeRequest

        switch cmd {
        case "repos":
            request = BridgeRequest(source: "cli", action: "list_repos")
        case "open":
            let target = rest.first ?? cwd
            request = BridgeRequest(source: "cli", action: "select_repo", params: ["repo": target])
        case "add":
            let target = rest.first ?? cwd
            request = BridgeRequest(source: "cli", action: "add_repo", params: ["path": target])
        case "clone":
            guard rest.count >= 2 else { return BridgeResponse(ok: false, error: "Usage : mgit clone <url> <destination>") }
            request = BridgeRequest(source: "cli", action: "clone_repo", params: ["url": rest[0], "destination": rest[1]])
        case "logs":
            let limit = flagValue("-n") ?? "20"
            request = BridgeRequest(source: "cli", action: "agent_logs", params: ["limit": limit])
        case "graph", "map":
            let limit = flagValue("-n") ?? "120"
            request = BridgeRequest(source: "cli", action: "graph", params: ["repo": repoParam, "limit": limit])
        case "cherry-pick":
            guard let sha = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit cherry-pick <sha>") }
            request = BridgeRequest(source: "cli", action: "cherry_pick", params: ["repo": repoParam, "sha": sha])
        case "rebase":
            guard let target = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit rebase <cible>") }
            request = BridgeRequest(source: "cli", action: "rebase", params: ["repo": repoParam, "target": target])
        case "reset":
            guard let target = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit reset <sha> [--soft|--mixed]") }
            let mode = rest.contains("--mixed") ? "mixed" : "soft"
            request = BridgeRequest(source: "cli", action: "reset", params: ["repo": repoParam, "target": target, "mode": mode])
        case "squash":
            guard let count = rest.first, let msg = flagValue("-m") else { return BridgeResponse(ok: false, error: "Usage : mgit squash <nb> -m \"message\"") }
            request = BridgeRequest(source: "cli", action: "squash", params: ["repo": repoParam, "count": count, "message": msg])
        case "tag":
            let sub = rest.first ?? "list"
            if sub == "create", rest.count >= 2 {
                var p = ["repo": repoParam, "name": rest[1]]
                if rest.count >= 3 { p["sha"] = rest[2] }
                request = BridgeRequest(source: "cli", action: "create_tag", params: p)
            } else if sub == "delete", rest.count >= 2 {
                request = BridgeRequest(source: "cli", action: "delete_tag", params: ["repo": repoParam, "name": rest[1]])
            } else {
                request = BridgeRequest(source: "cli", action: "list_tags", params: ["repo": repoParam])
            }
        case "reflog":
            let limit = flagValue("-n") ?? "25"
            request = BridgeRequest(source: "cli", action: "reflog", params: ["repo": repoParam, "limit": limit])
        case "ui":
            let view = rest.first ?? "changes"
            var params = ["view": view]
            if let file = flagValue("--file") { params["file"] = file }
            request = BridgeRequest(source: "cli", action: "open_view", params: params)
        case "status":
            request = BridgeRequest(source: "cli", action: "status", params: ["repo": repoParam])
        case "diff":
            var params = ["repo": repoParam]
            if rest.contains("--staged") { params["staged"] = "true" }
            if let file = rest.first(where: { !$0.hasPrefix("-") }) { params["file"] = file }
            request = BridgeRequest(source: "cli", action: "diff", params: params)
        case "log":
            let limit = flagValue("-n") ?? "20"
            request = BridgeRequest(source: "cli", action: "log", params: ["repo": repoParam, "limit": limit])
        case "show":
            guard let sha = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit show <sha>") }
            request = BridgeRequest(source: "cli", action: "show_commit", params: ["repo": repoParam, "sha": sha])
        case "stage":
            let paths = rest.contains("--all") ? "" : rest.filter { !$0.hasPrefix("-") }.joined(separator: "\n")
            request = BridgeRequest(source: "cli", action: "stage", params: ["repo": repoParam, "paths": paths])
        case "unstage":
            let paths = rest.contains("--all") ? "" : rest.filter { !$0.hasPrefix("-") }.joined(separator: "\n")
            request = BridgeRequest(source: "cli", action: "unstage", params: ["repo": repoParam, "paths": paths])
        case "discard":
            let paths = rest.filter { !$0.hasPrefix("-") }.joined(separator: "\n")
            request = BridgeRequest(source: "cli", action: "discard", params: ["repo": repoParam, "paths": paths, "force": "true"])
        case "commit":
            guard let msg = flagValue("-m") else { return BridgeResponse(ok: false, error: "Usage : mgit commit -m \"message\" [-b \"desc\"] [--amend]") }
            var params = ["repo": repoParam, "message": msg]
            if let desc = flagValue("-b") { params["description"] = desc }
            if rest.contains("--amend") { params["amend"] = "true" }
            request = BridgeRequest(source: "cli", action: "commit", params: params)
        case "undo":
            request = BridgeRequest(source: "cli", action: "undo_last_commit", params: ["repo": repoParam])
        case "branches":
            request = BridgeRequest(source: "cli", action: "list_branches", params: ["repo": repoParam])
        case "branch":
            guard let name = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit branch <nom>") }
            request = BridgeRequest(source: "cli", action: "create_branch", params: ["repo": repoParam, "name": name])
        case "checkout":
            guard let name = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit checkout <branche>") }
            request = BridgeRequest(source: "cli", action: "checkout_branch", params: ["repo": repoParam, "name": name])
        case "merge":
            guard let name = rest.first else { return BridgeResponse(ok: false, error: "Usage : mgit merge <branche>") }
            request = BridgeRequest(source: "cli", action: "merge_branch", params: ["repo": repoParam, "name": name])
        case "stash":
            let sub = rest.first ?? "list"
            switch sub {
            case "push":
                var params = ["repo": repoParam]
                if let m = flagValue("-m") { params["message"] = m }
                request = BridgeRequest(source: "cli", action: "stash_push", params: params)
            case "pop":
                request = BridgeRequest(source: "cli", action: "stash_pop", params: ["repo": repoParam])
            default:
                request = BridgeRequest(source: "cli", action: "stash_list", params: ["repo": repoParam])
            }
        case "fetch":
            request = BridgeRequest(source: "cli", action: "fetch", params: ["repo": repoParam])
        case "pull":
            request = BridgeRequest(source: "cli", action: "pull", params: ["repo": repoParam])
        case "push":
            request = BridgeRequest(source: "cli", action: "push", params: ["repo": repoParam, "force": "true"])
        case "pr":
            let sub = rest.first ?? "list"
            if sub == "create" {
                guard let title = flagValue("--title") else { return BridgeResponse(ok: false, error: "Usage : mgit pr create --title \"...\"") }
                request = BridgeRequest(source: "cli", action: "create_pr", params: ["repo": repoParam, "title": title, "body": flagValue("--body") ?? ""])
            } else {
                request = BridgeRequest(source: "cli", action: "list_prs", params: ["repo": repoParam])
            }
        default:
            return BridgeResponse(ok: false, error: "Commande inconnue : \(cmd)")
        }

        return await dispatchWithFallback(request)
    }

    static func dispatchWithFallback(_ request: BridgeRequest) async -> BridgeResponse {
        // 1. Si mGIT.app est ouverte, passer par le pont Unix socket temps réel
        if let bridged = SocketClient.send(request) {
            return bridged
        }
        // 2. Sinon, exécution autonome directe via mGITCore
        return await StandaloneExecutor.execute(request)
    }

    static func printUsage() {
        print("""
        mgit — CLI et serveur MCP pour mGIT

        Commandes :
          mgit repos                          Lister les dépôts enregistrés
          mgit open <dépôt|chemin>            Sélectionner un dépôt dans mGIT
          mgit add <chemin>                   Ajouter un dépôt local
          mgit clone <url> <destination>      Cloner un dépôt
          mgit ui <changes|history|map|prs|show|hide> Piloter la fenêtre [--file <chemin>]
          mgit graph [-n 120]                 Graphe topologique façon GitUp (nœuds, pistes, refs)
          mgit cherry-pick <sha>              Appliquer un commit sur la branche courante
          mgit rebase <cible>                 Rebaser la branche courante
          mgit reset <sha> [--soft|--mixed]   Déplacer HEAD vers un commit
          mgit squash <nb> -m <msg>           Fusionner les N derniers commits
          mgit tag [list|create|delete]       Gérer les tags
          mgit reflog [-n 25]                 Journal des déplacements HEAD
          mgit logs [-n 20]                   Afficher le journal des appels agents / CLI
          mgit status [--repo <chemin>]       Statut du dépôt
          mgit diff [fichier] [--staged]      Afficher les différences
          mgit log [-n 20]                    Historique des commits
          mgit show <sha>                     Diff d'un commit
          mgit stage <fichiers|--all>         Indexer des fichiers
          mgit unstage <fichiers|--all>       Désindexer des fichiers
          mgit discard <fichiers>             Écarter les modifications
          mgit commit -m <msg> [-b <desc>]    Créer un commit [--amend]
          mgit undo                           Annuler le dernier commit (--soft HEAD~1)
          mgit branches                       Lister les branches
          mgit branch <nom>                   Créer et activer une branche
          mgit checkout <branche>             Basculer de branche
          mgit merge <branche>                Fusionner une branche
          mgit stash [list|push|pop]          Gérer les remises
          mgit fetch | pull | push            Synchroniser avec origin
          mgit pr [list|create --title ...]   Pull Requests GitHub (via gh)
          mgit mcp                            Démarrer le serveur MCP JSON-RPC 2.0 (stdio)

        Options globales :
          --json                              Sortie JSON structurée
          --repo <nom|chemin>                 Cibler un dépôt précis
        """)
    }
}

enum StandaloneExecutor {
    static func execute(_ req: BridgeRequest) async -> BridgeResponse {
        let git = GitService.shared
        let store = RepoStore.shared

        func repoURL() -> URL? {
            if let q = req.params["repo"], !q.isEmpty {
                if let found = store.resolve(query: q) { return found.url }
                let expanded = (q as NSString).expandingTildeInPath
                if FileManager.default.fileExists(atPath: expanded) {
                    return URL(fileURLWithPath: expanded)
                }
            }
            return store.load().first?.url
        }

        func encodeJSON<T: Encodable>(_ value: T) -> String? {
            guard let data = try? JSONEncoder().encode(value) else { return nil }
            return String(data: data, encoding: .utf8)
        }

        let confirmDestructive: Bool = {
            let defaults = UserDefaults(suiteName: "fr.stephan.mgit")
            return defaults?.object(forKey: "mcpConfirmDestructive") as? Bool ?? true
        }()

        func guardStandaloneDestructive(_ action: String) throws {
            if req.source == "mcp" && confirmDestructive && req.params["force"] != "true" {
                throw GitError.commandFailed("Action '\(action)' bloquée en mode silencieux : confirmation requise (ouvrez mGIT ou désactivez le garde-fou dans Réglages → CLI & MCP).")
            }
        }

        let response: BridgeResponse
        do {
            switch req.action {
            case "agent_logs":
                let limit = Int(req.params["limit"] ?? "20") ?? 20
                let logs = AppPaths.readAgentLogs(limit: limit)
                let txt = logs.map { "[\($0.source)] \($0.method) — \($0.summary)" }.joined(separator: "\n")
                return BridgeResponse(ok: true, message: txt, jsonPayload: encodeJSON(logs))
            case "graph":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let graph = try await git.commitGraph(limit: Int(req.params["limit"] ?? "120") ?? 120, in: url)
                let txt = graph.nodes.map { "\($0.shortSha) [L\($0.lane)] \($0.subject)" }.joined(separator: "\n")
                response = BridgeResponse(ok: true, message: txt, jsonPayload: encodeJSON(graph))
            case "cherry_pick":
                guard let url = repoURL(), let sha = req.params["sha"] else { throw GitError.commandFailed("SHA requis.") }
                try await git.cherryPick(sha: sha, in: url)
                response = BridgeResponse(ok: true, message: "Cherry-pick OK : \(sha)")
            case "rebase":
                try guardStandaloneDestructive("rebase")
                guard let url = repoURL(), let target = req.params["target"] else { throw GitError.commandFailed("Cible requise.") }
                try await git.rebase(onto: target, in: url)
                response = BridgeResponse(ok: true, message: "Rebase OK : \(target)")
            case "reset":
                let mode = req.params["mode"] ?? "soft"
                if mode != "soft" { try guardStandaloneDestructive("reset --\(mode)") }
                guard let url = repoURL(), let target = req.params["target"] else { throw GitError.commandFailed("Cible requise.") }
                try await git.reset(to: target, mode: mode, in: url)
                response = BridgeResponse(ok: true, message: "Reset --\(mode) OK")
            case "squash":
                guard let url = repoURL(), let msg = req.params["message"] else { throw GitError.commandFailed("Message requis.") }
                let count = Int(req.params["count"] ?? "2") ?? 2
                try await git.squashLast(count: count, message: msg, in: url)
                response = BridgeResponse(ok: true, message: "Squash OK")
            case "list_tags":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let tags = try await git.listTags(in: url)
                response = BridgeResponse(ok: true, message: tags.map { "\($0.name)\t\($0.shortSha)" }.joined(separator: "\n"), jsonPayload: encodeJSON(tags))
            case "create_tag":
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.createTag(named: name, at: req.params["sha"], in: url)
                response = BridgeResponse(ok: true, message: name)
            case "delete_tag":
                try guardStandaloneDestructive("delete_tag")
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.deleteTag(named: name, in: url)
                response = BridgeResponse(ok: true, message: name)
            case "reflog":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let entries = try await git.reflog(limit: Int(req.params["limit"] ?? "25") ?? 25, in: url)
                response = BridgeResponse(ok: true, message: entries.map { "\($0.selector) \($0.shortSha) \($0.action)" }.joined(separator: "\n"), jsonPayload: encodeJSON(entries))
            case "list_repos":
                let repos = store.load()
                response = BridgeResponse(ok: true, message: repos.map { "\($0.name)\t\($0.path)" }.joined(separator: "\n"), jsonPayload: encodeJSON(repos))
            case "add_repo", "select_repo":
                let p = req.params["path"] ?? req.params["repo"] ?? FileManager.default.currentDirectoryPath
                let url = store.resolve(query: p)?.url ?? URL(fileURLWithPath: (p as NSString).expandingTildeInPath)
                guard await git.isGitRepository(at: url) else { throw GitError.invalidRepository(url.path) }
                let repo = store.addRepository(at: url)
                response = BridgeResponse(ok: true, message: repo.path, jsonPayload: encodeJSON(repo))
            case "clone_repo":
                guard let urlStr = req.params["url"], let destPath = req.params["destination"] else {
                    throw GitError.commandFailed("Paramètres 'url' et 'destination' requis.")
                }
                let dest = URL(fileURLWithPath: (destPath as NSString).expandingTildeInPath)
                try await git.clone(url: urlStr, into: dest)
                let repo = store.addRepository(at: dest)
                response = BridgeResponse(ok: true, message: repo.path, jsonPayload: encodeJSON(repo))
            case "status":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let st = try await git.status(in: url)
                let lines = ["Branche : \(st.branch) (↑\(st.ahead) ↓\(st.behind))"] + st.changes.map { "[\($0.kind.rawValue)] \($0.path)" }
                response = BridgeResponse(ok: true, message: lines.joined(separator: "\n"), jsonPayload: encodeJSON(st))
            case "diff":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let raw = try await git.rawDiff(in: url, filePath: req.params["file"], staged: req.params["staged"] == "true")
                response = BridgeResponse(ok: true, message: raw, jsonPayload: encodeJSON(["diff": raw]))
            case "log":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let list = try await git.log(limit: Int(req.params["limit"] ?? "20") ?? 20, in: url)
                let txt = list.map { "\($0.shortSha) \($0.subject) (\($0.authorName), \($0.relativeDate))" }.joined(separator: "\n")
                response = BridgeResponse(ok: true, message: txt, jsonPayload: encodeJSON(list))
            case "show_commit":
                guard let url = repoURL(), let sha = req.params["sha"] else { throw GitError.commandFailed("SHA manquant.") }
                let diff = try await git.showCommitDiff(sha: sha, in: url)
                response = BridgeResponse(ok: true, message: "\(sha) (+\(diff.additions) −\(diff.deletions))", jsonPayload: encodeJSON(diff))
            case "stage":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let paths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                try await git.stage(paths: paths, in: url)
                response = BridgeResponse(ok: true, message: "OK")
            case "unstage":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let paths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                try await git.unstage(paths: paths, in: url)
                response = BridgeResponse(ok: true, message: "OK")
            case "discard":
                try guardStandaloneDestructive("discard")
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let rawPaths = (req.params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
                let st = try await git.status(in: url)
                let targets = rawPaths.isEmpty ? st.changes : st.changes.filter { rawPaths.contains($0.path) }
                try await git.discard(files: targets, in: url)
                response = BridgeResponse(ok: true, message: "OK")
            case "commit":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.commit(summary: req.params["message"] ?? "", description: req.params["description"] ?? "", amend: req.params["amend"] == "true", in: url)
                response = BridgeResponse(ok: true, message: "Commit créé")
            case "undo_last_commit":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.undoLastCommit(in: url)
                response = BridgeResponse(ok: true, message: "Dernier commit annulé")
            case "list_branches":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let list = try await git.branches(in: url)
                let txt = list.map { ($0.isCurrent ? "* " : "  ") + $0.name }.joined(separator: "\n")
                return BridgeResponse(ok: true, message: txt, jsonPayload: encodeJSON(list))
            case "create_branch":
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.createBranch(named: name, checkout: req.params["checkout"] != "false", in: url)
                return BridgeResponse(ok: true, message: name)
            case "checkout_branch":
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.checkoutBranch(named: name, in: url)
                return BridgeResponse(ok: true, message: name)
            case "merge_branch":
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.mergeBranch(named: name, in: url)
                return BridgeResponse(ok: true, message: name)
            case "delete_branch":
                try guardStandaloneDestructive("delete_branch")
                guard let url = repoURL(), let name = req.params["name"] else { throw GitError.commandFailed("Nom requis.") }
                try await git.deleteBranch(named: name, force: req.params["force"] == "true", in: url)
                response = BridgeResponse(ok: true, message: name)
            case "stash_list":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let list = try await git.stashList(in: url)
                return BridgeResponse(ok: true, message: list.map { "\($0.ref): \($0.message)" }.joined(separator: "\n"), jsonPayload: encodeJSON(list))
            case "stash_push":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.stashPush(message: req.params["message"], in: url)
                return BridgeResponse(ok: true, message: "OK")
            case "stash_pop":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.stashPop(in: url)
                return BridgeResponse(ok: true, message: "OK")
            case "fetch":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.fetch(in: url)
                return BridgeResponse(ok: true, message: "OK")
            case "pull":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.pull(in: url)
                return BridgeResponse(ok: true, message: "OK")
            case "push":
                try guardStandaloneDestructive("push")
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                try await git.push(in: url)
                response = BridgeResponse(ok: true, message: "OK")
            case "list_prs":
                guard let url = repoURL() else { throw GitError.invalidRepository("Aucun dépôt") }
                let prs = try await git.listPullRequests(in: url)
                return BridgeResponse(ok: true, message: prs.map { "#\($0.number) \($0.title)" }.joined(separator: "\n"), jsonPayload: encodeJSON(prs))
            case "create_pr":
                guard let url = repoURL(), let title = req.params["title"] else { throw GitError.commandFailed("Titre requis.") }
                let prURL = try await git.createPullRequest(title: title, body: req.params["body"] ?? "", base: req.params["base"] ?? "main", in: url)
                return BridgeResponse(ok: true, message: prURL, jsonPayload: encodeJSON(["url": prURL]))
            case "open_view":
                response = BridgeResponse(ok: false, error: "mGIT.app n'est pas ouverte pour piloter l'interface.")
            default:
                response = BridgeResponse(ok: false, error: "Action inconnue : \(req.action)")
            }
        } catch {
            let errText = error.localizedDescription
            AppPaths.appendAgentLog(MCPLogEntry(source: req.source, method: req.action, summary: errText, succeeded: false))
            return BridgeResponse(ok: false, error: errText)
        }
        AppPaths.appendAgentLog(MCPLogEntry(source: req.source, method: req.action, summary: response.message ?? "", succeeded: response.ok))
        return response
    }
}

enum MCPStdioServer {
    static func run() async {
        while let line = readLine(strippingNewline: true) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  let data = trimmed.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let method = obj["method"] as? String else {
                continue
            }

            let id = obj["id"]
            if method == "notifications/initialized" || id == nil {
                continue
            }

            let result: [String: Any]
            switch method {
            case "initialize":
                result = [
                    "protocolVersion": "2024-11-05",
                    "capabilities": ["tools": [:]],
                    "serverInfo": ["name": "mgit", "version": "1.0.0"]
                ]
            case "tools/list":
                result = ["tools": toolDefinitions()]
            case "tools/call":
                let params = obj["params"] as? [String: Any] ?? [:]
                let toolName = params["name"] as? String ?? ""
                let rawArgs = params["arguments"] as? [String: Any] ?? [:]
                let action = toolName.hasPrefix("mgit_") ? String(toolName.dropFirst("mgit_".count)) : toolName
                var stringParams: [String: String] = [:]
                for (k, v) in rawArgs {
                    if let arr = v as? [String] {
                        stringParams[k] = arr.joined(separator: "\n")
                    } else {
                        stringParams[k] = "\(v)"
                    }
                }
                let bridgeReq = BridgeRequest(source: "mcp", action: action, params: stringParams)
                let bridgeResp = await mgitCLIMain.dispatchWithFallback(bridgeReq)
                let text = bridgeResp.ok ? (bridgeResp.jsonPayload ?? bridgeResp.message ?? "OK") : (bridgeResp.error ?? "Erreur")
                result = [
                    "content": [["type": "text", "text": text]],
                    "isError": !bridgeResp.ok
                ]
            default:
                let errResp: [String: Any] = [
                    "jsonrpc": "2.0",
                    "id": id!,
                    "error": ["code": -32601, "message": "Method not found: \(method)"]
                ]
                writeJSON(errResp)
                continue
            }

            let response: [String: Any] = [
                "jsonrpc": "2.0",
                "id": id!,
                "result": result
            ]
            writeJSON(response)
        }
    }

    private static func writeJSON(_ dict: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else { return }
        FileHandle.standardOutput.write(Data((str + "\n").utf8))
    }

    private static func toolDefinitions() -> [[String: Any]] {
        func tool(_ name: String, _ desc: String, _ props: [String: [String: Any]] = [:], required: [String] = []) -> [String: Any] {
            [
                "name": name,
                "description": desc,
                "inputSchema": [
                    "type": "object",
                    "properties": props,
                    "required": required
                ]
            ]
        }
        let repoProp: [String: Any] = ["type": "string", "description": "Nom ou chemin du dépôt (optionnel si un dépôt est actif)"]
        return [
            tool("mgit_list_repos", "Liste les dépôts Git enregistrés dans mGIT."),
            tool("mgit_select_repo", "Active un dépôt dans mGIT.", ["repo": repoProp], required: ["repo"]),
            tool("mgit_add_repo", "Ajoute un dépôt local à mGIT.", ["path": ["type": "string"]], required: ["path"]),
            tool("mgit_clone_repo", "Clone un dépôt Git.", ["url": ["type": "string"], "destination": ["type": "string"]], required: ["url", "destination"]),
            tool("mgit_open_view", "Affiche une vue précise dans la fenêtre mGIT (changes, history, map, prs, show, hide) et optionnellement un fichier.", ["view": ["type": "string"], "file": ["type": "string"]]),
            tool("mgit_status", "Retourne la branche, le retard/avance et la liste des fichiers modifiés.", ["repo": repoProp]),
            tool("mgit_diff", "Retourne le diff unifié du dépôt ou d'un fichier.", ["repo": repoProp, "file": ["type": "string"], "staged": ["type": "boolean"]]),
            tool("mgit_log", "Retourne l'historique des derniers commits.", ["repo": repoProp, "limit": ["type": "integer"]]),
            tool("mgit_show_commit", "Retourne le diff d'un commit par son SHA.", ["repo": repoProp, "sha": ["type": "string"]], required: ["sha"]),
            tool("mgit_stage", "Indexe des fichiers (ou tout si paths est vide).", ["repo": repoProp, "paths": ["type": "array", "items": ["type": "string"]]]),
            tool("mgit_unstage", "Désindexe des fichiers (ou tout si paths est vide).", ["repo": repoProp, "paths": ["type": "array", "items": ["type": "string"]]]),
            tool("mgit_discard", "Écarte des modifications locales (protégé par confirmation).", ["repo": repoProp, "paths": ["type": "array", "items": ["type": "string"]]]),
            tool("mgit_commit", "Crée un commit avec résumé et description facultative.", ["repo": repoProp, "message": ["type": "string"], "description": ["type": "string"], "amend": ["type": "boolean"]], required: ["message"]),
            tool("mgit_undo_last_commit", "Annule le dernier commit en conservant les changements (reset --soft HEAD~1).", ["repo": repoProp]),
            tool("mgit_list_branches", "Liste les branches locales.", ["repo": repoProp]),
            tool("mgit_create_branch", "Crée une branche et bascule dessus.", ["repo": repoProp, "name": ["type": "string"]], required: ["name"]),
            tool("mgit_checkout_branch", "Bascule sur une branche existante.", ["repo": repoProp, "name": ["type": "string"]], required: ["name"]),
            tool("mgit_merge_branch", "Fusionne une branche dans la branche courante.", ["repo": repoProp, "name": ["type": "string"]], required: ["name"]),
            tool("mgit_delete_branch", "Supprime une branche locale (protégé par confirmation).", ["repo": repoProp, "name": ["type": "string"]], required: ["name"]),
            tool("mgit_stash_list", "Liste les remises (stash).", ["repo": repoProp]),
            tool("mgit_stash_push", "Remise les modifications locales.", ["repo": repoProp, "message": ["type": "string"]]),
            tool("mgit_stash_pop", "Restaure la dernière remise.", ["repo": repoProp]),
            tool("mgit_fetch", "Récupère les références distantes (--prune).", ["repo": repoProp]),
            tool("mgit_pull", "Tire les commits distants (--ff-only).", ["repo": repoProp]),
            tool("mgit_push", "Pousse les commits vers origin (protégé par confirmation).", ["repo": repoProp]),
            tool("mgit_list_prs", "Liste les Pull Requests GitHub ouvertes (via gh).", ["repo": repoProp]),
            tool("mgit_create_pr", "Crée une Pull Request GitHub (via gh).", ["repo": repoProp, "title": ["type": "string"], "body": ["type": "string"], "base": ["type": "string"]], required: ["title"]),
            tool("mgit_agent_logs", "Retourne les derniers appels MCP/CLI enregistrés dans agent_calls.jsonl.", ["limit": ["type": "integer"]]),
            tool("mgit_graph", "Retourne le graphe topologique complet des commits (façon GitUp : nœuds, pistes, arêtes, badges).", ["repo": repoProp, "limit": ["type": "integer"]]),
            tool("mgit_cherry_pick", "Applique un commit précis sur la branche courante.", ["repo": repoProp, "sha": ["type": "string"]], required: ["sha"]),
            tool("mgit_rebase", "Rebase la branche courante sur une cible (protégé par confirmation).", ["repo": repoProp, "target": ["type": "string"]], required: ["target"]),
            tool("mgit_reset", "Déplace HEAD vers un commit (mode: soft ou mixed ; mixed protégé par confirmation).", ["repo": repoProp, "target": ["type": "string"], "mode": ["type": "string"]], required: ["target"]),
            tool("mgit_squash", "Fusionne les N derniers commits en un seul commit.", ["repo": repoProp, "count": ["type": "integer"], "message": ["type": "string"]], required: ["message"]),
            tool("mgit_list_tags", "Liste les tags du dépôt.", ["repo": repoProp]),
            tool("mgit_create_tag", "Crée un tag sur HEAD ou sur un commit précis.", ["repo": repoProp, "name": ["type": "string"], "sha": ["type": "string"]], required: ["name"]),
            tool("mgit_delete_tag", "Supprime un tag local (protégé par confirmation).", ["repo": repoProp, "name": ["type": "string"]], required: ["name"]),
            tool("mgit_reflog", "Retourne le reflog Git (historique des déplacements HEAD).", ["repo": repoProp, "limit": ["type": "integer"]])
        ]
    }
}
