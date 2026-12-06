import Foundation

public enum AppPaths {
    public static var isDev: Bool {
        if let id = Bundle.main.bundleIdentifier, id.hasSuffix(".dev") {
            return true
        }
        return ProcessInfo.processInfo.environment["MGIT_DEV"] == "1"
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

    public static var socketPath: String {
        supportDirectory.appendingPathComponent("mgit.sock").path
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
