import AppKit
import SwiftUI
import mGITCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var mainWindow: NSWindow?
    private var isCaptureLaunch: Bool {
        CommandLine.arguments.contains("--capture") || CommandLine.arguments.contains("--capture-settings")
    }
    private var isSilentLaunch: Bool {
        CommandLine.arguments.contains("--silent")
            || CommandLine.arguments.contains("--background")
            || ProcessInfo.processInfo.environment["MGIT_SILENT"] == "1"
            || AppState.shared.silentMode
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let themeIdx = CommandLine.arguments.firstIndex(of: "--theme"),
           themeIdx + 1 < CommandLine.arguments.count,
           let mode = AppThemeMode(rawValue: CommandLine.arguments[themeIdx + 1]) {
            AppState.shared.themeMode = mode
        }

        if let repoIdx = CommandLine.arguments.firstIndex(of: "--repo"),
           repoIdx + 1 < CommandLine.arguments.count {
            let repoURL = URL(fileURLWithPath: CommandLine.arguments[repoIdx + 1])
            let repo = RepoStore.shared.addRepository(at: repoURL)
            AppState.shared.repositories = RepoStore.shared.load()
            AppState.shared.currentRepo = repo
        }

        if let viewIdx = CommandLine.arguments.firstIndex(of: "--view"),
           viewIdx + 1 < CommandLine.arguments.count {
            switch CommandLine.arguments[viewIdx + 1] {
            case "map": AppState.shared.paneMode = .map
            case "history": AppState.shared.paneMode = .history
            case "prs": AppState.shared.paneMode = .pullRequests
            default: AppState.shared.paneMode = .changes
            }
        }

        buildMenuBar()
        createMainWindow(showImmediately: !isSilentLaunch)

        Task {
            await AppState.shared.bootstrap()
            await handleCaptureIfRequested()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        !AppState.shared.silentMode
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            showMainWindow()
        }
        return true
    }

    func showMainWindow() {
        if mainWindow == nil { createMainWindow(showImmediately: true) }
        mainWindow?.mgitCenterOnPointerScreen()
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func hideMainWindow() {
        mainWindow?.orderOut(nil)
    }

    func applicationWillTerminate(_ notification: Notification) {
        MCPBridgeServer.shared.stop()
    }

    private func createMainWindow(showImmediately: Bool) {
        let hosting = NSHostingController(rootView: MainWindowView(state: AppState.shared))
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "mGIT"
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        let toolbar = NSToolbar(identifier: "fr.stephan.mgit.toolbar")
        toolbar.showsBaselineSeparator = false
        win.toolbar = toolbar
        win.toolbarStyle = .unified
        win.isMovableByWindowBackground = true
        win.backgroundColor = Theme.bgNS
        win.minSize = NSSize(width: 900, height: 560)
        win.isReleasedWhenClosed = false
        win.contentViewController = hosting
        win.setContentSize(NSSize(width: 1180, height: 740))
        win.mgitCenterOnPointerScreen()

        if showImmediately {
            win.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
        } else if isCaptureLaunch {
            win.orderBack(nil)
        } else {
            win.orderOut(nil)
        }
        self.mainWindow = win
    }

    private func handleCaptureIfRequested() async {
        if let idx = CommandLine.arguments.firstIndex(of: "--capture-settings"),
           idx + 1 < CommandLine.arguments.count {
            let outputPath = CommandLine.arguments[idx + 1]
            let settingsWin = SettingsWindowController.shared.show(silent: true)
            try? await Task.sleep(nanoseconds: 500_000_000)
            if let contentView = settingsWin.contentView {
                let bounds = contentView.bounds
                if let rep = contentView.bitmapImageRepForCachingDisplay(in: bounds) {
                    contentView.cacheDisplay(in: bounds, to: rep)
                    if let png = rep.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: outputPath))
                    }
                }
            }
            NSApp.terminate(nil)
            return
        }

        guard let idx = CommandLine.arguments.firstIndex(of: "--capture"),
              idx + 1 < CommandLine.arguments.count,
              let win = mainWindow else { return }
        let outputPath = CommandLine.arguments[idx + 1]
        try? await Task.sleep(nanoseconds: 700_000_000)

        if let targetView = win.contentView?.superview ?? win.contentView {
            let bounds = targetView.bounds
            if let rep = targetView.bitmapImageRepForCachingDisplay(in: bounds) {
                targetView.cacheDisplay(in: bounds, to: rep)
                if let png = rep.representation(using: .png, properties: [:]) {
                    try? png.write(to: URL(fileURLWithPath: outputPath))
                }
            }
        }
        NSApp.terminate(nil)
    }

    private func buildMenuBar() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: L.t("menu.about"), action: #selector(openAbout), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: L.t("menu.settings"), action: #selector(openSettings), keyEquivalent: ",")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: L.t("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func openAbout() {
        AboutWindowController.shared.show()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }
}
