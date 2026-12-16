import Foundation

public struct CommandResult: Sendable {
    public let exitCode: Int32
    public let stdout: String
    public let stderr: String

    public init(exitCode: Int32, stdout: String, stderr: String) {
        self.exitCode = exitCode
        self.stdout = stdout
        self.stderr = stderr
    }
}

public enum GitError: LocalizedError, Sendable {
    case executableNotFound(String)
    case commandFailed(String)
    case invalidRepository(String)
    case cancelled

    public var errorDescription: String? {
        switch self {
        case .executableNotFound(let name):
            return "Exécutable introuvable : \(name)"
        case .commandFailed(let detail):
            let trimmed = detail.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? "La commande git a échoué." : trimmed
        case .invalidRepository(let path):
            return "Dépôt Git invalide : \(path)"
        case .cancelled:
            return "Action annulée par l'utilisateur."
        }
    }
}

public final class GitRunner: Sendable {
    public static let shared = GitRunner()

    private let searchPaths = [
        "/opt/homebrew/bin",
        "/usr/local/bin",
        "/usr/bin",
        "/bin"
    ]

    public init() {}

    public func resolveExecutable(_ name: String) -> String? {
        let fm = FileManager.default
        for dir in searchPaths {
            let candidate = "\(dir)/\(name)"
            if fm.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public func gitVersion() async -> String {
        guard let res = try? await runGit(["--version"], in: nil), res.exitCode == 0 else {
            return "git"
        }
        let raw = res.stdout
            .replacingOccurrences(of: "git version ", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.split(separator: " ").first.map(String.init) ?? raw
    }

    public func runGit(
        _ arguments: [String],
        in directory: URL?,
        stdin: String? = nil
    ) async throws -> CommandResult {
        guard let gitPath = resolveExecutable("git") else {
            throw GitError.executableNotFound("git")
        }
        // Sans core.quotePath=false, git écrit « été » en octal (\303\251t\303\251) dans le statut et les diffs.
        return try await runProcess(executable: gitPath, arguments: ["-c", "core.quotePath=false"] + arguments, in: directory, stdin: stdin)
    }

    public func runGH(
        _ arguments: [String],
        in directory: URL?
    ) async throws -> CommandResult {
        guard let ghPath = resolveExecutable("gh") else {
            throw GitError.executableNotFound("gh")
        }
        return try await runProcess(executable: ghPath, arguments: arguments, in: directory, stdin: nil)
    }

    public func runProcess(
        executable: String,
        arguments: [String],
        in directory: URL?,
        stdin: String?
    ) async throws -> CommandResult {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                if let directory {
                    process.currentDirectoryURL = directory
                }
                var env = ProcessInfo.processInfo.environment
                env["PATH"] = (self.searchPaths + [env["PATH"] ?? ""]).joined(separator: ":")
                env["GIT_TERMINAL_PROMPT"] = "0"
                env["LC_ALL"] = "C.UTF-8"
                process.environment = env

                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                var inPipe: Pipe?
                if stdin != nil {
                    let p = Pipe()
                    process.standardInput = p
                    inPipe = p
                }

                do {
                    try process.run()
                } catch {
                    continuation.resume(throwing: error)
                    return
                }

                if let stdin, let inPipe {
                    if let data = stdin.data(using: .utf8) {
                        inPipe.fileHandleForWriting.write(data)
                    }
                    try? inPipe.fileHandleForWriting.close()
                }

                let group = DispatchGroup()
                var outData = Data()
                var errData = Data()

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                group.enter()
                DispatchQueue.global(qos: .userInitiated).async {
                    errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                process.waitUntilExit()
                group.wait()

                let result = CommandResult(
                    exitCode: process.terminationStatus,
                    stdout: String(decoding: outData, as: UTF8.self),
                    stderr: String(decoding: errData, as: UTF8.self)
                )
                continuation.resume(returning: result)
            }
        }
    }
}
