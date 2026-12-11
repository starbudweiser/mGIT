import Foundation
import mGITCore

@MainActor
final class FeedbackStore: ObservableObject {
    static let shared = FeedbackStore()

    enum Filter: String, CaseIterable { case todo, done, all }

    @Published var snapshot: FeedbackSnapshot? = GitHubFeedback.load()
    @Published var followUps = GitHubFeedback.loadFollowUps()
    @Published var loading = false
    @Published var sending = false
    @Published var error: String?
    @Published var filter: Filter = .todo
    @Published var repo: String?
    @Published var selected: String? = ProcessInfo.processInfo.environment["MGIT_FEEDBACK_ITEM"]
    /// Brouillons de réponse, par retour : changer de ticket ne les perd pas.
    @Published var drafts: [String: String] = [:]

    var me: String { snapshot?.login ?? "" }
    var items: [FeedbackItem] { snapshot?.items ?? [] }

    func status(_ item: FeedbackItem) -> FeedbackStatus { followUps[item.id]?.status ?? item.defaultStatus }
    func type(_ item: FeedbackItem) -> FeedbackType { followUps[item.id]?.type ?? item.defaultType }

    func update(_ item: FeedbackItem, _ change: (inout FeedbackFollowUp) -> Void) {
        var follow = followUps[item.id] ?? FeedbackFollowUp()
        change(&follow)
        followUps[item.id] = follow
        GitHubFeedback.saveFollowUps(followUps)
    }

    /// Ceux qui attendent une réponse d'abord, puis les plus récents.
    var visible: [FeedbackItem] {
        items.filter { item in
            (repo == nil || item.repo == repo)
                && (filter == .all || (status(item) == .fixed) == (filter == .done))
        }
        .sorted { a, b in
            let wa = a.isWaiting(me: me), wb = b.isWaiting(me: me)
            return wa == wb ? a.updated > b.updated : wa
        }
    }

    var current: FeedbackItem? { items.first { $0.id == selected } ?? visible.first }

    func refreshIfDue() {
        if let date = snapshot?.fetchedAt, Date().timeIntervalSince(date) < 15 * 60 { return }
        refresh()
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        error = nil
        Task {
            await collect()
            loading = false
        }
    }

    private func collect() async {
        do {
            let new = try await GitHubFeedback.fetch()
            GitHubFeedback.save(new)
            snapshot = new
        } catch {
            self.error = error.localizedDescription
        }
    }

    func send(_ item: FeedbackItem) {
        let body = (drafts[item.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty, !sending else { return }
        sending = true
        error = nil
        selected = item.id
        Task {
            do {
                try await GitHubFeedback.reply(to: item, body: body)
                drafts[item.id] = nil
                AgentStore.shared.prepared.remove(item.id)
                await collect()
            } catch {
                self.error = error.localizedDescription
            }
            sending = false
        }
    }
}
