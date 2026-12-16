import Foundation

public final class RepoStore: Sendable {
    public static let shared = RepoStore()
    private let fileURL: URL

    public init(fileURL: URL = AppPaths.repositoriesFile) {
        self.fileURL = fileURL
    }

    public func load() -> [Repository] {
        guard let data = try? Data(contentsOf: fileURL),
              let repos = try? JSONDecoder().decode([Repository].self, from: data) else {
            return []
        }
        return repos.filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    public func save(_ repos: [Repository]) {
        guard let data = try? JSONEncoder().encode(repos) else { return }
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    @discardableResult
    public func addRepository(at url: URL) -> Repository {
        let normalized = url.standardizedFileURL.path
        var repos = load()
        if let idx = repos.firstIndex(where: { $0.path == normalized }) {
            repos[idx].lastOpened = Date()
            save(repos)
            return repos[idx]
        }
        let repo = Repository(name: url.lastPathComponent, path: normalized)
        repos.insert(repo, at: 0)
        save(repos)
        return repo
    }

    public func removeRepository(id: UUID) {
        var repos = load()
        repos.removeAll { $0.id == id }
        save(repos)
    }

    public func resolve(query: String) -> Repository? {
        let repos = load()
        let expanded = (query as NSString).expandingTildeInPath
        let std = URL(fileURLWithPath: expanded).standardizedFileURL.path
        if let byPath = repos.first(where: { $0.path == std }) {
            return byPath
        }
        if let byName = repos.first(where: { $0.name.caseInsensitiveCompare(query) == .orderedSame }) {
            return byName
        }
        return nil
    }

    /// Dépôt désigné explicitement (nom enregistré ou chemin). `nil` s'il n'existe pas : on n'en prend jamais un autre à la place.
    public func locate(_ query: String) -> URL? {
        if let found = resolve(query: query) { return found.url }
        let expanded = (query as NSString).expandingTildeInPath
        guard FileManager.default.fileExists(atPath: expanded) else { return nil }
        return URL(fileURLWithPath: expanded).standardizedFileURL
    }

    public func scanDirectory(at folderURL: URL) -> [Repository] {
        let fm = FileManager.default
        guard let entries = try? fm.contentsOfDirectory(
            at: folderURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else {
            return []
        }

        var discovered: [Repository] = []
        for entry in entries {
            let gitDir = entry.appendingPathComponent(".git")
            if fm.fileExists(atPath: gitDir.path) {
                discovered.append(addRepository(at: entry))
            }
        }
        return discovered
    }
}
