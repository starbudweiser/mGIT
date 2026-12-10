import SwiftUI
import mGITCore

struct TopBarView: View {
    @ObservedObject var state: AppState
    let openSettings: () -> Void

    private var syncLabel: String {
        if state.status.upstream == nil { return L.t("topbar.publish") }
        if state.status.behind > 0 && state.status.ahead == 0 { return L.t("topbar.pull") }
        if state.status.ahead > 0 { return L.t("topbar.push") }
        return L.t("topbar.fetch")
    }

    private var isFullWidthMode: Bool {
        state.paneMode == .stats || state.paneMode == .feedback || (state.currentRepo != nil && state.paneMode == .map)
    }

    var body: some View {
        HStack(spacing: 8) {
            // Colonne gauche dynamique : 320 px avec panneau latéral, compacte (148 px) en vue Carte pleine largeur
            HStack(spacing: 0) {
                Spacer().frame(width: 76)
                Theme.brandedAppName(size: 15, weight: .bold)
                Spacer()
            }
            .frame(width: isFullWidthMode ? 148 * max(1, Look.textScale * 0.88) : Look.sidebarWidth, height: WindowChrome.barHeight)
            .animation(.spring(response: 0.32, dampingFraction: 0.9), value: isFullWidthMode)

            // Colonne droite : pastilles alignées sur le bord gauche de la zone principale
            HStack(spacing: 10) {
                Button {
                    state.showRepositoriesSheet.toggle()
                } label: {
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(Theme.accent)
                            .textFrame(width: 22, height: 22)
                            .overlay(
                                Text(state.currentRepo?.monogram ?? "mG")
                                    .font(.app(size: 10.5, weight: .bold))
                                    .foregroundColor(Theme.onAccent)
                            )
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L.t("topbar.repo"))
                                .fixedSize()
                                .font(.app(size: 10.5, weight: .medium))
                                .foregroundColor(Theme.textSecondary)
                            HStack(spacing: 4) {
                                Text(state.currentRepo?.name ?? L.t("topbar.no_repo"))
                                    .font(.app(size: 12.5, weight: .semibold))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                                Image(systemName: "chevron.down")
                                    .font(.app(size: 9, weight: .semibold))
                                    .foregroundColor(Theme.textSecondary)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .textHeight(36)
                    .background(Capsule().fill(state.showRepositoriesSheet ? Theme.selected : Theme.panel))
                    .overlay(Capsule().strokeBorder(Theme.separator, lineWidth: 0.5))
                }
                .buttonStyle(.plain)

                if state.currentRepo != nil {
                    Button {
                        state.showBranchesPopover.toggle()
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(L.t("topbar.branch"))
                                .fixedSize()
                                .font(.app(size: 10.5, weight: .medium))
                                .foregroundColor(Theme.textSecondary)
                            HStack(spacing: 4) {
                                Text(state.status.branch)
                                    .font(.app(size: 12.5, weight: .semibold, design: .monospaced))
                                    .foregroundColor(Theme.text)
                                    .lineLimit(1)
                                Image(systemName: state.showBranchesPopover ? "chevron.up" : "chevron.down")
                                    .font(.app(size: 9, weight: .semibold))
                                    .foregroundColor(Theme.textSecondary)
                            }
                        }
                        .padding(.horizontal, 12)
                        .textHeight(36)
                        .background(Capsule().fill(state.showBranchesPopover ? Theme.selected : Theme.panel))
                        .overlay(Capsule().strokeBorder(Theme.separator, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .popover(isPresented: $state.showBranchesPopover, arrowEdge: .bottom) {
                        BranchesPopoverView(state: state)
                    }
                }

                Spacer()

                if state.currentRepo != nil {
                    Button {
                        Task { await state.syncRemote() }
                    } label: {
                        HStack(spacing: 8) {
                            if state.isBusy {
                                ProgressView().controlSize(.small)
                            }
                            Text(syncLabel)
                                .font(.app(size: 12.5, weight: .semibold))
                            if state.status.upstream != nil {
                                Text("↑ \(state.status.ahead) · ↓ \(state.status.behind)")
                                    .font(.app(size: 11, weight: .semibold).monospacedDigit())
                                    .opacity(0.82)
                            }
                        }
                        .foregroundColor(Theme.onAccent)
                        .padding(.horizontal, 14)
                        .textHeight(36)
                        .background(Capsule().fill(Theme.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isBusy)
                }

                HStack(spacing: 6) {
                    CircleIconButton(
                        systemName: "point.3.connected.trianglepath.dotted",
                        tooltip: L.t("topbar.map"),
                        isActive: state.paneMode == .map && state.currentRepo != nil
                    ) {
                        guard state.currentRepo != nil else {
                            state.showRepositoriesSheet = true
                            return
                        }
                        if state.paneMode == .map {
                            state.paneMode = .changes
                        } else {
                            state.paneMode = .map
                            Task {
                                await state.refreshAll()
                                if let first = state.selectedGraphNode ?? state.commitGraph.nodes.first {
                                    await state.loadGraphNodeDiff(for: first)
                                }
                            }
                        }
                    }

                    CircleIconButton(
                        title: "PR",
                        tooltip: L.t("topbar.prs"),
                        isActive: state.paneMode == .pullRequests && state.currentRepo != nil
                    ) {
                        guard state.currentRepo != nil else {
                            state.showRepositoriesSheet = true
                            return
                        }
                        if state.paneMode == .pullRequests {
                            state.paneMode = .changes
                        } else {
                            state.paneMode = .pullRequests
                            Task { await state.loadPullRequests() }
                        }
                    }

                    CircleIconButton(
                        systemName: "chart.bar.fill",
                        tooltip: L.t("topbar.stats"),
                        isActive: state.paneMode == .stats
                    ) {
                        if state.paneMode == .stats {
                            state.paneMode = .changes
                        } else {
                            StatsStore.shared.selected = nil
                            state.paneMode = .stats
                        }
                    }

                    CircleIconButton(
                        systemName: "bubble.left.fill",
                        tooltip: L.t("topbar.feedback"),
                        isActive: state.paneMode == .feedback
                    ) {
                        state.paneMode = state.paneMode == .feedback ? .changes : .feedback
                    }

                    CircleIconButton(
                        title: ">_",
                        tooltip: L.t("topbar.terminal"),
                        isActive: false
                    ) {
                        state.openInTerminal()
                    }

                    CircleIconButton(
                        systemName: "slider.horizontal.3",
                        tooltip: L.t("topbar.settings"),
                        isActive: false,
                        action: openSettings
                    )
                }
                .padding(.trailing, 10)
            }
            .frame(height: WindowChrome.barHeight)
        }
    }
}

private struct CircleIconButton: View {
    var title: String? = nil
    var systemName: String? = nil
    let tooltip: String
    let isActive: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if let systemName {
                    Image(systemName: systemName)
                        .font(.app(size: 13.5, weight: .medium))
                } else if let title {
                    Text(title)
                        .font(.app(size: 11.5, weight: .semibold, design: .monospaced))
                }
            }
            .foregroundColor(isActive ? Theme.accentText : Theme.textSecondary)
            .frame(width: 34, height: 34)
            .background(Circle().fill(isActive ? Theme.accentBg : Theme.panel))
            .overlay(Circle().strokeBorder(isActive ? Color.clear : Theme.separator, lineWidth: 0.5))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(tooltip)
    }
}
