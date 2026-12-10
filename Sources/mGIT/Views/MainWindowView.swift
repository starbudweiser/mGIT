import SwiftUI
import mGITCore

struct MainWindowView: View {
    @ObservedObject var state: AppState

    var body: some View {
        ZStack {
            Theme.bg.ignoresSafeArea()

            VStack(spacing: 0) {
                TopBarView(state: state) {
                    SettingsWindowController.shared.show()
                }

                if let guardReq = state.pendingGuard {
                    agentGuardBanner(guardReq)
                        .padding(.bottom, 8)
                }

                if let err = state.errorBanner {
                    HStack {
                        Text(err)
                            .font(.app(size: 12, weight: .medium))
                            .foregroundColor(Theme.err)
                            .lineLimit(2)
                        Spacer()
                        Button("✕") { state.errorBanner = nil }
                            .buttonStyle(.plain)
                            .foregroundColor(Theme.err)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.errBg))
                    .padding(.bottom, 8)
                }

                if state.paneMode == .stats {
                    StatsView()
                } else if state.paneMode == .feedback {
                    FeedbackView()
                } else if state.currentRepo == nil {
                    EmptyWelcomeView(state: state)
                } else if state.paneMode == .map {
                    GraphMapView(state: state)
                } else {
                    HStack(spacing: 8) {
                        SidebarView(state: state)

                        switch state.paneMode {
                        case .changes:
                            DiffView(state: state)
                        case .history:
                            HistoryDetailView(state: state)
                        case .pullRequests:
                            PullRequestDetailView(state: state)
                        case .map:
                            GraphMapView(state: state)
                        case .stats, .feedback:
                            EmptyView()
                        }
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .ignoresSafeArea(.container, edges: .top)

            if state.showRepositoriesSheet {
                RepositoriesSheetView(state: state)
            }

            if let toast = state.infoToast {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.app(size: 12, weight: .medium))
                        .foregroundColor(Theme.text)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .matSurface(radius: 999, fill: Theme.float, floating: true)
                        .padding(.bottom, 18)
                }
                .allowsHitTesting(false)
            }
        }
        .frame(minWidth: 960, idealWidth: 1180, minHeight: 580, idealHeight: 740)
    }

    private func agentGuardBanner(_ req: PendingAgentGuard) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "exclamationmark.shield.fill")
                .foregroundColor(Theme.warn)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(L.t("mcp.guard.title")) (\(req.source))")
                    .font(.app(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text("\(req.action) — \(req.detail)")
                    .font(.app(size: 11.5, design: .monospaced))
                    .foregroundColor(Theme.textSecondary)
            }
            Spacer()
            SmallActionButton(title: L.t("mcp.guard.deny")) {
                state.pendingGuard = nil
                req.resume(false)
            }
            Button(L.t("mcp.guard.allow")) {
                state.pendingGuard = nil
                req.resume(true)
            }
            .buttonStyle(.plain)
            .font(.app(size: 12, weight: .semibold))
            .foregroundColor(Theme.onAccent)
            .padding(.horizontal, 12)
            .textHeight(28)
            .background(Capsule().fill(Theme.accent))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .matSurface(radius: 12, fill: Theme.float, floating: true)
    }
}
