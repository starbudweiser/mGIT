import AppKit
import Foundation
import mGITCore

@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()

    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String)
        case downloading
        case failed(String)
    }

    static let repo = "starbudweiser/mGIT"
    static let teamID = "35KLMK53PN"
    private let interval: TimeInterval = 24 * 3600

    @Published private(set) var state: State = .idle
    @Published var autoUpdate: Bool {
        didSet { UserDefaults.standard.set(autoUpdate, forKey: "autoUpdate") }
    }
    private var assetURL: URL?
    private var isChecking = false

    private init() {
        self.autoUpdate = UserDefaults.standard.object(forKey: "autoUpdate") as? Bool ?? true
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    func checkIfDue(busy: Bool) {
        guard !AppPaths.isDev else { return }
        let last = UserDefaults.standard.object(forKey: "updateLastCheck") as? Date ?? .distantPast
        if (state == .idle || state == .upToDate), Date().timeIntervalSince(last) > interval, autoUpdate {
            Task { await check() }
        }
        if autoUpdate, !busy, case .available = state {
            Task { await install() }
        }
    }

    func check() async {
        guard !isChecking, state != .downloading else { return }
        isChecking = true
        state = .checking
        defer { isChecking = false }

        do {
            var req = URLRequest(url: URL(string: "https://api.github.com/repos/\(Self.repo)/releases/latest")!)
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.timeoutInterval = 20
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard (resp as? HTTPURLResponse)?.statusCode == 200,
                  let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String else {
                throw UpdateError.noRelease
            }
            UserDefaults.standard.set(Date(), forKey: "updateLastCheck")
            let assets = json["assets"] as? [[String: Any]] ?? []
            let zip = assets.first { ($0["name"] as? String)?.hasSuffix(".zip") == true }
            guard Self.isNewer(tag, than: currentVersion) else {
                state = .upToDate
                return
            }
            guard let urlStr = zip?["browser_download_url"] as? String, let url = URL(string: urlStr) else {
                throw UpdateError.noRelease
            }
            assetURL = url
            state = .available(version: tag.trimmingCharacters(in: CharacterSet(charactersIn: "vV")))
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func install() async {
        guard case .available = state, let url = assetURL else { return }
        state = .downloading
        do {
            let work = FileManager.default.temporaryDirectory.appendingPathComponent("mGIT-update-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
            let (tmp, resp) = try await URLSession.shared.download(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { throw UpdateError.download }
            let zip = work.appendingPathComponent("update.zip")
            try FileManager.default.moveItem(at: tmp, to: zip)
            let out = work.appendingPathComponent("out")
            _ = try await GitRunner.shared.runProcess(executable: "/usr/bin/ditto", arguments: ["-x", "-k", zip.path, out.path], in: nil, stdin: nil)
            let app = out.appendingPathComponent("mGIT.app")
            try await verify(app)
            try swapAndRelaunch(new: app, work: work)
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func verify(_ app: URL) async throws {
        let verifyRes = try await GitRunner.shared.runProcess(
            executable: "/usr/bin/codesign",
            arguments: ["--verify", "--deep", "--strict", app.path],
            in: nil,
            stdin: nil
        )
        guard verifyRes.exitCode == 0 else { throw UpdateError.badSignature }

        let infoRes = try await GitRunner.shared.runProcess(
            executable: "/usr/bin/codesign",
            arguments: ["-dv", "--verbose=2", app.path],
            in: nil,
            stdin: nil
        )
        guard (infoRes.stdout + infoRes.stderr).contains("TeamIdentifier=\(Self.teamID)") else {
            throw UpdateError.badSignature
        }

        guard let plist = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
              plist["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              let v = plist["CFBundleShortVersionString"] as? String,
              Self.isNewer(v, than: currentVersion) else {
            throw UpdateError.badVersion
        }
    }

    private func swapAndRelaunch(new: URL, work: URL) throws {
        let target = Bundle.main.bundlePath
        let script = work.appendingPathComponent("swap.sh")
        let body = """
        #!/bin/sh
        while kill -0 \(ProcessInfo.processInfo.processIdentifier) 2>/dev/null; do sleep 0.3; done
        rm -rf "\(target)" && /usr/bin/ditto "\(new.path)" "\(target)" && /usr/bin/open -g "\(target)"
        rm -rf "\(work.path)"
        """
        try body.write(to: script, atomically: true, encoding: .utf8)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = [script.path]
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        NSApp.terminate(nil)
    }

    static func isNewer(_ candidate: String, than current: String) -> Bool {
        let parse: (String) -> [Int] = { s in
            s.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                .split(separator: ".")
                .compactMap { Int($0) }
        }
        let a = parse(candidate)
        let b = parse(current)
        let n = max(a.count, b.count)
        for i in 0..<n {
            let av = i < a.count ? a[i] : 0
            let bv = i < b.count ? b[i] : 0
            if av != bv { return av > bv }
        }
        return false
    }

    enum UpdateError: LocalizedError {
        case noRelease, download, badSignature, badVersion
        var errorDescription: String? {
            switch self {
            case .noRelease: return L.t("upd.err.none")
            case .download: return L.t("upd.err.download")
            case .badSignature: return L.t("upd.err.signature")
            case .badVersion: return L.t("upd.err.version")
            }
        }
    }
}
