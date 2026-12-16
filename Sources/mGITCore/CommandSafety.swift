import Foundation

/// Fichiers visés par stage / unstage / discard : « tout » n'existe que demandé en toutes lettres.
public enum PathSelection: Equatable, Sendable {
    case all
    case paths([String])

    public init(params: [String: String]) throws {
        let paths = (params["paths"] ?? "").split(separator: "\n").map(String.init).filter { !$0.isEmpty }
        let all = params["all"] == "true"
        if all && !paths.isEmpty {
            throw GitError.commandFailed("Indiquez des fichiers ou « tout » (--all, MCP : all=true), pas les deux.")
        }
        if all {
            self = .all
        } else if paths.isEmpty {
            throw GitError.commandFailed("Aucun fichier indiqué. Pour tout traiter : --all (MCP : all=true).")
        } else {
            self = .paths(paths)
        }
    }

    public var summary: String {
        switch self {
        case .all: return "tous les fichiers"
        case .paths(let paths): return paths.joined(separator: ", ")
        }
    }
}

public struct CLIInvocation: Equatable, Sendable {
    public let command: String
    public var positionals: [String] = []
    public var values: [String: String] = [:]
    public var flags: Set<String> = []
}

public enum CLIParsed: Equatable, Sendable {
    case help
    case run(CLIInvocation)
}

public struct CLIUsageError: LocalizedError, Equatable {
    public let message: String
    public init(message: String) { self.message = message }
    public var errorDescription: String? { message }
}

/// Lecture stricte de la ligne de commande : rien n'est ignoré, tout ce qui n'est pas compris est refusé.
public enum CLIArguments {
    private struct Spec {
        var usage: String
        var args: ClosedRange<Int> = 0...0
        var flags: Set<String> = []
        var values: Set<String> = []
    }

    private static let specs: [String: Spec] = [
        "repos": Spec(usage: "repos"),
        "open": Spec(usage: "open <dépôt|chemin>", args: 0...1),
        "add": Spec(usage: "add <chemin>", args: 0...1),
        "clone": Spec(usage: "clone <url> <destination>", args: 2...2),
        "logs": Spec(usage: "logs [-n 20]", values: ["-n"]),
        "graph": Spec(usage: "graph [-n 120]", values: ["-n"]),
        "map": Spec(usage: "map [-n 120]", values: ["-n"]),
        "cherry-pick": Spec(usage: "cherry-pick <sha>", args: 1...1),
        "rebase": Spec(usage: "rebase <cible>", args: 1...1),
        "reset": Spec(usage: "reset <sha> [--soft|--mixed]", args: 1...1, flags: ["--soft", "--mixed"]),
        "squash": Spec(usage: "squash <nb> -m \"message\"", args: 1...1, values: ["-m"]),
        "tag": Spec(usage: "tag [list | create <nom> [sha] | delete <nom>]", args: 0...3),
        "reflog": Spec(usage: "reflog [-n 25]", values: ["-n"]),
        "ui": Spec(usage: "ui <changes|history|map|prs|show|hide> [--file <chemin>]", args: 0...1, values: ["--file"]),
        "status": Spec(usage: "status"),
        "diff": Spec(usage: "diff [fichier] [--staged]", args: 0...1, flags: ["--staged"]),
        "log": Spec(usage: "log [-n 20]", values: ["-n"]),
        "show": Spec(usage: "show <sha>", args: 1...1),
        "stage": Spec(usage: "stage <fichiers…> | --all", args: 0...Int.max, flags: ["--all"]),
        "unstage": Spec(usage: "unstage <fichiers…> | --all", args: 0...Int.max, flags: ["--all"]),
        "discard": Spec(usage: "discard <fichiers…> | --all", args: 0...Int.max, flags: ["--all"]),
        "commit": Spec(usage: "commit -m \"message\" [-b \"desc\"] [--amend]", flags: ["--amend"], values: ["-m", "-b"]),
        "undo": Spec(usage: "undo"),
        "branches": Spec(usage: "branches"),
        "branch": Spec(usage: "branch <nom>", args: 1...1),
        "checkout": Spec(usage: "checkout <branche>", args: 1...1),
        "merge": Spec(usage: "merge <branche>", args: 1...1),
        "stash": Spec(usage: "stash [list | push [-m <msg>] | pop]", args: 0...1, values: ["-m"]),
        "fetch": Spec(usage: "fetch"),
        "pull": Spec(usage: "pull"),
        "push": Spec(usage: "push"),
        "pr": Spec(usage: "pr [list | create --title \"…\" [--body \"…\"]]", args: 0...1, values: ["--title", "--body"]),
        "mcp": Spec(usage: "mcp"),
    ]

    public static func parse(_ args: [String]) throws -> CLIParsed {
        // L'aide l'emporte sur tout le reste : rien n'est exécuté.
        let options = args.prefix { $0 != "--" }
        if options.contains("-h") || options.contains("--help") { return .help }

        var tokens = args[...]
        var leadingFlags: Set<String> = []
        while tokens.first == "--json" { leadingFlags.insert(tokens.removeFirst()) }
        guard let command = tokens.popFirst() else { return .help }
        if command == "help" { return .help }
        guard let spec = specs[command] else { throw CLIUsageError(message: "Commande inconnue : \(command)") }

        let values = spec.values.union(["--repo"])
        let flags = spec.flags.union(["--json"])
        var parsed = CLIInvocation(command: command, flags: leadingFlags)
        var optionsEnded = false
        while let token = tokens.popFirst() {
            if optionsEnded {
                parsed.positionals.append(token)
            } else if token == "--" {
                optionsEnded = true
            } else if values.contains(token) {
                guard let value = tokens.popFirst(), value != "--", !values.contains(value), !flags.contains(value) else {
                    throw CLIUsageError(message: "Valeur manquante après \(token).")
                }
                guard parsed.values[token] == nil else { throw CLIUsageError(message: "Option répétée : \(token)") }
                parsed.values[token] = value
            } else if flags.contains(token) {
                parsed.flags.insert(token)
            } else if token.count > 1 && token.hasPrefix("-") {
                throw CLIUsageError(message: "Option inconnue pour « mgit \(command) » : \(token) (rien n'a été exécuté)")
            } else {
                parsed.positionals.append(token)
            }
        }
        let usage = CLIUsageError(message: "Usage : mgit \(spec.usage)")
        guard spec.args.contains(parsed.positionals.count) else { throw usage }
        guard isConsistent(parsed) else { throw usage }
        return .run(parsed)
    }

    private static func isConsistent(_ i: CLIInvocation) -> Bool {
        let sub = i.positionals.first
        let count = i.positionals.count
        switch i.command {
        case "stage", "unstage", "discard":
            // Soit des fichiers, soit --all.
            return i.flags.contains("--all") == i.positionals.allSatisfy(\.isEmpty)
        case "reset":
            return !(i.flags.contains("--soft") && i.flags.contains("--mixed"))
        case "commit":
            return i.values["-m"] != nil
        case "squash":
            return i.values["-m"] != nil && (Int(i.positionals[0]) ?? 0) >= 2
        case "ui":
            return sub == nil || ["changes", "history", "map", "graph", "prs", "pull_requests", "show", "hide"].contains(sub)
        case "tag":
            switch sub {
            case nil: return true
            case "list": return count == 1
            case "create": return count >= 2
            case "delete": return count == 2
            default: return false
            }
        case "stash":
            if sub == "push" { return true }
            return (sub == nil || sub == "list" || sub == "pop") && i.values["-m"] == nil
        case "pr":
            if sub == "create" { return i.values["--title"] != nil }
            return (sub == nil || sub == "list") && i.values["--title"] == nil && i.values["--body"] == nil
        default:
            return true
        }
    }
}
