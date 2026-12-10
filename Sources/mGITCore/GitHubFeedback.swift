import Foundation

public enum FeedbackKind: String, Codable, Sendable { case issue, pullRequest, discussion }
public enum FeedbackStatus: String, Codable, Sendable, CaseIterable { case new, confirmed, wip, fixed }
public enum FeedbackType: String, Codable, Sendable, CaseIterable { case bug, idea, question }

public struct FeedbackMessage: Codable, Sendable, Hashable {
    public var author: String
    public var date: String
    public var body: String

    public init(author: String, date: String, body: String) {
        self.author = author
        self.date = date
        self.body = body
    }
}

public struct FeedbackItem: Codable, Sendable, Identifiable, Hashable {
    /// Identifiant GraphQL : sert aussi à publier la réponse.
    public var id: String
    public var kind: FeedbackKind
    public var repo: String
    public var number: Int
    public var title: String
    public var author: String
    public var body: String
    public var url: String
    public var created: String
    public var updated: String
    public var closed: Bool
    public var labels: [String]
    public var comments: [FeedbackMessage]

    public init(id: String, kind: FeedbackKind, repo: String, number: Int, title: String, author: String, body: String,
                url: String, created: String, updated: String, closed: Bool, labels: [String], comments: [FeedbackMessage]) {
        self.id = id
        self.kind = kind
        self.repo = repo
        self.number = number
        self.title = title
        self.author = author
        self.body = body
        self.url = url
        self.created = created
        self.updated = updated
        self.closed = closed
        self.labels = labels
        self.comments = comments
    }

    /// Ouvert, et le dernier mot n'est pas le mien.
    public func isWaiting(me: String) -> Bool {
        !closed && (comments.last?.author ?? author) != me
    }

    public var defaultStatus: FeedbackStatus {
        if closed { return .fixed }
        return comments.isEmpty ? .new : .confirmed
    }

    public var defaultType: FeedbackType {
        let tags = labels.joined(separator: " ").lowercased()
        if tags.contains("bug") { return .bug }
        if tags.contains("enhancement") || tags.contains("idea") { return .idea }
        if tags.contains("question") { return .question }
        let text = title.lowercased()
        if ["crash", "fail", "bug", "invalid", "download", "error"].contains(where: text.contains) { return .bug }
        if kind == .pullRequest || text.contains("improve") || text.contains("feature") { return .idea }
        return .question
    }
}

/// Suivi local, jamais envoyé à GitHub.
public struct FeedbackFollowUp: Codable, Sendable, Hashable {
    public var status: FeedbackStatus?
    public var type: FeedbackType?
    public var fixedIn: String = ""
    public var note: String = ""

    public init() {}
}

public struct FeedbackSnapshot: Codable, Sendable {
    public var login: String
    public var fetchedAt: Date
    public var items: [FeedbackItem]

    public init(login: String, fetchedAt: Date, items: [FeedbackItem]) {
        self.login = login
        self.fetchedAt = fetchedAt
        self.items = items
    }
}

/// Tickets, propositions de code et discussions des dépôts publics du compte connecté à `gh`.
public enum GitHubFeedback {
    private static var cache: URL { AppPaths.supportDirectory.appendingPathComponent("feedback.json") }
    private static var followFile: URL { AppPaths.supportDirectory.appendingPathComponent("followup.json") }

    public static func load() -> FeedbackSnapshot? {
        guard let data = try? Data(contentsOf: cache) else { return nil }
        return try? JSONDecoder().decode(FeedbackSnapshot.self, from: data)
    }

    public static func save(_ snapshot: FeedbackSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) { try? data.write(to: cache, options: .atomic) }
    }

    public static func loadFollowUps() -> [String: FeedbackFollowUp] {
        guard let data = try? Data(contentsOf: followFile) else { return [:] }
        return (try? JSONDecoder().decode([String: FeedbackFollowUp].self, from: data)) ?? [:]
    }

    public static func saveFollowUps(_ follow: [String: FeedbackFollowUp]) {
        if let data = try? JSONEncoder().encode(follow) { try? data.write(to: followFile, options: .atomic) }
    }

    private struct Author: Decodable { let login: String; let __typename: String }
    private struct Comment: Decodable {
        let author: Author?, body: String, createdAt: String
        let replies: Nodes<Comment>?
    }
    private struct Nodes<T: Decodable>: Decodable { let nodes: [T] }
    private struct Label: Decodable { let name: String }
    private struct Repository: Decodable { let name: String }
    private struct Node: Decodable {
        let id: String, number: Int, title: String, body: String, url: String
        let createdAt: String, updatedAt: String, closed: Bool
        let author: Author?, repository: Repository
        let labels: Nodes<Label>?
        let comments: Nodes<Comment>
    }
    private struct Search: Decodable {
        struct Page: Decodable { let hasNextPage: Bool; let endCursor: String? }
        let pageInfo: Page
        let nodes: [Node]
    }
    private struct Response<T: Decodable>: Decodable { let data: T }
    private struct SearchData: Decodable { let search: Search }
    private struct ViewerData: Decodable {
        struct Viewer: Decodable { let login: String }
        let viewer: Viewer
    }

    private static func graphql<T: Decodable>(_ type: T.Type, _ query: String, _ variables: [String: String] = [:]) async throws -> T {
        var args = ["api", "graphql", "-f", "query=\(query)"]
        // -f : valeur brute, jamais interprétée par gh.
        for (name, value) in variables { args += ["-f", "\(name)=\(value)"] }
        let res = try await GitRunner.shared.runGH(args, in: nil)
        guard res.exitCode == 0 else { throw GitError.commandFailed(res.stderr) }
        return try JSONDecoder().decode(Response<T>.self, from: Data(res.stdout.utf8)).data
    }

    private static let who = "author{login __typename}"
    private static var common: String {
        "id number title body url createdAt updatedAt closed \(who) repository{name} labels(first:10){nodes{name}}"
    }

    private static func search(_ kind: FeedbackKind, login: String) async throws -> [FeedbackItem] {
        let comment = "\(who) body createdAt"
        let type = kind == .discussion ? "DISCUSSION" : "ISSUE"
        let qualifier = kind == .issue ? " is:issue" : kind == .pullRequest ? " is:pr" : ""
        let fragment: String
        switch kind {
        case .issue: fragment = "... on Issue{\(common) comments(last:50){nodes{\(comment)}}}"
        case .pullRequest: fragment = "... on PullRequest{\(common) comments(last:50){nodes{\(comment)}}}"
        case .discussion: fragment = "... on Discussion{\(common) comments(last:30){nodes{\(comment) replies(last:20){nodes{\(comment)}}}}}"
        }
        var cursor = ""
        var items: [FeedbackItem] = []
        for _ in 0..<6 {
            let after = cursor.isEmpty ? "" : ",after:\"\(cursor)\""
            let query = "query($q:String!){search(query:$q,type:\(type),first:30\(after)){pageInfo{hasNextPage endCursor} nodes{\(fragment)}}}"
            let page = try await graphql(SearchData.self, query, ["q": "user:\(login) is:public\(qualifier)"]).search
            items += page.nodes.compactMap { item($0, kind, login: login) }
            guard page.pageInfo.hasNextPage, let next = page.pageInfo.endCursor else { break }
            cursor = next
        }
        return items
    }

    /// Les robots sont écartés, comme ce que j'ai ouvert et auquel personne d'autre n'a répondu.
    private static func item(_ n: Node, _ kind: FeedbackKind, login: String) -> FeedbackItem? {
        let comments = n.comments.nodes
            .flatMap { [$0] + ($0.replies?.nodes ?? []) }
            .filter { $0.author?.__typename != "Bot" }
            .map { FeedbackMessage(author: $0.author?.login ?? "ghost", date: $0.createdAt, body: $0.body) }
        let author = n.author?.login ?? "ghost"
        guard n.author?.__typename != "Bot", author != login || comments.contains(where: { $0.author != login }) else { return nil }
        return FeedbackItem(id: n.id, kind: kind, repo: n.repository.name, number: n.number, title: n.title, author: author,
                            body: n.body, url: n.url, created: n.createdAt, updated: n.updatedAt, closed: n.closed,
                            labels: n.labels?.nodes.map(\.name) ?? [], comments: comments)
    }

    public static func fetch() async throws -> FeedbackSnapshot {
        let login = try await graphql(ViewerData.self, "{viewer{login}}").viewer.login
        async let issues = search(.issue, login: login)
        async let pulls = search(.pullRequest, login: login)
        async let discussions = search(.discussion, login: login)
        let items = try await issues + pulls + discussions
        return FeedbackSnapshot(login: login, fetchedAt: Date(), items: items)
    }

    /// Publie la réponse sur GitHub.
    public static func reply(to item: FeedbackItem, body: String) async throws {
        let query = item.kind == .discussion
            ? "mutation($id:ID!,$body:String!){addDiscussionComment(input:{discussionId:$id,body:$body}){clientMutationId}}"
            : "mutation($id:ID!,$body:String!){addComment(input:{subjectId:$id,body:$body}){clientMutationId}}"
        struct Ignored: Decodable {}
        _ = try await graphql(Ignored.self, query, ["id": item.id, "body": body])
    }
}
