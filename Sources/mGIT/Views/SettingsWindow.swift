import AppKit
import SwiftUI
import mGITCore

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func applyZoom() {
        guard let window else { return }
        let zoom = WindowChrome.scale
        let area = (window.screen ?? NSScreen.main)?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        window.setContentSize(NSSize(width: (640 * zoom).rounded(), height: min(680 * zoom, area.height - 20).rounded()))
    }

    @discardableResult
    func show(silent: Bool = false) -> NSWindow {
        if let existing = window {
            existing.mgitCenterOnMainWindow()
            if silent { existing.orderBack(nil) } else { existing.makeKeyAndOrderFront(nil) }
            return existing
        }

        let hosting = NSHostingController(rootView: ZoomedRoot(state: AppState.shared) { SettingsView(state: AppState.shared, updater: Updater.shared) })
        let win = ZoomableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 680),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L.t("settings.title")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        let toolbar = NSToolbar(identifier: "fr.stephan.mgit.settings.toolbar")
        toolbar.showsBaselineSeparator = false
        win.toolbar = toolbar
        win.toolbarStyle = .unified
        win.backgroundColor = Theme.bgNS
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.contentViewController = hosting
        self.window = win
        applyZoom()
        win.mgitCenterOnMainWindow()
        if silent { win.orderBack(nil) } else { win.makeKeyAndOrderFront(nil) }
        return win
    }
}

struct SettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var updater: Updater
    @State private var copiedConfig = false
    @State private var showLogs = false
    @State private var cliInstalledPath: String? = SettingsView.detectInstalledCLI()

    private var mcpConfigSnippet: String {
        """
        {
          "mcpServers": {
            "mgit": {
              "command": "\(AppPaths.cliBinaryPath)",
              "args": ["mcp"]
            }
          }
        }
        """
    }

    private static func detectInstalledCLI() -> String? {
        let candidates = [
            "/usr/local/bin/mgit",
            FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/mgit").path
        ]
        return candidates.first { FileManager.default.fileExists(atPath: $0) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'onglets centrée avec pastilles pastel
            HStack(spacing: 8) {
                Spacer()
                settingsTab(icon: "gearshape.fill", title: L.t("settings.tab.general"), bg: Theme.accentBg, fg: Theme.accentText, idx: 0)
                settingsTab(icon: "point.topleft.down.to.point.bottomright.curvepath", title: L.t("settings.tab.git"), bg: Theme.okBg, fg: Theme.ok, idx: 1)
                settingsTab(icon: "bolt.horizontal.fill", title: L.t("settings.tab.mcp"), bg: Theme.lavBg, fg: Theme.lav, idx: 2)
                settingsTab(icon: "arrow.triangle.2.circlepath", title: L.t("settings.tab.updates"), bg: Theme.warnBg, fg: Theme.warn, idx: 3)
                Spacer()
            }
            .textHeight(76)
            .background(Theme.panel.opacity(0.6))
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }
            .ignoresSafeArea(.container, edges: .top)

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch state.settingsTab {
                    case 0: generalTab
                    case 1: gitTab
                    case 2: mcpTab
                    default: updatesTab
                    }
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
        }
        .frame(width: 640)
        .frame(maxHeight: .infinity)
        .background(Theme.bg)
        .tint(Theme.accent)
    }

    private func settingsTab(icon: String, title: String, bg: Color, fg: Color, idx: Int) -> some View {
        let active = state.settingsTab == idx
        return Button { state.settingsTab = idx } label: {
            VStack(spacing: 5) {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(active ? fg : bg)
                    .frame(width: 28, height: 28)
                    .overlay(
                        Image(systemName: icon)
                            .font(.app(size: 13.5, weight: .semibold))
                            .foregroundColor(active ? Theme.onAccent : fg)
                    )
                Text(title)
                    .font(.app(size: 11, weight: active ? .semibold : .medium))
                    .foregroundColor(active ? Theme.text : Theme.textSecondary)
            }
            .textFrame(width: 92, height: 60)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(active ? Theme.selected : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private func sectionHeader(_ title: String, color: Color = Theme.accentText) -> some View {
        Text(title)
            .font(.app(size: 12, weight: .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 6)
    }

    private func rowIcon(_ systemName: String, bg: Color, fg: Color) -> some View {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
            .fill(bg)
            .frame(width: 28, height: 28)
            .overlay(
                Image(systemName: systemName)
                    .font(.app(size: 13, weight: .semibold))
                    .foregroundColor(fg)
            )
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(L.t("settings.tab.general"), color: Theme.accentText)

            VStack(spacing: 0) {
                settingsRow(
                    icon: "circle.lefthalf.filled", iconBg: Theme.accentBg, iconFg: Theme.accentText,
                    title: L.t("settings.theme")
                ) {
                    HStack(spacing: 2) {
                        themeChoice(L.t("settings.theme.light"), mode: .light)
                        themeChoice(L.t("settings.theme.dark"), mode: .dark)
                        themeChoice(L.t("settings.theme.auto"), mode: .auto)
                    }
                    .padding(2)
                    .background(Capsule().fill(Theme.sunken))
                }
                rowDivider
                settingsRow(
                    icon: "textformat", iconBg: Theme.okBg, iconFg: Theme.ok,
                    title: L.t("look.legible")
                ) {
                    SandToggle(isOn: $state.legibleFont)
                }
                rowDivider
                settingsRow(
                    icon: "textformat.size", iconBg: Theme.warnBg, iconFg: Theme.warn,
                    title: L.t("look.textSize")
                ) {
                    sizeChoices(Look.textSizes, current: state.textSize) { state.textSize = $0 }
                }
                rowDivider
                settingsRow(
                    icon: "plus.magnifyingglass", iconBg: Theme.accentBg, iconFg: Theme.accentText,
                    title: L.t("look.size")
                ) {
                    sizeChoices(InterfaceZoom.levels, current: state.interfaceZoom) { state.interfaceZoom = $0 }
                }
                rowDivider
                settingsRow(
                    icon: "globe", iconBg: Theme.lavBg, iconFg: Theme.lav,
                    title: L.t("settings.language")
                ) {
                    Picker("", selection: $state.language) {
                        Text(L.t("settings.lang.system")).tag(AppLanguage.system)
                        Text("Français").tag(AppLanguage.fr)
                        Text("English").tag(AppLanguage.en)
                        Text("Español").tag(AppLanguage.es)
                        Text("Italiano").tag(AppLanguage.it)
                    }
                    .labelsHidden()
                    .frame(width: 150)
                }
                rowDivider
                settingsRow(
                    icon: "chevron.left.forwardslash.chevron.right", iconBg: Theme.okBg, iconFg: Theme.ok,
                    title: L.t("settings.editor")
                ) {
                    Picker("", selection: $state.externalEditor) {
                        Text("Cursor").tag("Cursor")
                        Text("Visual Studio Code").tag("Visual Studio Code")
                        Text("Xcode").tag("Xcode")
                        Text("Zed").tag("Zed")
                        Text("TextEdit").tag("TextEdit")
                    }
                    .labelsHidden()
                    .frame(width: 170)
                }
            }
            .matSurface(radius: 13, fill: Theme.panel)
        }
    }

    private func themeChoice(_ title: String, mode: AppThemeMode) -> some View {
        let active = state.themeMode == mode
        return Button { state.themeMode = mode } label: {
            Text(title)
                .font(.app(size: 11.5, weight: active ? .semibold : .medium))
                .foregroundColor(active ? Theme.onAccent : Theme.textSecondary)
                .padding(.horizontal, 11)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? Theme.accent : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var gitTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(L.t("settings.git.identity"), color: Theme.ok)

            VStack(spacing: 0) {
                settingsRow(
                    icon: "person.fill", iconBg: Theme.accentBg, iconFg: Theme.accentText,
                    title: L.t("settings.git.name")
                ) {
                    Text(state.gitUserName.isEmpty ? "—" : state.gitUserName)
                        .font(.app(size: 12, design: .monospaced))
                        .foregroundColor(Theme.text)
                }
                rowDivider
                settingsRow(
                    icon: "envelope.fill", iconBg: Theme.lavBg, iconFg: Theme.lav,
                    title: L.t("settings.git.email")
                ) {
                    Text(state.gitUserEmail.isEmpty ? "—" : state.gitUserEmail)
                        .font(.app(size: 12, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }
                rowDivider
                settingsRow(
                    icon: "checkmark.seal.fill", iconBg: Theme.okBg, iconFg: Theme.ok,
                    title: L.t("settings.git.gh")
                ) {
                    Text(state.ghStatusText)
                        .font(.app(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.ok)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.okBg))
                }
            }
            .matSurface(radius: 13, fill: Theme.panel)
        }
    }

    private var mcpTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            // 1. CLI
            VStack(alignment: .leading, spacing: 7) {
                sectionHeader(L.t("mcp.cli_section"), color: Theme.accentText)

                VStack(spacing: 0) {
                    settingsRow(
                        icon: "terminal.fill", iconBg: Theme.accentBg, iconFg: Theme.accentText,
                        title: L.t("mcp.cli_cmd"),
                        subtitle: cliInstalledPath ?? AppPaths.cliBinaryPath
                    ) {
                        Button {
                            let installed = state.installCLISymlink()
                            if !installed.isEmpty { cliInstalledPath = installed }
                        } label: {
                            HStack(spacing: 5) {
                                if cliInstalledPath != nil {
                                    Image(systemName: "checkmark")
                                        .font(.app(size: 10.5, weight: .bold))
                                }
                                Text(cliInstalledPath != nil ? L.t("mcp.cli_installed") : L.t("mcp.cli_install"))
                                    .font(.app(size: 12, weight: .semibold))
                            }
                            .foregroundColor(cliInstalledPath != nil ? Theme.ok : Theme.onAccent)
                            .padding(.horizontal, 12)
                            .textHeight(30)
                            .background(Capsule().fill(cliInstalledPath != nil ? Theme.okBg : Theme.accent))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .matSurface(radius: 13, fill: Theme.panel)
            }

            // 2. Serveur MCP local
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    sectionHeader(L.t("mcp.server_section"), color: Theme.lav)
                    Spacer()
                    HStack(spacing: 5) {
                        Circle()
                            .fill(state.mcpBridgeRunning ? Theme.ok : Theme.err)
                            .frame(width: 7, height: 7)
                        Text(state.mcpBridgeRunning ? L.t("status.mcp_active") : L.t("status.mcp_off"))
                            .font(.app(size: 11, weight: .semibold))
                            .foregroundColor(state.mcpBridgeRunning ? Theme.ok : Theme.err)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(state.mcpBridgeRunning ? Theme.okBg : Theme.errBg))
                }

                VStack(spacing: 0) {
                    settingsRow(
                        icon: "bolt.horizontal.fill", iconBg: Theme.lavBg, iconFg: Theme.lav,
                        title: L.t("mcp.enable"),
                        subtitle: AppPaths.socketPath
                    ) {
                        SandToggle(isOn: $state.mcpEnabled)
                    }
                    rowDivider
                    settingsRow(
                        icon: "moon.fill", iconBg: Theme.accentBg, iconFg: Theme.accentText,
                        title: L.t("mcp.silent_mode"),
                        subtitle: L.t("mcp.silent_sub")
                    ) {
                        SandToggle(isOn: $state.silentMode)
                    }
                    rowDivider
                    settingsRow(
                        icon: "shield.lefthalf.filled", iconBg: Theme.warnBg, iconFg: Theme.warn,
                        title: L.t("mcp.confirm_destructive"),
                        subtitle: L.t("mcp.confirm_sub")
                    ) {
                        SandToggle(isOn: $state.mcpConfirmDestructive)
                    }
                }
                .matSurface(radius: 13, fill: Theme.panel)
            }

            // 3. Configuration JSON colorée
            VStack(alignment: .leading, spacing: 8) {
                sectionHeader(L.t("mcp.config_title"), color: Theme.ok)

                VStack(alignment: .leading, spacing: 2) {
                    jsonLine("{", color: Theme.textSecondary)
                    jsonKeyValue("  \"mcpServers\"", ": {", keyColor: Theme.accentText, valColor: Theme.textSecondary)
                    jsonKeyValue("    \"mgit\"", ": {", keyColor: Theme.lav, valColor: Theme.textSecondary)
                    jsonKeyValue("      \"command\"", ": \"\(AppPaths.cliBinaryPath)\",", keyColor: Theme.accentText, valColor: Theme.ok)
                    jsonKeyValue("      \"args\"", ": [\"mcp\"]", keyColor: Theme.accentText, valColor: Theme.warn)
                    jsonLine("    }", color: Theme.textSecondary)
                    jsonLine("  }", color: Theme.textSecondary)
                    jsonLine("}", color: Theme.textSecondary)
                }
                .font(.app(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Theme.sunken))
                .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5))

                HStack {
                    Button {
                        showLogs.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "list.bullet.rectangle")
                                .font(.app(size: 11.5))
                            Text(L.t("mcp.logs", state.mcpLogs.count))
                                .font(.app(size: 12, weight: .medium))
                        }
                        .foregroundColor(Theme.lav)
                        .padding(.horizontal, 12)
                        .textHeight(30)
                        .background(Capsule().fill(Theme.lavBg))
                    }
                    .buttonStyle(.plain)

                    Spacer()

                    Button {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(mcpConfigSnippet, forType: .string)
                        copiedConfig = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedConfig = false }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: copiedConfig ? "checkmark" : "doc.on.doc")
                                .font(.app(size: 11.5, weight: .semibold))
                            Text(copiedConfig ? L.t("mcp.copied") : L.t("mcp.copy_config"))
                                .font(.app(size: 12, weight: .semibold))
                        }
                        .foregroundColor(copiedConfig ? Theme.ok : Theme.onAccent)
                        .padding(.horizontal, 14)
                        .textHeight(30)
                        .background(Capsule().fill(copiedConfig ? Theme.okBg : Theme.accent))
                    }
                    .buttonStyle(.plain)
                }

                if showLogs {
                    VStack(alignment: .leading, spacing: 5) {
                        if state.mcpLogs.isEmpty {
                            Text(L.t("mcp.logs_empty"))
                                .font(.app(size: 11.5))
                                .foregroundColor(Theme.textSecondary)
                        } else {
                            ForEach(state.mcpLogs.prefix(10)) { entry in
                                HStack(spacing: 8) {
                                    Text(entry.source.uppercased())
                                        .font(.app(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(Theme.lav)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Theme.lavBg))
                                    Text(entry.method)
                                        .font(.app(size: 11, weight: .semibold, design: .monospaced))
                                        .foregroundColor(entry.succeeded ? Theme.ok : Theme.err)
                                    Text(entry.summary)
                                        .font(.app(size: 11))
                                        .foregroundColor(Theme.textSecondary)
                                        .lineLimit(1)
                                    Spacer()
                                }
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.sunken))
                }
            }
        }
    }

    private func jsonLine(_ text: String, color: Color) -> some View {
        Text(text).foregroundColor(color)
    }

    private func jsonKeyValue(_ key: String, _ val: String, keyColor: Color, valColor: Color) -> some View {
        (Text(key).foregroundColor(keyColor) + Text(val).foregroundColor(valColor))
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var updatesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(L.t("upd.section"), color: Theme.warn)

            VStack(spacing: 0) {
                settingsRow(
                    icon: "arrow.down.circle.fill", iconBg: Theme.warnBg, iconFg: Theme.warn,
                    title: L.t("upd.auto")
                ) {
                    SandToggle(isOn: $updater.autoUpdate)
                }
                rowDivider
                settingsRow(
                    icon: "sparkles", iconBg: Theme.okBg, iconFg: Theme.ok,
                    title: "\(L.t("upd.current")) : \(updater.currentVersion) (\(updater.buildNumber))",
                    subtitle: updateStatusText
                ) {
                    if case .available = updater.state {
                        Button(L.t("upd.install")) {
                            Task { await updater.install() }
                        }
                        .buttonStyle(.plain)
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .textHeight(30)
                        .background(Capsule().fill(Theme.accent))
                    } else {
                        Button(L.t("upd.check")) {
                            Task { await updater.check() }
                        }
                        .buttonStyle(.plain)
                        .font(.app(size: 12, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .textHeight(30)
                        .background(Capsule().fill(Theme.accent))
                    }
                }
            }
            .matSurface(radius: 13, fill: Theme.panel)
        }
    }

    private var updateStatusText: String {
        switch updater.state {
        case .idle: return ""
        case .checking: return L.t("upd.checking")
        case .upToDate: return L.t("upd.up_to_date")
        case .available(let v): return L.t("upd.available", v)
        case .downloading: return L.t("upd.downloading")
        case .failed(let msg): return msg
        }
    }

    private func sizeChoices(_ values: [Double], current: Double, pick: @escaping (Double) -> Void) -> some View {
        let area = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1440, height: 900)
        let fits = InterfaceZoom.available(in: area, base: AppDelegate.baseSize)
        let isZoom = values == InterfaceZoom.levels
        return HStack(spacing: 2) {
            ForEach(values, id: \.self) { value in
                let active = abs(value - current) < 0.001
                let allowed = !isZoom || fits.contains(value)
                Button { pick(value) } label: {
                    Text(InterfaceZoom.label(value))
                        .font(.app(size: 11, weight: active ? .semibold : .medium))
                        .foregroundColor(active ? Theme.text : Theme.textSecondary)
                        .fixedSize()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(active ? Theme.selected : Color.clear))
                }
                .buttonStyle(.plain)
                .disabled(!allowed)
                .opacity(allowed ? 1 : 0.4)
                .help(allowed ? "" : L.t("look.sizeTooBig"))
            }
        }
        .padding(2)
        .background(Capsule().fill(Theme.sunken))
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(Theme.separator)
            .frame(height: 0.5)
            .padding(.leading, 54)
    }

    private func settingsRow<Control: View>(
        icon: String,
        iconBg: Color,
        iconFg: Color,
        title: String,
        subtitle: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            rowIcon(icon, bg: iconBg, fg: iconFg)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.app(size: 12.5, weight: .medium))
                    .foregroundColor(Theme.text)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.app(size: 11.5))
                        .foregroundColor(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 10)
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
    }
}

private struct SandToggle: View {
    @Binding var isOn: Bool

    var body: some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.9)) {
                isOn.toggle()
            }
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? Theme.accent : Theme.controlHover)
                    .frame(width: 38, height: 22)
                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .padding(2)
            }
        }
        .buttonStyle(.plain)
    }
}
