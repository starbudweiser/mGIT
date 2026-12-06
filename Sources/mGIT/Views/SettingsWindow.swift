import AppKit
import SwiftUI
import mGITCore

@MainActor
final class SettingsWindowController {
    static let shared = SettingsWindowController()
    private var window: NSWindow?

    func show() {
        if let existing = window {
            existing.mgitCenterOnMainWindow()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: SettingsView(state: AppState.shared, updater: Updater.shared))
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 620, height: 520),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L.t("settings.title")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.backgroundColor = Theme.bgNS
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        win.contentViewController = hosting
        win.mgitCenterOnMainWindow()
        win.makeKeyAndOrderFront(nil)
        self.window = win
    }
}

struct SettingsView: View {
    @ObservedObject var state: AppState
    @ObservedObject var updater: Updater
    @State private var selectedTab = 2 // CLI & MCP mis en avant à l'ouverture
    @State private var copiedConfig = false
    @State private var showLogs = false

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

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'onglets 78 px (Flat Mat)
            HStack(spacing: 4) {
                Spacer().frame(width: 70)
                settingsTab(icon: "gearshape", title: L.t("settings.tab.general"), idx: 0)
                settingsTab(icon: "point.topleft.down.to.point.bottomright.curvepath", title: L.t("settings.tab.git"), idx: 1)
                settingsTab(icon: "bolt.horizontal", title: L.t("settings.tab.mcp"), idx: 2)
                settingsTab(icon: "arrow.triangle.2.circlepath", title: L.t("settings.tab.updates"), idx: 3)
                Spacer()
            }
            .frame(height: 78)
            .overlay(alignment: .bottom) { Rectangle().fill(Theme.separator).frame(height: 0.5) }

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    switch selectedTab {
                    case 0: generalTab
                    case 1: gitTab
                    case 2: mcpTab
                    default: updatesTab
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 620, height: 520)
        .background(Theme.bg)
    }

    private func settingsTab(icon: String, title: String, idx: Int) -> some View {
        Button { selectedTab = idx } label: {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(title)
                    .font(.system(size: 11, weight: selectedTab == idx ? .semibold : .medium))
            }
            .foregroundColor(selectedTab == idx ? Theme.text : Theme.textSecondary)
            .frame(width: 88, height: 52)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selectedTab == idx ? Theme.selected : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("settings.tab.general"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)

            VStack(spacing: 0) {
                settingsRow(title: L.t("settings.theme")) {
                    HStack(spacing: 2) {
                        themeChoice(L.t("settings.theme.light"), mode: .light)
                        themeChoice(L.t("settings.theme.dark"), mode: .dark)
                        themeChoice(L.t("settings.theme.auto"), mode: .auto)
                    }
                    .padding(2)
                    .background(Capsule().fill(Theme.control))
                }
                Divider().background(Theme.separator)
                settingsRow(title: L.t("settings.language")) {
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
                Divider().background(Theme.separator)
                settingsRow(title: L.t("settings.editor")) {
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
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.control))
        }
    }

    private func themeChoice(_ title: String, mode: AppThemeMode) -> some View {
        Button { state.themeMode = mode } label: {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(state.themeMode == mode ? Theme.text : Theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(state.themeMode == mode ? Theme.selected : Color.clear))
        }
        .buttonStyle(.plain)
    }

    private var gitTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("settings.git.identity"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)

            VStack(spacing: 0) {
                settingsRow(title: L.t("settings.git.name")) {
                    Text(state.gitUserName.isEmpty ? "—" : state.gitUserName)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }
                Divider().background(Theme.separator)
                settingsRow(title: L.t("settings.git.email")) {
                    Text(state.gitUserEmail.isEmpty ? "—" : state.gitUserEmail)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundColor(Theme.textSecondary)
                }
                Divider().background(Theme.separator)
                settingsRow(title: L.t("settings.git.gh")) {
                    Text(state.ghStatusText)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(Theme.ok)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Theme.okBg))
                }
            }
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.control))
        }
    }

    private var mcpTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("mcp.cli_section"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.horizontal, 8)

                VStack(spacing: 0) {
                    settingsRow(
                        title: L.t("mcp.cli_cmd"),
                        subtitle: AppPaths.cliBinaryPath
                    ) {
                        SmallActionButton(title: L.t("mcp.cli_install")) {
                            _ = state.installCLISymlink()
                        }
                    }
                }
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.control))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L.t("mcp.server_section"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.horizontal, 8)

                VStack(spacing: 0) {
                    settingsRow(
                        title: L.t("mcp.enable"),
                        subtitle: AppPaths.socketPath
                    ) {
                        Toggle("", isOn: $state.mcpEnabled).labelsHidden().toggleStyle(.switch)
                    }
                    Divider().background(Theme.separator)
                    settingsRow(
                        title: L.t("mcp.confirm_destructive"),
                        subtitle: L.t("mcp.confirm_sub")
                    ) {
                        Toggle("", isOn: $state.mcpConfirmDestructive).labelsHidden().toggleStyle(.switch)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.control))
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L.t("mcp.config_title"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.textSecondary)
                    .padding(.horizontal, 8)

                Text(mcpConfigSnippet)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundColor(Theme.text)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.sunken))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.separator, lineWidth: 0.5))

                HStack {
                    SmallActionButton(title: L.t("mcp.logs", state.mcpLogs.count)) {
                        showLogs.toggle()
                    }
                    Spacer()
                    Button(copiedConfig ? L.t("mcp.copied") : L.t("mcp.copy_config")) {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(mcpConfigSnippet, forType: .string)
                        copiedConfig = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { copiedConfig = false }
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.onAccent)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Capsule().fill(Theme.accent))
                }

                if showLogs {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(state.mcpLogs.prefix(12)) { entry in
                            HStack {
                                Text("[\(entry.source)] \(entry.method)")
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(entry.succeeded ? Theme.ok : Theme.err)
                                Text(entry.summary)
                                    .font(.system(size: 11))
                                    .foregroundColor(Theme.textSecondary)
                                    .lineLimit(1)
                                Spacer()
                            }
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.sunken))
                }
            }
        }
    }

    private var updatesTab: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(L.t("upd.section"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Theme.textSecondary)
                .padding(.horizontal, 8)

            VStack(spacing: 0) {
                settingsRow(title: L.t("upd.auto")) {
                    Toggle("", isOn: $updater.autoUpdate).labelsHidden().toggleStyle(.switch)
                }
                Divider().background(Theme.separator)
                settingsRow(
                    title: "\(L.t("upd.current")) : \(updater.currentVersion) (\(updater.buildNumber))",
                    subtitle: updateStatusText
                ) {
                    if case .available = updater.state {
                        Button(L.t("upd.install")) {
                            Task { await updater.install() }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .frame(height: 28)
                        .background(Capsule().fill(Theme.accent))
                    } else {
                        SmallActionButton(title: L.t("upd.check")) {
                            Task { await updater.check() }
                        }
                    }
                }
            }
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Theme.control))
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

    private func settingsRow<Control: View>(
        title: String,
        subtitle: String? = nil,
        @ViewBuilder control: () -> Control
    ) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.text)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.system(size: 11.5))
                        .foregroundColor(Theme.textSecondary)
                        .lineLimit(2)
                }
            }
            Spacer()
            control()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}
