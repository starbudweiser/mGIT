import Foundation

public enum AppPaths {
    public static var isDev: Bool {
        if let id = Bundle.main.bundleIdentifier, id.hasSuffix(".dev") {
            return true
        }
        return ProcessInfo.processInfo.environment["MGIT_DEV"] == "1"
    }

    public static var preferencesDomain: String {
        isDev ? "fr.stephan.mgit.dev" : "fr.stephan.mgit"
    }

    /// Réglage « Confirmer avant push… » écrit par l'appli. Lu par CFPreferences : `UserDefaults(suiteName:)`
    /// refuse l'identifiant du paquet courant, or mgit-cli vit dans celui de l'appli.
    public static func confirmDestructive(domain: String = preferencesDomain) -> Bool {
        // Le serveur MCP reste lancé longtemps : relire le réglage à chaque demande.
        CFPreferencesAppSynchronize(domain as CFString)
        return CFPreferencesCopyAppValue("mcpConfirmDestructive" as CFString, domain as CFString) as? Bool ?? true
    }

    public static var appFolderName: String {
        isDev ? "mGIT Dev" : "mGIT"
    }

    public static var supportDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent(appFolderName, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public static var repositoriesFile: URL {
        supportDirectory.appendingPathComponent("repositories.json")
    }

    public static var agentLogsFile: URL {
        supportDirectory.appendingPathComponent("agent_calls.jsonl")
    }

    public static var socketPath: String {
        supportDirectory.appendingPathComponent("mgit.sock").path
    }

    public static func appendAgentLog(_ entry: MCPLogEntry) {
        guard let data = try? JSONEncoder().encode(entry),
              var line = String(data: data, encoding: .utf8) else { return }
        line.append("\n")
        let url = agentLogsFile
        if FileManager.default.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            handle.write(Data(line.utf8))
        } else {
            try? Data(line.utf8).write(to: url, options: .atomic)
        }
    }

    public static func readAgentLogs(limit: Int = 50) -> [MCPLogEntry] {
        guard let content = try? String(contentsOf: agentLogsFile, encoding: .utf8) else { return [] }
        let decoder = JSONDecoder()
        let entries = content
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> MCPLogEntry? in
                guard let data = String(line).data(using: .utf8) else { return nil }
                return try? decoder.decode(MCPLogEntry.self, from: data)
            }
        return Array(entries.suffix(limit).reversed())
    }

    public static var installedAppBundlePath: String {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Applications/Applications Personnelles/mGIT.app"
    }

    public static var cliBinaryPath: String {
        if let execURL = Bundle.main.executableURL {
            let sibling = execURL.deletingLastPathComponent().appendingPathComponent("mgit-cli")
            if FileManager.default.isExecutableFile(atPath: sibling.path) {
                return sibling.path
            }
        }
        return "\(installedAppBundlePath)/Contents/MacOS/mgit-cli"
    }
}
