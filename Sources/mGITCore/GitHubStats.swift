import Foundation

public struct StatsRelease: Codable, Sendable, Hashable {
    public var tag: String
    public var date: String
    public var downloads: Int
}

public struct StatsCount: Codable, Sendable, Hashable {
    public var name: String
    public var count: Int

    public init(name: String, count: Int) {
        self.name = name
        self.count = count
    }
}

public struct RepoStats: Codable, Sendable, Identifiable, Hashable {
    public var name: String
    public var fullName: String
    public var language: String
    public var stars: Int
    public var forks: Int
    public var issues: Int
    public var downloads: Int = 0
    public var releases: [StatsRelease] = []
    /// Visites par jour (aaaa-mm-jj). GitHub n'en garde que 14 : les relevés successifs s'accumulent ici.
    public var visits: [String: Int] = [:]
    public var referrers: [StatsCount] = []
    public var paths: [StatsCount] = []
    public var id: String { fullName }

    public init(name: String, fullName: String, language: String, stars: Int, forks: Int, issues: Int) {
        self.name = name
        self.fullName = fullName
        self.language = language
        self.stars = stars
        self.forks = forks
        self.issues = issues
    }

    public func visits(on days: [String]) -> Int { days.reduce(0) { $0 + (visits[$1] ?? 0) } }
}

public struct StatsSnapshot: Codable, Sendable {
    public var login: String
    public var fetchedAt: Date
    public var repos: [RepoStats]

    public init(login: String, fetchedAt: Date, repos: [RepoStats]) {
        self.login = login
        self.fetchedAt = fetchedAt
        self.repos = repos
    }

    /// Les `count` derniers jours connus (0 : depuis le premier relevé), du plus ancien au plus récent.
    public func days(_ count: Int) -> [String] {
        let known = repos.flatMap { $0.visits.filter { $0.value > 0 }.keys }
        guard let last = known.max(), let first = known.min(),
              let end = Self.dayFormat.date(from: last), let start = Self.dayFormat.date(from: first) else { return [] }
        let length = count > 0 ? count : Int((end.timeIntervalSince(start) / 86400).rounded()) + 1
        return (0..<max(1, length)).reversed().map { Self.dayFormat.string(from: end.addingTimeInterval(-Double($0) * 86400)) }
    }

    /// Reprend l'historique des relevés précédents.
    public func merged(with old: StatsSnapshot?) -> StatsSnapshot {
        guard let old, old.login == login else { return self }
        let previous = Dictionary(old.repos.map { ($0.fullName, $0) }, uniquingKeysWith: { a, _ in a })
        var result = self
        result.repos = repos.map { repo in
            var r = repo
            if let p = previous[repo.fullName] { r.visits = p.visits.merging(repo.visits, uniquingKeysWith: max) }
            return r
        }
        return result
    }

    public static var dayFormat: DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }
}

/// Statistiques des dépôts publics du compte connecté à `gh`.
public enum GitHubStats {
    private static var file: URL { AppPaths.supportDirectory.appendingPathComponent("stats.json") }

    public static func load() -> StatsSnapshot? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(StatsSnapshot.self, from: data)
    }

    public static func save(_ snapshot: StatsSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: file, options: .atomic) }
    }

    private struct User: Decodable { let login: String }
    private struct Repo: Decodable {
        let name: String, full_name: String, language: String?
        let stargazers_count: Int, forks_count: Int, open_issues_count: Int
    }
    private struct Release: Decodable {
        struct Asset: Decodable { let download_count: Int }
        let tag_name: String, published_at: String?, draft: Bool, assets: [Asset]
    }
    private struct Views: Decodable {
        struct Day: Decodable { let timestamp: String, count: Int }
        let views: [Day]
    }
    private struct Referrer: Decodable { let referrer: String, count: Int }
    private struct Page: Decodable { let path: String, count: Int }

    private static func api<T: Decodable>(_ type: T.Type, _ path: String) async throws -> T {
        let res = try await GitRunner.shared.runGH(["api", path], in: nil)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return try JSONDecoder().decode(T.self, from: Data(res.stdout.utf8))
    }

    private static func pages<T: Decodable>(_ type: T.Type, _ path: String) async throws -> [T] {
        var all: [T] = []
        for page in 1...20 {
            let batch = try await api([T].self, "\(path)\(path.contains("?") ? "&" : "?")per_page=100&page=\(page)")
            all += batch
            if batch.count < 100 { break }
        }
        return all
    }

    /// `previous` fournit les valeurs d'un dépôt quand une requête échoue : un relevé partiel n'efface rien.
    private static func fill(_ repo: Repo, previous: RepoStats?) async -> RepoStats {
        var s = RepoStats(name: repo.name, fullName: repo.full_name, language: repo.language ?? "—",
                          stars: repo.stargazers_count, forks: repo.forks_count, issues: repo.open_issues_count)
        let base = "repos/\(repo.full_name)"
        if let releases = try? await pages(Release.self, "\(base)/releases") {
            let published = releases.filter { !$0.draft }
            s.releases = published.prefix(8).map {
                StatsRelease(tag: $0.tag_name, date: String(($0.published_at ?? "").prefix(10)),
                             downloads: $0.assets.reduce(0) { $0 + $1.download_count })
            }
            s.downloads = published.flatMap(\.assets).reduce(0) { $0 + $1.download_count }
        } else if let previous {
            s.releases = previous.releases
            s.downloads = previous.downloads
        }
        if let views = try? await api(Views.self, "\(base)/traffic/views") {
            s.visits = Dictionary(views.views.map { (String($0.timestamp.prefix(10)), $0.count) }, uniquingKeysWith: max)
        }
        if let refs = try? await api([Referrer].self, "\(base)/traffic/popular/referrers") {
            s.referrers = refs.map { StatsCount(name: $0.referrer, count: $0.count) }
        } else {
            s.referrers = previous?.referrers ?? []
        }
        if let paths = try? await api([Page].self, "\(base)/traffic/popular/paths") {
            s.paths = paths.prefix(5).map {
                let short = $0.path.replacingOccurrences(of: "/\(repo.full_name)", with: "")
                return StatsCount(name: short.isEmpty ? "/" : short, count: $0.count)
            }
        } else {
            s.paths = previous?.paths ?? []
        }
        return s
    }

    public static func fetch(previous: StatsSnapshot?, progress: @escaping @Sendable (Int, Int) -> Void) async throws -> StatsSnapshot {
        let login = try await api(User.self, "user").login
        let repos = try await pages(Repo.self, "user/repos?affiliation=owner&visibility=public")
        let old = Dictionary((previous?.repos ?? []).map { ($0.fullName, $0) }, uniquingKeysWith: { a, _ in a })
        var filled: [RepoStats] = []
        await withTaskGroup(of: RepoStats.self) { group in
            var next = 0
            func add() {
                guard next < repos.count else { return }
                let repo = repos[next]
                let before = old[repo.full_name]
                next += 1
                group.addTask { await fill(repo, previous: before) }
            }
            for _ in 0..<6 { add() }
            for await result in group {
                filled.append(result)
                progress(filled.count, repos.count)
                add()
            }
        }
        return StatsSnapshot(login: login, fetchedAt: Date(), repos: filled).merged(with: previous)
    }
}
