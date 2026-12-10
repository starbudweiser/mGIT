import Foundation
import mGITCore

@MainActor
final class StatsStore: ObservableObject {
    static let shared = StatsStore()

    @Published var snapshot: StatsSnapshot? = GitHubStats.load()
    @Published var progress: (done: Int, total: Int)?
    @Published var loading = false
    @Published var error: String?
    /// 14, 90 ou 0 (tout).
    @Published var period = 14
    @Published var sort: Sort = .downloads
    @Published var selected: String? = ProcessInfo.processInfo.environment["MGIT_STATS_REPO"]

    enum Sort { case downloads, visits, stars }
    private var timer: Timer?

    /// Un relevé par jour : sans cela les visites de plus de 14 jours sont perdues.
    func start() {
        refreshIfDue()
        timer = Timer.scheduledTimer(withTimeInterval: 3 * 3600, repeats: true) { _ in
            Task { @MainActor in StatsStore.shared.refreshIfDue() }
        }
    }

    func refreshIfDue() {
        if let date = snapshot?.fetchedAt, Date().timeIntervalSince(date) < 22 * 3600 { return }
        refresh()
    }

    func refresh() {
        guard !loading else { return }
        loading = true
        error = nil
        let previous = snapshot
        Task {
            do {
                let new = try await GitHubStats.fetch(previous: previous) { done, total in
                    Task { @MainActor in StatsStore.shared.progress = (done, total) }
                }
                GitHubStats.save(new)
                snapshot = new
            } catch {
                self.error = error.localizedDescription
            }
            loading = false
            progress = nil
        }
    }
}
