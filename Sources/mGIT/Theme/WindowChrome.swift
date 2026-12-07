// Repris de Socle (swift/TitleBand.swift) : seule la place des boutons de fenêtre, la barre du haut de mGIT est la sienne.
import AppKit

@MainActor
enum WindowChrome {
    /// Hauteur de la barre du haut à 100 % d'interface ; elle suit les textes agrandis.
    static var barHeight: CGFloat { (52 * max(1, Look.textScale * 0.88)).rounded() }
    /// Taille de l'interface appliquée (1 : normale).
    static var scale: CGFloat = 1
    private static var shownHeight: CGFloat { barHeight * scale }

    static func apply(_ window: NSWindow) {
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        guard let container = window.standardWindowButton(.closeButton)?.superview?.superview else { return }
        container.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: container, queue: nil) { [weak window, weak container] _ in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let window, let container, abs(container.frame.height - shownHeight) > 0.5 { placeButtons(window) }
                }
            }
        }
    }

    /// macOS replace les boutons à chaque redimensionnement ou changement de focus : à rappeler après chacun.
    static func placeButtons(_ window: NSWindow) {
        guard !window.styleMask.contains(.fullScreen), let close = window.standardWindowButton(.closeButton),
              let container = close.superview?.superview else { return }
        container.frame = NSRect(x: 0, y: window.frame.height - shownHeight, width: window.frame.width, height: shownHeight)
        close.superview?.frame = container.bounds
        for (i, kind) in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].enumerated() {
            guard let button = window.standardWindowButton(kind) else { continue }
            button.setFrameOrigin(NSPoint(x: 20 + CGFloat(i) * 23, y: (shownHeight - button.frame.height) / 2))
        }
    }
}
