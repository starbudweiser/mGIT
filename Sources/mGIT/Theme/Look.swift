import AppKit
import CoreText
import SwiftUI

/// Réglages de lecture de Socle : « Police très lisible » (Atkinson Hyperlegible Next, licence OFL),
/// « Taille du texte » et « Taille de l'interface ».
enum Look {
    static let family = "Atkinson Hyperlegible Next"
    static let textSizes: [Double] = [1, 1.15, 1.3, 1.5]
    nonisolated(unsafe) static var legible = false
    nonisolated(unsafe) static var textScale: CGFloat = 1

    private static let registered: Bool = {
        guard let url = Bundle.main.url(forResource: "AtkinsonHyperlegibleNext", withExtension: "ttf", subdirectory: "fonts") else { return false }
        return CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }()

    /// Colonne latérale : 320 px, élargie quand les textes grandissent.
    static var sidebarWidth: CGFloat { (320 * max(1, textScale * 0.88)).rounded() }

    static func apply(legible on: Bool, textScale scale: Double) {
        legible = on && registered
        textScale = CGFloat(scale)
    }
}

extension Font {
    /// Toute police de l'appli passe ici. Le code garde la chasse fixe du système.
    static func app(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let s = size * Look.textScale
        if Look.legible && design != .monospaced { return .custom(Look.family, fixedSize: s).weight(weight) }
        return .system(size: s, weight: weight, design: design)
    }
}

extension View {
    /// Hauteur d'un élément qui porte du texte : elle grandit avec lui.
    func textHeight(_ height: CGFloat) -> some View { frame(height: (height * Look.textScale).rounded()) }
    func textFrame(width: CGFloat, height: CGFloat) -> some View {
        frame(width: (width * Look.textScale).rounded(), height: (height * Look.textScale).rounded())
    }
}

/// Contenu d'une fenêtre : à l'échelle choisie, redessiné quand police ou taille changent.
struct ZoomedRoot<Content: View>: View {
    @ObservedObject var state: AppState
    @ViewBuilder let content: () -> Content

    var body: some View {
        let zoom = (NSApp.delegate as? AppDelegate)?.effectiveZoom(for: nil) ?? 1
        ZoomedContent(zoom: zoom) {
            content()
                .font(.app(size: 13))
                .id("\(state.legibleFont)-\(state.textSize)-\(state.interfaceZoom)")
        }
    }
}
