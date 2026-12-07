import AppKit
import SwiftUI

@MainActor
final class AboutWindowController {
    static let shared = AboutWindowController()
    private var window: NSWindow?

    /// La fenêtre est reconstruite à la prochaine ouverture, à la nouvelle taille.
    func reset() {
        window?.close()
        window = nil
    }

    func show() {
        if let existing = window {
            existing.mgitCenterOnMainWindow()
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let hosting = NSHostingController(rootView: AboutView())
        let win = ZoomableWindow(
            contentRect: NSRect(x: 0, y: 0, width: 356, height: 420),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = L.t("menu.about")
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.backgroundColor = Theme.bgNS
        win.isReleasedWhenClosed = false
        win.standardWindowButton(.miniaturizeButton)?.isHidden = true
        win.standardWindowButton(.zoomButton)?.isHidden = true
        let size = hosting.sizeThatFits(in: NSSize(width: 356, height: 900))
        let zoom = WindowChrome.scale
        win.contentViewController = NSHostingController(rootView: ZoomedContent(zoom: zoom) { AboutView() })
        win.setContentSize(NSSize(width: (356 * zoom).rounded(), height: (size.height * zoom).rounded()))
        win.mgitCenterOnMainWindow()
        win.makeKeyAndOrderFront(nil)
        self.window = win
    }
}

struct AboutView: View {
    private var versionLine: String {
        L.t("about.version", Updater.shared.currentVersion, Updater.shared.buildNumber)
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(Theme.panel)
                .textHeight(30)
                .overlay(alignment: .bottom) {
                    Rectangle().fill(Theme.separator).frame(height: 0.5)
                }

            VStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(Theme.accent)
                    .frame(width: 84, height: 84)
                    .overlay(
                        Text("mG")
                            .font(.app(size: 32, weight: .heavy))
                            .foregroundColor(Theme.onAccent)
                    )

                VStack(spacing: 6) {
                    Theme.brandedAppName(size: 17, weight: .bold)
                    Text(versionLine)
                        .font(.app(size: 12))
                        .foregroundColor(Theme.textSecondary)
                }

                Text(L.t("app.tagline"))
                    .font(.app(size: 12))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)
                    .padding(.top, 6)

                Text("Starbudweiser & Gemini (Google)")
                    .font(.app(size: 12, weight: .bold))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)

                Text(L.t("about.license"))
                    .font(.app(size: 12))
                    .foregroundColor(Theme.text)
                    .multilineTextAlignment(.center)

                Text(L.t("about.disclaimer"))
                    .font(.app(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                Text(L.t("about.origin"))
                    .font(.app(size: 12))
                    .foregroundColor(Theme.textSecondary)
                    .multilineTextAlignment(.center)

                Link(L.t("about.support"), destination: URL(string: "https://github.com/sponsors/starbudweiser")!)
                    .font(.app(size: 12))
                    .underline()
                    .foregroundColor(Theme.text)
                    .padding(.top, 4)
            }
            .frame(width: 300)
            .padding(28)
        }
        .frame(width: 356)
        .background(Theme.bg)
    }
}
