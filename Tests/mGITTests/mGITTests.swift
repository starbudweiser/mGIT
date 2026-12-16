import Darwin
import XCTest
@testable import mGITCore
@testable import mGIT

final class mGITTests: XCTestCase {
    func testStatusParserPorcelainV2() {
        let sample = """
        # branch.oid 1234567890abcdef
        # branch.head main
        # branch.upstream origin/main
        # branch.ab +2 -1
        1 .M N... 100644 100644 100644 aaa bbb Sources/GitRunner.swift
        1 A. N... 000000 100644 100644 000 ccc Sources/NewFile.swift
        ? README.md
        """
        let stats: [String: (Int, Int)] = [
            "Sources/GitRunner.swift": (14, 3),
            "Sources/NewFile.swift": (42, 0)
        ]
        let status = StatusParser.parse(sample, numstats: stats)
        XCTAssertEqual(status.branch, "main")
        XCTAssertEqual(status.upstream, "origin/main")
        XCTAssertEqual(status.ahead, 2)
        XCTAssertEqual(status.behind, 1)
        XCTAssertEqual(status.changes.count, 3)

        XCTAssertEqual(status.changes[0].kind, .modified)
        XCTAssertFalse(status.changes[0].isStaged)
        XCTAssertEqual(status.changes[0].additions, 14)
        XCTAssertEqual(status.changes[0].deletions, 3)

        XCTAssertEqual(status.changes[1].kind, .added)
        XCTAssertTrue(status.changes[1].isStaged)

        XCTAssertEqual(status.changes[2].kind, .untracked)
        XCTAssertEqual(status.changes[2].path, "README.md")
    }

    func testDiffParserUnifiedSplitAndPatch() {
        let raw = """
        diff --git a/Hello.swift b/Hello.swift
        index 111..222 100644
        --- a/Hello.swift
        +++ b/Hello.swift
        @@ -1,3 +1,4 @@
         let a = 1
        -let b = 2
        +let b = 3
        +let c = 4
         print(a)
        """
        let diff = DiffParser.parse(path: "Hello.swift", rawDiff: raw)
        XCTAssertFalse(diff.isBinary)
        XCTAssertEqual(diff.additions, 2)
        XCTAssertEqual(diff.deletions, 1)
        XCTAssertEqual(diff.hunks.count, 1)

        let rows = DiffParser.splitRows(for: diff.hunks[0])
        XCTAssertEqual(rows.count, 4)
        XCTAssertEqual(rows[1].left?.kind, .deletion)
        XCTAssertEqual(rows[1].right?.kind, .addition)
        XCTAssertNil(rows[2].left)
        XCTAssertEqual(rows[2].right?.kind, .addition)

        let patch = DiffParser.patch(for: diff, hunk: diff.hunks[0])
        XCTAssertTrue(patch.contains("@@ -1,3 +1,4 @@"))
        XCTAssertTrue(patch.contains("+let c = 4"))
    }

    func testLocalizationKeysCompleteAcrossFourLanguages() {
        guard let frKeys = L.tables["fr"].map({ Set($0.keys) }) else {
            XCTFail("Table fr absente")
            return
        }
        XCTAssertTrue(frKeys.contains("about.support"))
        XCTAssertTrue(frKeys.contains("upd.auto"))
        XCTAssertTrue(frKeys.contains("mcp.enable"))

        for code in ["en", "es", "it"] {
            guard let keys = L.tables[code].map({ Set($0.keys) }) else {
                XCTFail("Table \(code) absente")
                continue
            }
            XCTAssertEqual(keys, frKeys, "Clés différentes entre fr et \(code)")
        }
    }

    func testGitServiceEndToEndOnTempRepo() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mgit-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }

        let git = GitService.shared
        try await git.initRepository(at: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.name", "Test User"], in: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.email", "test@example.com"], in: tmp)

        let fileURL = tmp.appendingPathComponent("notes.txt")
        try "ligne 1\n".write(to: fileURL, atomically: true, encoding: .utf8)

        let st1 = try await git.status(in: tmp)
        XCTAssertEqual(st1.changes.count, 1)
        XCTAssertEqual(st1.changes[0].kind, .untracked)

        try await git.stage(paths: ["notes.txt"], in: tmp)
        try await git.commit(summary: "Premier commit", in: tmp)

        let commits = try await git.log(limit: 10, in: tmp)
        XCTAssertEqual(commits.count, 1)
        XCTAssertEqual(commits[0].subject, "Premier commit")

        try await git.createBranch(named: "feat/test", checkout: true, in: tmp)
        let branches = try await git.branches(in: tmp)
        XCTAssertTrue(branches.contains(where: { $0.name == "feat/test" && $0.isCurrent }))

        // Test tags + graphe topologique multi-branches façon GitUp
        try "ligne 2\n".write(to: fileURL, atomically: true, encoding: .utf8)
        try await git.stage(paths: ["notes.txt"], in: tmp)
        try await git.commit(summary: "Commit sur feat/test", in: tmp)
        try await git.createTag(named: "v0.1.0", in: tmp)

        let graph = try await git.commitGraph(limit: 50, in: tmp)
        XCTAssertEqual(graph.nodes.count, 2)
        XCTAssertEqual(graph.edges.count, 1)
        XCTAssertTrue(graph.nodes[0].isHead)
        XCTAssertTrue(graph.nodes[0].refs.contains(where: { $0.kind == .tag && $0.name == "v0.1.0" }))

        let tags = try await git.listTags(in: tmp)
        XCTAssertEqual(tags.first?.name, "v0.1.0")
    }
}

final class GitHubStatsTests: XCTestCase {
    func testHistoryIsKeptAcrossSnapshots() {
        func snapshot(_ visits: [String: Int]) -> StatsSnapshot {
            var repo = RepoStats(name: "a", fullName: "me/a", language: "Swift", stars: 0, forks: 0, issues: 0)
            repo.visits = visits
            return StatsSnapshot(login: "me", fetchedAt: Date(), repos: [repo])
        }
        let merged = snapshot(["2026-12-01": 5, "2026-12-02": 3]).merged(with: snapshot(["2026-11-01": 7, "2026-12-01": 2]))
        XCTAssertEqual(merged.repos[0].visits, ["2026-11-01": 7, "2026-12-01": 5, "2026-12-02": 3])
        XCTAssertEqual(merged.days(14).count, 14)
        XCTAssertEqual(merged.days(14).last, "2026-12-02")
        XCTAssertEqual(merged.days(0).first, "2026-11-01")
        XCTAssertEqual(merged.repos[0].visits(on: merged.days(14)), 8)
    }
}

final class CommandSafetyTests: XCTestCase {
    private func run(_ args: String...) throws -> CLIInvocation? {
        if case .run(let invocation) = try CLIArguments.parse(args) { return invocation }
        return nil
    }

    func testHelpNeverRunsAnything() throws {
        for args in [["stage", "--help"], ["stage", "-h"], ["discard", "--all", "--help"], ["push", "-h"], ["mcp", "--help"], ["commit", "-m", "--help"], ["help"], []] {
            XCTAssertEqual(try CLIArguments.parse(args), .help, args.joined(separator: " "))
        }
    }

    func testUnknownOrIncompleteCommandsAreRefused() {
        let refused = [["stage"], ["unstage"], ["discard"], ["stage", ""], ["stage", "--al"], ["stage", "--all", "a"],
                       ["discard", "-f"], ["push", "--force"], ["push", "origin"], ["reset", "abc", "--hard"],
                       ["stash", "drop"], ["stash", "push", "a.txt"], ["tag", "x"], ["squash", "deux", "-m", "x"],
                       ["commit", "-am", "x"], ["commit", "-m", "--amend"], ["status", "--repo"], ["status", "--repo=x"]]
        for args in refused {
            XCTAssertThrowsError(try CLIArguments.parse(args), args.joined(separator: " "))
        }
    }

    func testExplicitForms() throws {
        XCTAssertEqual(try run("stage", "--all")?.flags, ["--all"])
        XCTAssertEqual(try run("stage", "--", "-notes.txt")?.positionals, ["-notes.txt"])
        XCTAssertEqual(try run("commit", "-m", "t", "-b", "- point")?.values["-b"], "- point")
        XCTAssertEqual(try run("--json", "status")?.command, "status")
    }

    func testPathSelectionNeedsExplicitAll() throws {
        XCTAssertThrowsError(try PathSelection(params: [:]))
        XCTAssertThrowsError(try PathSelection(params: ["paths": ""]))
        XCTAssertThrowsError(try PathSelection(params: ["paths": "a", "all": "true"]))
        XCTAssertEqual(try PathSelection(params: ["all": "true"]), .all)
        XCTAssertEqual(try PathSelection(params: ["paths": "a\nb"]), .paths(["a", "b"]))
    }

    func testNothingIsTouchedWithoutExplicitRequest() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mgit-safety-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let git = GitService.shared
        try await git.initRepository(at: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.name", "Test"], in: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.email", "test@example.com"], in: tmp)
        let sub = tmp.appendingPathComponent("sub")
        try FileManager.default.createDirectory(at: sub, withIntermediateDirectories: true)
        let rootFile = tmp.appendingPathComponent("a.txt")
        let subFile = sub.appendingPathComponent("a.txt")
        try "1\n".write(to: rootFile, atomically: true, encoding: .utf8)
        try "1\n".write(to: subFile, atomically: true, encoding: .utf8)
        try await git.stageAll(in: tmp)
        try await git.commit(summary: "base", in: tmp)
        try "2\n".write(to: rootFile, atomically: true, encoding: .utf8)
        try "2\n".write(to: subFile, atomically: true, encoding: .utf8)

        do { try await git.stage(paths: [], in: tmp); XCTFail("liste vide acceptée") } catch {}
        do { try await git.discard(.paths(["a.txt", "absent"]), in: tmp); XCTFail("chemin inconnu accepté") } catch {}
        do { try await git.checkoutBranch(named: ".", in: tmp); XCTFail("checkout . accepté") } catch {}
        var changes = try await git.status(in: tmp).changes
        XCTAssertEqual(changes.count, 2)
        XCTAssertFalse(changes.contains { $0.isStaged })

        // Depuis un sous-dossier, « a.txt » désigne sub/a.txt, pas celui de la racine.
        try await git.discard(.paths(["a.txt"]), in: sub)
        changes = try await git.status(in: tmp).changes
        XCTAssertEqual(changes.map(\.path), ["a.txt"])
        XCTAssertEqual(try String(contentsOf: rootFile, encoding: .utf8), "2\n")
    }

    func testConfirmSettingIsReadFromThePreferencesDomain() {
        let domain = "fr.stephan.mgit.test-\(UUID().uuidString)"
        func write(_ value: Bool?) {
            CFPreferencesSetAppValue("mcpConfirmDestructive" as CFString, value.map { $0 as CFBoolean }, domain as CFString)
            CFPreferencesAppSynchronize(domain as CFString)
        }
        defer { write(nil) }
        XCTAssertTrue(AppPaths.confirmDestructive(domain: domain), "protégé par défaut")
        write(false)
        XCTAssertFalse(AppPaths.confirmDestructive(domain: domain))
        write(true)
        XCTAssertTrue(AppPaths.confirmDestructive(domain: domain))
    }

    func testParserUndoesGitQuoting() {
        let sample = #"""
        ? "\303\251t\303\251.txt"
        ? "a\"b\\c\td.txt"
        ? "un espace.txt"
        2 R. N... 100644 100644 100644 aaa aaa R100 "nouveau \"x\".txt"	"ancien \303\240.txt"
        """#
        let changes = StatusParser.parse(sample).changes
        XCTAssertEqual(changes.map(\.path), ["été.txt", "a\"b\\c\td.txt", "un espace.txt", "nouveau \"x\".txt"])
        XCTAssertEqual(changes.last?.oldPath, "ancien à.txt")
    }

    func testSpecialFileNamesCanBeStagedAndDiscardedByName() async throws {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("mgit-noms-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: tmp) }
        let git = GitService.shared
        try await git.initRepository(at: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.name", "Test"], in: tmp)
        _ = try await GitRunner.shared.runGit(["config", "user.email", "test@example.com"], in: tmp)
        let names = ["été.txt", "un espace.txt", "a \"guillemet\".txt", "anti\\slash.txt", "tab\tu.txt", "Élan à côté/ça va.txt"]
        func write(_ text: String) throws {
            for name in names {
                let url = tmp.appendingPathComponent(name)
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
        }

        try write("1\n")
        var changes = try await git.status(in: tmp).changes
        XCTAssertEqual(Set(changes.map(\.path)), Set(names))
        for name in names { try await git.stage(paths: [name], in: tmp) }
        changes = try await git.status(in: tmp).changes
        XCTAssertTrue(changes.allSatisfy { $0.isStaged && !$0.hasUnstagedChanges })
        try await git.unstage(paths: ["été.txt"], in: tmp)
        changes = try await git.status(in: tmp).changes
        XCTAssertEqual(changes.filter { !$0.isStaged }.map(\.path), ["été.txt"])
        try await git.stage(paths: ["été.txt"], in: tmp)
        try await git.commit(summary: "base", in: tmp)

        try write("2\n")
        changes = try await git.status(in: tmp).changes
        XCTAssertEqual(Set(changes.map(\.path)), Set(names))
        XCTAssertTrue(changes.allSatisfy { $0.additions == 1 && $0.deletions == 1 })
        for name in names { try await git.discard(.paths([name]), in: tmp) }
        changes = try await git.status(in: tmp).changes
        XCTAssertTrue(changes.isEmpty)

        // Écarter « a[1].txt » ne doit pas écarter « a1.txt », qui correspond au motif.
        let bracket = tmp.appendingPathComponent("a[1].txt")
        let plain = tmp.appendingPathComponent("a1.txt")
        for url in [bracket, plain] { try "1\n".write(to: url, atomically: true, encoding: .utf8) }
        try await git.stageAll(in: tmp)
        try await git.commit(summary: "crochets", in: tmp)
        for url in [bracket, plain] { try "2\n".write(to: url, atomically: true, encoding: .utf8) }
        try await git.discard(.paths(["a[1].txt"]), in: tmp)
        changes = try await git.status(in: tmp).changes
        XCTAssertEqual(changes.map(\.path), ["a1.txt"])
        try await git.discard(.paths(["a1.txt"]), in: tmp)

        _ = try await GitRunner.shared.runGit(["mv", "été.txt", "été \"2\".txt"], in: tmp)
        changes = try await git.status(in: tmp).changes
        XCTAssertEqual(changes.first?.path, "été \"2\".txt")
        XCTAssertEqual(changes.first?.oldPath, "été.txt")
    }

    func testUnansweredBridgeRequestIsNotReplayed() throws {
        let path = "/tmp/mgit-\(UUID().uuidString.prefix(8)).sock"
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(server); unlink(path) }
        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        _ = path.withCString { source in
            withUnsafeMutablePointer(to: &addr.sun_path.0) { strcpy($0, source) }
        }
        let bound = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { Darwin.bind(server, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        XCTAssertEqual(bound, 0)
        XCTAssertEqual(listen(server, 1), 0)
        // Le serveur ne répond jamais : la requête est remise, donc pas de repli (nil) qui la rejouerait.
        let response = SocketClient.send(BridgeRequest(action: "undo_last_commit"), socketPath: path, timeoutSeconds: 1)
        XCTAssertEqual(response?.ok, false)
        XCTAssertNil(SocketClient.send(BridgeRequest(action: "status"), socketPath: path + ".absent"))
    }
}
