import AppKit
import SwiftUI
import mGITCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    static let baseSize = NSSize(width: 960, height: 580)
    private var mainWindow: NSWindow?
    private var isCaptureLaunch: Bool {
        ["--capture", "--capture-settings", "--hold"].contains(where: CommandLine.arguments.contains)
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
            case "stats": AppState.shared.paneMode = .stats
            case "feedback": AppState.shared.paneMode = .feedback
            default: AppState.shared.paneMode = .changes
            }
        }

        buildMenuBar()
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let step = InterfaceZoom.shortcut(event) else { return event }
            self?.zoomStep(step)
            return nil
        }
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
        let hosting = NSHostingController(rootView: ZoomedRoot(state: AppState.shared) { MainWindowView(state: AppState.shared) })
        let win = ZoomableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1180, height: 740),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "mGIT"
        WindowChrome.apply(win)
        win.isMovableByWindowBackground = true
        win.backgroundColor = Theme.bgNS
        win.isReleasedWhenClosed = false
        // Taille et place mémorisées (dérogation à Socle, demandée pour mGIT).
        let saved = savedFrame()
        if let saved { win.setFrameOrigin(saved.origin) }
        let zoom = effectiveZoom(for: win)
        WindowChrome.scale = zoom
        win.contentViewController = hosting
        win.contentMinSize = NSSize(width: Self.baseSize.width * zoom, height: Self.baseSize.height * zoom)
        let area = (NSScreen.main?.visibleFrame.size) ?? NSSize(width: 1440, height: 900)
        win.setContentSize(NSSize(width: min(1180 * zoom, area.width).rounded(), height: min(740 * zoom, area.height).rounded()))
        if let saved {
            win.setFrame(saved, display: false)
        } else {
            win.mgitCenterOnPointerScreen()
        }
        // Après le placement : la mise en place ne doit pas écraser ce qui est mémorisé.
        win.delegate = self
        DispatchQueue.main.async { WindowChrome.placeButtons(win) }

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

    private static let frameKey = "mainWindowFrame"

    private func saveFrame(_ n: Notification) {
        // Les captures gardent la taille par défaut et ne changent rien.
        guard !isCaptureLaunch, let win = n.object as? NSWindow, win === mainWindow,
              !win.styleMask.contains(.fullScreen) else { return }
        UserDefaults.standard.set(NSStringFromRect(win.frame), forKey: Self.frameKey)
    }

    /// Cadre mémorisé, ramené dans l'écran qui le contient le plus ; nil si cet écran a disparu.
    private func savedFrame() -> NSRect? {
        guard !isCaptureLaunch, let text = UserDefaults.standard.string(forKey: Self.frameKey) else { return nil }
        var frame = NSRectFromString(text)
        func overlap(_ screen: NSScreen) -> CGFloat {
            let common = screen.visibleFrame.intersection(frame)
            return common.width * common.height
        }
        guard frame.width > 0, let screen = NSScreen.screens.max(by: { overlap($0) < overlap($1) }),
              overlap(screen) > 0 else { return nil }
        let area = screen.visibleFrame
        frame.size.width = min(frame.width, area.width)
        frame.size.height = min(frame.height, area.height)
        frame.origin.x = min(max(frame.minX, area.minX), area.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, area.minY), area.maxY - frame.height)
        return frame
    }

    func effectiveZoom(for window: NSWindow?) -> CGFloat {
        let area = (window?.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        return CGFloat(InterfaceZoom.fitting(AppState.shared.interfaceZoom, in: area, base: Self.baseSize))
    }

    /// Police, taille du texte ou taille de l'interface changées.
    func lookChanged() {
        guard let win = mainWindow else { return }
        InterfaceZoom.resize(win, to: effectiveZoom(for: win), base: Self.baseSize)
        SettingsWindowController.shared.applyZoom()
        AboutWindowController.shared.reset()
    }

    private func zoomStep(_ step: Int) {
        let area = (mainWindow?.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let allowed = InterfaceZoom.available(in: area, base: Self.baseSize)
        AppState.shared.interfaceZoom = InterfaceZoom.next(from: Double(WindowChrome.scale), step: step, in: allowed)
    }

    @objc private func zoomIn() { zoomStep(1) }
    @objc private func zoomOut() { zoomStep(-1) }
    @objc private func zoomReset() { zoomStep(0) }

    private func placeMainButtons(_ notification: Notification) {
        if let win = notification.object as? NSWindow { WindowChrome.placeButtons(win) }
    }
    func windowDidResize(_ n: Notification) {
        placeMainButtons(n)
        saveFrame(n)
    }
    func windowDidMove(_ n: Notification) { saveFrame(n) }
    func windowDidBecomeKey(_ n: Notification) { placeMainButtons(n) }
    func windowDidResignKey(_ n: Notification) { placeMainButtons(n) }
    func windowDidExitFullScreen(_ n: Notification) { placeMainButtons(n) }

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

        let viewItem = NSMenuItem()
        let viewMenu = NSMenu(title: L.t("menu.view"))
        InterfaceZoom.addMenuItems(to: viewMenu, titles: (L.t("menu.zoomIn"), L.t("menu.zoomOut"), L.t("menu.zoomReset")),
                                   target: self, actions: (#selector(zoomIn), #selector(zoomOut), #selector(zoomReset)))
        viewItem.submenu = viewMenu
        mainMenu.addItem(viewItem)

        NSApp.mainMenu = mainMenu
    }

    @objc private func openAbout() {
        AboutWindowController.shared.show()
    }

    @objc private func openSettings() {
        SettingsWindowController.shared.show()
    }
}
