import AppKit
import Foundation
import mGITCore

public enum MainPaneMode: String, CaseIterable {
    case changes
    case history
    case map
    case pullRequests
    case stats
    case feedback
}

public struct GitUpSnapshot: Sendable {
    public let label: String
    public let branch: String
    public let headSha: String
}

public enum DiffDisplayMode: String, CaseIterable {
    case unified
    case split
}

public struct PendingAgentGuard: Identifiable {
    public let id = UUID()
    public let source: String
    public let action: String
    public let detail: String
    public let resume: @Sendable (Bool) -> Void
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var repositories: [Repository] = []
    @Published var currentRepo: Repository?
    @Published var status: RepoStatus = RepoStatus()
    @Published var selectedFile: FileChange?
    @Published var currentDiff: FileDiff?
    @Published var commits: [CommitItem] = []
    @Published var selectedCommit: CommitItem?
    @Published var commitDiff: FileDiff?
    @Published var branches: [BranchItem] = []
    @Published var stashes: [StashItem] = []
    @Published var pullRequests: [PullRequestItem] = []
    @Published var selectedPR: PullRequestItem?
    @Published var commitGraph: CommitGraph = CommitGraph()
    @Published var selectedGraphNode: GraphNode?
    @Published var graphNodeDiff: FileDiff?
    @Published var reflogEntries: [ReflogEntry] = []
    @Published var graphSearch: String = ""
    @Published var undoStack: [GitUpSnapshot] = []
    @Published var redoStack: [GitUpSnapshot] = []

    @Published var paneMode: MainPaneMode = .changes
    @Published var diffMode: DiffDisplayMode = .unified
    @Published var fileFilter: String = ""
    @Published var commitFilter: String = ""
    @Published var commitSummary: String = ""
    @Published var commitDescription: String = ""
    @Published var amendMode: Bool = false

    @Published var showRepositoriesSheet: Bool = false
    @Published var showBranchesPopover: Bool = false
    @Published var showCreatePRSheet: Bool = false

    @Published var isBusy: Bool = false
    @Published var errorBanner: String?
    @Published var infoToast: String?
    @Published var gitVersionText: String = "git"
    @Published var gitUserName: String = ""
    @Published var gitUserEmail: String = ""
    @Published var ghStatusText: String = ""

    @Published var mcpEnabled: Bool {
        didSet {
            UserDefaults.standard.set(mcpEnabled, forKey: "mcpEnabled")
            if mcpEnabled { MCPBridgeServer.shared.start() } else { MCPBridgeServer.shared.stop() }
        }
    }
    @Published var mcpConfirmDestructive: Bool {
        didSet { UserDefaults.standard.set(mcpConfirmDestructive, forKey: "mcpConfirmDestructive") }
    }
    @Published var silentMode: Bool {
        didSet { UserDefaults.standard.set(silentMode, forKey: "silentMode") }
    }
    @Published var mcpBridgeRunning: Bool = false
    @Published var mcpLogs: [MCPLogEntry] = []
    @Published var pendingGuard: PendingAgentGuard?

    @Published var themeMode: AppThemeMode {
        didSet {
            UserDefaults.standard.set(themeMode.rawValue, forKey: "themeMode")
            Theme.applyAppearance(themeMode)
        }
    }
    @Published var language: AppLanguage {
        didSet {
            L.overrideLanguage = language
            objectWillChange.send()
        }
    }
    @Published var legibleFont: Bool {
        didSet { UserDefaults.standard.set(legibleFont, forKey: "legibleFont"); applyLook() }
    }
    @Published var textSize: Double {
        didSet { UserDefaults.standard.set(textSize, forKey: "textSize"); applyLook() }
    }
    @Published var interfaceZoom: Double {
        didSet { UserDefaults.standard.set(interfaceZoom, forKey: "interfaceZoom"); applyLook() }
    }
    @Published var settingsTab = 2
    private func applyLook() {
        Look.apply(legible: legibleFont, textScale: textSize)
        (NSApp.delegate as? AppDelegate)?.lookChanged()
    }
    @Published var externalEditor: String {
        didSet { UserDefaults.standard.set(externalEditor, forKey: "externalEditor") }
    }

    private let git = GitService.shared
    private let store = RepoStore.shared
    private var refreshTask: Task<Void, Never>?
    private var fsWatcher: DispatchSourceFileSystemObject?
    private var watchedFD: Int32 = -1

    private init() {
        let savedTheme = UserDefaults.standard.string(forKey: "themeMode") ?? AppThemeMode.dark.rawValue
        self.themeMode = AppThemeMode(rawValue: savedTheme) ?? .dark
        self.language = L.overrideLanguage
        // Variables d'environnement : essais et captures sans toucher aux réglages.
        let env = ProcessInfo.processInfo.environment
        self.legibleFont = env["MGIT_LEGIBLE"].map { $0 == "1" } ?? UserDefaults.standard.bool(forKey: "legibleFont")
        self.textSize = env["MGIT_TEXT"].flatMap(Double.init) ?? UserDefaults.standard.object(forKey: "textSize") as? Double ?? 1
        self.interfaceZoom = env["MGIT_ZOOM"].flatMap(Double.init) ?? UserDefaults.standard.object(forKey: "interfaceZoom") as? Double ?? 1
        self.settingsTab = env["MGIT_TAB"].flatMap(Int.init) ?? 2
        self.externalEditor = UserDefaults.standard.string(forKey: "externalEditor") ?? "Cursor"
        self.mcpEnabled = UserDefaults.standard.object(forKey: "mcpEnabled") as? Bool ?? true
        self.mcpConfirmDestructive = UserDefaults.standard.object(forKey: "mcpConfirmDestructive") as? Bool ?? true
        self.silentMode = UserDefaults.standard.object(forKey: "silentMode") as? Bool ?? false
        self.mcpLogs = AppPaths.readAgentLogs(limit: 100)

        self.repositories = store.load()
        self.currentRepo = repositories.first
        Look.apply(legible: legibleFont, textScale: textSize)
    }

    func bootstrap() async {
        Theme.applyAppearance(themeMode)
        gitVersionText = await GitRunner.shared.gitVersion()
        let user = await git.globalGitUser()
        gitUserName = user.name
        gitUserEmail = user.email
        ghStatusText = await git.ghAccountStatus()

        if mcpEnabled {
            MCPBridgeServer.shared.start()
        }
        if let repo = currentRepo {
            startWatching(repo: repo)
            await refreshAll()
        }
        Updater.shared.checkIfDue(busy: isBusy)
        StatsStore.shared.start()
    }

    var filteredChanges: [FileChange] {
        let q = fileFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return status.changes }
        return status.changes.filter { $0.path.localizedCaseInsensitiveContains(q) }
    }

    var filteredCommits: [CommitItem] {
        let q = commitFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return commits }
        return commits.filter {
            $0.subject.localizedCaseInsensitiveContains(q)
                || $0.authorName.localizedCaseInsensitiveContains(q)
                || $0.shortSha.localizedCaseInsensitiveContains(q)
        }
    }

    var stagedCount: Int {
        status.changes.filter(\.isStaged).count
    }

    func selectRepository(_ repo: Repository) {
        currentRepo = store.addRepository(at: repo.url)
        repositories = store.load()
        selectedFile = nil
        currentDiff = nil
        selectedCommit = nil
        commitDiff = nil
        showRepositoriesSheet = false
        startWatching(repo: repo)
        Task { await refreshAll() }
    }

    func addRepository(at url: URL) async {
        guard await git.isGitRepository(at: url) else {
            errorBanner = GitError.invalidRepository(url.path).localizedDescription
            return
        }
        let repo = store.addRepository(at: url)
        repositories = store.load()
        selectRepository(repo)
    }

    func scanFolder(at url: URL) async {
        let found = store.scanDirectory(at: url)
        repositories = store.load()
        if currentRepo == nil, let first = found.first {
            selectRepository(first)
        }
        showToast("\(found.count) dépôt(s) détecté(s).")
    }

    func cloneRepository(urlString: String, destinationParent: URL) async {
        var resolved = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !resolved.isEmpty else { return }
        if !resolved.contains("://") && !resolved.hasPrefix("git@") && resolved.contains("/") {
            resolved = "https://github.com/\(resolved).git"
        }
        let folderName = URL(string: resolved)?.deletingPathExtension().lastPathComponent ?? "repo"
        let dest = destinationParent.appendingPathComponent(folderName)
        await runAction {
            try await self.git.clone(url: resolved, into: dest)
            let repo = self.store.addRepository(at: dest)
            self.repositories = self.store.load()
            self.selectRepository(repo)
        }
    }

    func createNewRepository(name: String, parent: URL) async {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        let dest = parent.appendingPathComponent(clean)
        await runAction {
            try await self.git.initRepository(at: dest)
            let repo = self.store.addRepository(at: dest)
            self.repositories = self.store.load()
            self.selectRepository(repo)
        }
    }

    func refreshAll() async {
        guard let repo = currentRepo else { return }
        do {
            async let st = git.status(in: repo.url)
            async let br = git.branches(in: repo.url)
            async let lg = git.log(limit: 80, in: repo.url)
            async let sh = git.stashList(in: repo.url)
            async let gr = git.commitGraph(limit: 120, in: repo.url)
            async let rf = git.reflog(limit: 25, in: repo.url)

            let (newStatus, newBranches, newCommits, newStashes, newGraph) = try await (st, br, lg, sh, gr)
            let newReflog = (try? await rf) ?? []
            status = newStatus
            branches = newBranches
            commits = newCommits
            stashes = newStashes
            commitGraph = newGraph
            reflogEntries = newReflog
            errorBanner = nil

            if let curNode = selectedGraphNode, let match = newGraph.nodes.first(where: { $0.sha == curNode.sha }) {
                selectedGraphNode = match
            } else if let firstNode = newGraph.nodes.first {
                selectedGraphNode = firstNode
                if paneMode == .map {
                    await loadGraphNodeDiff(for: firstNode)
                }
            } else {
                selectedGraphNode = nil
                graphNodeDiff = nil
            }

            if let cur = selectedFile, let updated = newStatus.changes.first(where: { $0.path == cur.path }) {
                selectedFile = updated
                await loadDiff(for: updated)
            } else if let first = newStatus.changes.first {
                selectedFile = first
                await loadDiff(for: first)
            } else {
                selectedFile = nil
                currentDiff = nil
            }

            if selectedCommit == nil, let firstCommit = newCommits.first {
                selectedCommit = firstCommit
                await loadCommitDiff(for: firstCommit)
            }
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func loadDiff(for file: FileChange) async {
        guard let repo = currentRepo else { return }
        selectedFile = file
        do {
            currentDiff = try await git.diff(for: file, in: repo.url)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func loadCommitDiff(for commit: CommitItem) async {
        guard let repo = currentRepo else { return }
        selectedCommit = commit
        do {
            commitDiff = try await git.showCommitDiff(sha: commit.sha, in: repo.url)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func loadPullRequests() async {
        guard let repo = currentRepo else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            pullRequests = try await git.listPullRequests(in: repo.url)
            selectedPR = pullRequests.first
            errorBanner = nil
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    func toggleStage(_ file: FileChange) async {
        guard let repo = currentRepo else { return }
        await runAction {
            if file.isStaged && !file.hasUnstagedChanges {
                try await self.git.unstage(paths: [file.path], in: repo.url)
            } else {
                try await self.git.stage(paths: [file.path], in: repo.url)
            }
            await self.refreshAll()
        }
    }

    func toggleStageAll() async {
        guard let repo = currentRepo else { return }
        let allStaged = !status.changes.isEmpty && status.changes.allSatisfy { $0.isStaged && !$0.hasUnstagedChanges }
        await runAction {
            if allStaged {
                try await self.git.unstage(paths: [], in: repo.url)
            } else {
                try await self.git.stage(paths: [], in: repo.url)
            }
            await self.refreshAll()
        }
    }

    func stageHunk(_ hunk: DiffHunk) async {
        guard let repo = currentRepo, let diff = currentDiff else { return }
        await runAction {
            try await self.git.stageHunk(diff: diff, hunk: hunk, in: repo.url)
            await self.refreshAll()
        }
    }

    func discardHunk(_ hunk: DiffHunk) async {
        guard let repo = currentRepo, let diff = currentDiff else { return }
        await runAction {
            try await self.git.discardHunk(diff: diff, hunk: hunk, in: repo.url)
            await self.refreshAll()
        }
    }

    func commitStaged() async {
        guard let repo = currentRepo else { return }
        let summary = commitSummary
        let desc = commitDescription
        let amend = amendMode
        await runAction {
            if self.stagedCount == 0 && !self.status.changes.isEmpty {
                try await self.git.stage(paths: [], in: repo.url)
            }
            try await self.git.commit(summary: summary, description: desc, amend: amend, in: repo.url)
            self.commitSummary = ""
            self.commitDescription = ""
            self.amendMode = false
            await self.refreshAll()
        }
    }

    func undoLastCommit() async {
        guard let repo = currentRepo else { return }
        await runAction {
            try await self.git.undoLastCommit(in: repo.url)
            await self.refreshAll()
        }
    }

    func stashPush() async {
        guard let repo = currentRepo else { return }
        await runAction {
            try await self.git.stashPush(in: repo.url)
            await self.refreshAll()
        }
    }

    func stashPop() async {
        guard let repo = currentRepo else { return }
        await runAction {
            try await self.git.stashPop(in: repo.url)
            await self.refreshAll()
        }
    }

    func syncRemote() async {
        guard let repo = currentRepo else { return }
        await runAction {
            if self.status.upstream == nil {
                try await self.git.push(in: repo.url, setUpstreamBranch: self.status.branch)
            } else if self.status.behind > 0 && self.status.ahead == 0 {
                try await self.git.pull(in: repo.url)
            } else if self.status.ahead > 0 {
                try await self.git.push(in: repo.url)
            } else {
                try await self.git.fetch(in: repo.url)
            }
            await self.refreshAll()
        }
    }

    func checkoutBranch(_ name: String) async {
        guard let repo = currentRepo else { return }
        showBranchesPopover = false
        await runAction {
            try await self.git.checkoutBranch(named: name, in: repo.url)
            await self.refreshAll()
        }
    }

    func createBranch(_ name: String) async {
        guard let repo = currentRepo else { return }
        showBranchesPopover = false
        await runAction {
            try await self.git.createBranch(named: name, checkout: true, in: repo.url)
            await self.refreshAll()
        }
    }

    func mergeBranch(_ name: String) async {
        guard let repo = currentRepo else { return }
        showBranchesPopover = false
        await runAction {
            try await self.git.mergeBranch(named: name, in: repo.url)
            await self.refreshAll()
        }
    }

    func deleteBranch(_ name: String) async {
        guard let repo = currentRepo else { return }
        await runAction {
            try await self.git.deleteBranch(named: name, in: repo.url)
            await self.refreshAll()
        }
    }

    func revertCommit(_ commit: CommitItem) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Revert \(commit.shortSha)") {
            try await self.git.revertCommit(sha: commit.sha, in: repo.url)
        }
    }

    // MARK: - Actions GitUp (Carte visuelle + Undo/Redo)

    func loadGraphNodeDiff(for node: GraphNode) async {
        guard let repo = currentRepo else { return }
        selectedGraphNode = node
        do {
            graphNodeDiff = try await git.showCommitDiff(sha: node.sha, in: repo.url)
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func captureSnapshot(label: String) async -> GitUpSnapshot? {
        guard let repo = currentRepo, let sha = await git.headSha(in: repo.url) else { return nil }
        return GitUpSnapshot(label: label, branch: status.branch, headSha: sha)
    }

    private func runGitUpAction(label: String, _ work: @escaping () async throws -> Void) async {
        let before = await captureSnapshot(label: label)
        await runAction {
            try await work()
            if let before {
                self.undoStack.append(before)
                if self.undoStack.count > 30 { self.undoStack.removeFirst() }
                self.redoStack.removeAll()
            }
            await self.refreshAll()
            if let sel = self.selectedGraphNode {
                await self.loadGraphNodeDiff(for: sel)
            }
            self.showToast(label)
        }
    }

    func gitUpUndo() async {
        guard let repo = currentRepo, let snap = undoStack.popLast() else { return }
        let current = await captureSnapshot(label: snap.label)
        await runAction {
            if snap.branch != "HEAD" && snap.branch != self.status.branch {
                try? await self.git.checkoutBranch(named: snap.branch, in: repo.url)
            }
            try await self.git.reset(to: snap.headSha, mode: "soft", in: repo.url)
            if let current { self.redoStack.append(current) }
            await self.refreshAll()
            self.showToast("\(L.t("map.undone")) : \(snap.label)")
        }
    }

    func gitUpRedo() async {
        guard let repo = currentRepo, let snap = redoStack.popLast() else { return }
        let current = await captureSnapshot(label: snap.label)
        await runAction {
            if snap.branch != "HEAD" && snap.branch != self.status.branch {
                try? await self.git.checkoutBranch(named: snap.branch, in: repo.url)
            }
            try await self.git.reset(to: snap.headSha, mode: "soft", in: repo.url)
            if let current { self.undoStack.append(current) }
            await self.refreshAll()
            self.showToast("\(L.t("map.redone")) : \(snap.label)")
        }
    }

    func mapCheckout(node: GraphNode) async {
        guard let repo = currentRepo else { return }
        let target = node.refs.first(where: { $0.kind == .localBranch })?.name ?? node.sha
        await runGitUpAction(label: "Checkout \(target)") {
            try await self.git.checkoutBranch(named: target, in: repo.url)
        }
    }

    func mapCherryPick(node: GraphNode) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Cherry-pick \(node.shortSha)") {
            try await self.git.cherryPick(sha: node.sha, in: repo.url)
        }
    }

    func mapRevert(node: GraphNode) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Revert \(node.shortSha)") {
            try await self.git.revertCommit(sha: node.sha, in: repo.url)
        }
    }

    func mapRebaseOnto(node: GraphNode) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Rebase \(node.shortSha)") {
            try await self.git.rebase(onto: node.sha, in: repo.url)
        }
    }

    func mapMerge(node: GraphNode) async {
        guard let repo = currentRepo else { return }
        let target = node.refs.first(where: { $0.kind == .localBranch || $0.kind == .remoteBranch })?.name ?? node.sha
        await runGitUpAction(label: "Merge \(target)") {
            try await self.git.mergeBranch(named: target, in: repo.url)
        }
    }

    func mapReset(to sha: String, mode: String) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Reset --\(mode) \(String(sha.prefix(7)))") {
            try await self.git.reset(to: sha, mode: mode, in: repo.url)
        }
    }

    func mapCreateBranch(named name: String, at node: GraphNode) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Branch \(name)") {
            try await self.git.createBranch(named: name, at: node.sha, checkout: true, in: repo.url)
        }
    }

    func mapCreateTag(named name: String, at node: GraphNode) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Tag \(name)") {
            try await self.git.createTag(named: name, at: node.sha, in: repo.url)
        }
    }

    func mapSquashLast(count: Int, message: String) async {
        guard let repo = currentRepo else { return }
        await runGitUpAction(label: "Squash \(count) commits") {
            try await self.git.squashLast(count: count, message: message, in: repo.url)
        }
    }

    func createPR(title: String, body: String) async {
        guard let repo = currentRepo else { return }
        showCreatePRSheet = false
        await runAction {
            let url = try await self.git.createPullRequest(title: title, body: body, base: "main", in: repo.url)
            self.showToast("PR créée : \(url)")
            await self.loadPullRequests()
        }
    }

    func openInFinder(relativePath: String? = nil) {
        guard let repo = currentRepo else { return }
        let target = relativePath.map { repo.url.appendingPathComponent($0) } ?? repo.url
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    func openInEditor(relativePath: String? = nil) {
        guard let repo = currentRepo else { return }
        let target = relativePath.map { repo.url.appendingPathComponent($0) } ?? repo.url
        let appName = externalEditor
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID(for: appName)) {
            NSWorkspace.shared.open([target], withApplicationAt: appURL, configuration: NSWorkspace.OpenConfiguration())
        } else {
            NSWorkspace.shared.open(target)
        }
    }

    func openInTerminal() {
        let targetPath = currentRepo?.path ?? FileManager.default.homeDirectoryForCurrentUser.path
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = ["-a", "Terminal", targetPath]
        try? p.run()
    }

    func installCLISymlink() -> String {
        let source = AppPaths.cliBinaryPath
        let candidates = ["/usr/local/bin/mgit", FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/mgit").path]
        for dest in candidates {
            let dir = (dest as NSString).deletingLastPathComponent
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(atPath: dest)
            do {
                try FileManager.default.createSymbolicLink(atPath: dest, withDestinationPath: source)
                showToast("CLI installé : \(dest)")
                return dest
            } catch {
                continue
            }
        }
        errorBanner = "Impossible de créer le lien symbolique mgit."
        return ""
    }

    func recordMCPLog(source: String, method: String, summary: String, succeeded: Bool) {
        let entry = MCPLogEntry(source: source, method: method, summary: summary, succeeded: succeeded)
        mcpLogs.insert(entry, at: 0)
        if mcpLogs.count > 100 { mcpLogs.removeLast(mcpLogs.count - 100) }
        AppPaths.appendAgentLog(entry)
    }

    func showToast(_ text: String) {
        infoToast = text
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            if self.infoToast == text { self.infoToast = nil }
        }
    }

    private func runAction(_ work: @escaping () async throws -> Void) async {
        isBusy = true
        defer { isBusy = false }
        do {
            try await work()
            errorBanner = nil
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func bundleID(for editor: String) -> String {
        switch editor {
        case "Cursor": return "com.todesktop.230313mzl4w4u92"
        case "Visual Studio Code": return "com.microsoft.VSCode"
        case "Xcode": return "com.apple.dt.Xcode"
        case "Zed": return "dev.zed.Zed"
        default: return "com.apple.TextEdit"
        }
    }

    private func startWatching(repo: Repository) {
        fsWatcher?.cancel()
        fsWatcher = nil
        if watchedFD >= 0 {
            close(watchedFD)
            watchedFD = -1
        }
        let fd = open(repo.path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedFD = fd
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename, .delete, .attrib],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.scheduleDebouncedRefresh()
        }
        source.resume()
        fsWatcher = source
    }

    private func scheduleDebouncedRefresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            await self.refreshAll()
        }
    }
}
