import AppKit
import mGITCore

struct AgentEntry: Identifiable {
    enum Kind {
        case me(String)
        case step(String)
        case answer(String)
        case draft(itemID: String, intro: String, text: String)
        case batch(String)
        case failure(String)
    }
    let id = UUID()
    let kind: Kind
}

/// Échanges avec l'agent dans le panneau Retours. Rien n'est publié d'ici.
@MainActor
final class AgentStore: ObservableObject {
    static let shared = AgentStore()

    enum Request { case reply, cause, shorter, redo, batch, plan, free(String) }

    @Published var tabOpen = ProcessInfo.processInfo.environment["MGIT_AGENT"] != nil
    /// Un fil de discussion par retour.
    @Published var logs: [String: [AgentEntry]] = [:]
    @Published var working = false
    /// Retours dont la réponse en cours vient de l'agent.
    @Published var prepared: Set<String> = []
    @Published var plan: AgentPlan?
    /// Suivi d'avant « Suivre dans les retours », pour pouvoir l'annuler.
    @Published var tracked: [String: FeedbackFollowUp?]?
    @Published var question = ""
    @Published var readCode = UserDefaults.standard.object(forKey: "agentReadCode") as? Bool ?? true {
        didSet { UserDefaults.standard.set(readCode, forKey: "agentReadCode") }
    }

    private var task: Task<Void, Never>?
    private var store: FeedbackStore { .shared }

    var available: Bool { FeedbackAgent.executable != nil }

    private func add(_ kind: AgentEntry.Kind, to id: String) {
        logs[id, default: []].append(AgentEntry(kind: kind))
    }

    private func history(_ id: String) -> String {
        (logs[id] ?? []).suffix(6).compactMap { entry in
            switch entry.kind {
            case .me(let t): return "Maintainer: \(t)"
            case .answer(let t), .batch(let t): return "You: \(t)"
            case .draft(_, let intro, let text): return "You: \(intro)\nDraft: \(text)"
            case .step, .failure: return nil
            }
        }
        .joined(separator: "\n")
    }

    func stop() { task?.cancel() }

    func ask(_ request: Request) {
        guard !working, let current = store.current else { return }
        let key = current.id
        let shown: String
        switch request {
        case .reply: shown = L.t("agent.me_reply")
        case .cause: shown = L.t("agent.me_cause")
        case .shorter: shown = L.t("agent.shorter")
        case .redo: shown = L.t("agent.redo")
        case .batch: shown = L.t("agent.me_batch")
        case .plan: shown = L.t("agent.me_plan", store.repo ?? current.repo)
        case .free(let text): shown = text
        }

        var items = [current]
        var repo: String? = current.repo
        switch request {
        case .batch:
            items = Array(store.visible.filter { $0.isWaiting(me: store.me) }.prefix(20))
            repo = nil
            plan = nil
        case .plan:
            repo = store.repo ?? current.repo
            items = Array(store.items.filter { $0.repo == repo }.sorted { $0.updated > $1.updated }.prefix(30))
        default:
            plan = nil
        }

        store.selected = key
        tabOpen = true
        let earlier = history(key)
        add(.me(shown), to: key)
        guard !items.isEmpty else { return add(.answer(L.t("agent.nothing")), to: key) }

        working = true
        let me = store.me
        let useCode = readCode
        let language = L.effectiveCode
        task = Task {
            defer { working = false }
            let clone = useCode && repo != nil ? await FeedbackAgent.clone(of: repo!, owner: me) : nil
            let releases = repo != nil ? await FeedbackAgent.releases(of: repo!, owner: me) : ""
            do {
                let prompt = FeedbackAgent.prompt(request: shown, items: items, me: me, releases: releases, history: earlier)
                let result = try await FeedbackAgent.run(prompt: prompt, code: clone, language: language)
                var read = L.t(items.count == 1 ? "agent.read_one" : "agent.read_many", items.count)
                if items.contains(where: { $0.body.contains("<img") || $0.body.contains("![") }) {
                    read += " (\(L.t("agent.images_unread")))"
                }
                add(.step(read), to: key)
                if result.readCode, let repo { add(.step(L.t("agent.code_read", repo)), to: key) }
                apply(result.answer, request: request, items: items, key: key)
            } catch is CancellationError {
                add(.answer(L.t("agent.stopped")), to: key)
            } catch {
                add(.failure(error.localizedDescription), to: key)
            }
        }
    }

    private func apply(_ answer: AgentAnswer, request: Request, items: [FeedbackItem], key: String) {
        func item(_ ref: String) -> FeedbackItem? {
            items.first { "\($0.repo)#\($0.number)".caseInsensitiveCompare(ref) == .orderedSame }
        }
        if case .batch = request {
            var count = 0
            for draft in answer.drafts ?? [] {
                // Ce que j'ai déjà tapé n'est jamais remplacé.
                guard let target = item(draft.ref),
                      prepared.contains(target.id) || (store.drafts[target.id] ?? "").isEmpty else { continue }
                store.drafts[target.id] = draft.text
                prepared.insert(target.id)
                count += 1
            }
            let head = L.t(count == 1 ? "agent.batch_one" : "agent.batch_many", count)
            add(.batch("\(head)\n\n\(answer.reply)"), to: key)
        } else if var new = answer.plan {
            // Le nom du dépôt vient de nos données : l'agent écrit parfois « compte/dépôt ».
            if let repo = items.first?.repo { new.repo = repo }
            plan = new
            tracked = nil
            add(.answer(answer.reply), to: key)
        } else if let draft = answer.drafts?.first {
            add(.draft(itemID: key, intro: answer.reply, text: draft.text), to: key)
        } else {
            add(.answer(answer.reply), to: key)
        }
    }

    func use(_ text: String, for itemID: String) {
        store.drafts[itemID] = text
        prepared.insert(itemID)
    }

    func clearDrafts() {
        for id in prepared { store.drafts[id] = nil }
        prepared = []
    }

    // MARK: - Plan

    private func planItems(_ plan: AgentPlan) -> [(item: FeedbackItem, state: String)] {
        plan.items.compactMap { entry in
            store.items.first { $0.repo.caseInsensitiveCompare(plan.repo) == .orderedSame && $0.number == entry.number }
                .map { ($0, entry.state) }
        }
    }

    var trackableCount: Int { plan.map { planItems($0).filter { $0.state == "todo" }.count } ?? 0 }

    /// Passe les retours à corriger « En cours » pour la version proposée ; un second clic annule.
    func toggleTracking() {
        guard let plan else { return }
        if let previous = tracked {
            for (id, follow) in previous { store.followUps[id] = follow }
            GitHubFeedback.saveFollowUps(store.followUps)
            tracked = nil
            return
        }
        var previous: [String: FeedbackFollowUp?] = [:]
        for entry in planItems(plan) where entry.state == "todo" {
            previous[entry.item.id] = .some(store.followUps[entry.item.id])
            store.update(entry.item) {
                $0.status = .wip
                $0.fixedIn = plan.version
            }
        }
        tracked = previous
    }

    func copyPlan() {
        guard let plan else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plan.markdown, forType: .string)
    }

    /// Le dépôt n'est pas encore dans mGIT : on demande son dossier, puis on l'ajoute à la liste.
    private func chooseClone(of repo: String, owner: String) async -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.message = L.t("agent.pick_clone", repo)
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        guard await FeedbackAgent.matches(url, repo: repo, owner: owner) else {
            store.error = L.t("agent.no_clone", repo)
            return nil
        }
        RepoStore.shared.addRepository(at: url)
        AppState.shared.repositories = RepoStore.shared.load()
        return url
    }

    /// Ouvre un Terminal avec Claude Code en mode plan dans le dépôt : c'est moi qui pilote.
    func handOff() {
        guard let plan else { return }
        let me = store.me
        Task {
            var found = await FeedbackAgent.clone(of: plan.repo, owner: me)
            if found == nil { found = await chooseClone(of: plan.repo, owner: me) }
            guard let clone = found else { return }
            let folder = AppPaths.supportDirectory.appendingPathComponent("agent")
            let brief = folder.appendingPathComponent("plan.md")
            let script = folder.appendingPathComponent("plan.command")
            func quoted(_ path: String) -> String { "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" }
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try "\(L.t("agent.handoff_intro"))\n\n\(plan.markdown)".write(to: brief, atomically: true, encoding: .utf8)
                try "#!/bin/zsh -l\ncd \(quoted(clone.path)) && claude --permission-mode plan \"$(cat \(quoted(brief.path)))\"\n"
                    .write(to: script, atomically: true, encoding: .utf8)
                try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)
                NSWorkspace.shared.open(script)
            } catch {
                store.error = error.localizedDescription
            }
        }
    }
}
