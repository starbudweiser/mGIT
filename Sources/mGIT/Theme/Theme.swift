import AppKit
import SwiftUI

public enum AppThemeMode: String, CaseIterable, Identifiable {
    case dark
    case light
    case auto

    public var id: String { rawValue }
}

public enum Theme {
    // Palette Flat Mat · Pastel · Accent orange sable (Sombre commun + Clair sable)
    public static let bgNS = dynamic(dark: 0x131316, light: 0xECE3D0)
    public static let sunkenNS = dynamic(dark: 0x0C0C0E, light: 0xE6DCC4)
    public static let cardNS = dynamic(dark: 0x1C1C1F, light: 0xF7F1E3)
    public static let panelNS = dynamic(dark: 0x232327, light: 0xF7F1E3)
    public static let floatNS = dynamic(dark: 0x2C2C31, light: 0xFBF7EC)

    public static let controlNS = dynamicAlpha(dark: (1, 1, 1, 0.08), light: (0.882, 0.839, 0.741, 1.0))
    public static let controlHoverNS = dynamicAlpha(dark: (1, 1, 1, 0.13), light: (0.847, 0.796, 0.682, 1.0))
    public static let selectedNS = dynamicAlpha(dark: (1, 1, 1, 0.15), light: (0.859, 0.804, 0.682, 1.0))
    public static let separatorNS = dynamicAlpha(dark: (1, 1, 1, 0.09), light: (0.839, 0.788, 0.671, 1.0))
    public static let scrimNS = dynamicAlpha(dark: (0, 0, 0, 0.42), light: (0.169, 0.149, 0.098, 0.28))

    public static let textNS = dynamic(dark: 0xF5F5F7, light: 0x2B2619)
    public static let textSecondaryNS = dynamicAlpha(dark: (0.922, 0.922, 0.961, 0.62), light: (0.361, 0.325, 0.239, 1.0))
    public static let textTertiaryNS = dynamicAlpha(dark: (0.922, 0.922, 0.961, 0.36), light: (0.169, 0.149, 0.098, 0.45))

    public static let accentNS = dynamic(dark: 0xE8A872, light: 0xD6935C)
    public static let onAccentNS = dynamic(dark: 0x131316, light: 0x1C180E)
    public static let accentTextNS = dynamic(dark: 0xF0BB8C, light: 0x945420)
    public static let accentBgNS = dynamicAlpha(dark: (0.910, 0.659, 0.447, 0.16), light: (0.839, 0.576, 0.361, 0.20))
    public static let brandNS = dynamic(dark: 0xE8A872, light: 0xB8682E)

    public static let okNS = dynamic(dark: 0x86E3A8, light: 0x559670)
    public static let okBgNS = dynamicAlpha(dark: (0.525, 0.890, 0.659, 0.15), light: (0.333, 0.588, 0.439, 0.16))
    public static let okLineNS = dynamicAlpha(dark: (0.525, 0.890, 0.659, 0.10), light: (0.333, 0.588, 0.439, 0.11))

    public static let warnNS = dynamic(dark: 0xF5CC84, light: 0xA87936)
    public static let warnBgNS = dynamicAlpha(dark: (0.961, 0.800, 0.518, 0.16), light: (0.780, 0.584, 0.298, 0.18))

    public static let errNS = dynamic(dark: 0xF49797, light: 0xC46A6A)
    public static let errBgNS = dynamicAlpha(dark: (0.957, 0.592, 0.592, 0.15), light: (0.769, 0.416, 0.416, 0.16))
    public static let errLineNS = dynamicAlpha(dark: (0.957, 0.592, 0.592, 0.11), light: (0.769, 0.416, 0.416, 0.11))

    public static let lavNS = dynamic(dark: 0xB4A9F8, light: 0x7E74D4)
    public static let lavBgNS = dynamicAlpha(dark: (0.706, 0.663, 0.973, 0.16), light: (0.494, 0.455, 0.831, 0.16))

    // SwiftUI Colors
    public static var bg: Color { Color(nsColor: bgNS) }
    public static var sunken: Color { Color(nsColor: sunkenNS) }
    public static var card: Color { Color(nsColor: cardNS) }
    public static var panel: Color { Color(nsColor: panelNS) }
    public static var float: Color { Color(nsColor: floatNS) }
    public static var control: Color { Color(nsColor: controlNS) }
    public static var controlHover: Color { Color(nsColor: controlHoverNS) }
    public static var selected: Color { Color(nsColor: selectedNS) }
    public static var separator: Color { Color(nsColor: separatorNS) }
    public static var scrim: Color { Color(nsColor: scrimNS) }

    public static var text: Color { Color(nsColor: textNS) }
    public static var textSecondary: Color { Color(nsColor: textSecondaryNS) }
    public static var textTertiary: Color { Color(nsColor: textTertiaryNS) }

    public static var accent: Color { Color(nsColor: accentNS) }
    public static var onAccent: Color { Color(nsColor: onAccentNS) }
    public static var accentText: Color { Color(nsColor: accentTextNS) }
    public static var accentBg: Color { Color(nsColor: accentBgNS) }
    public static var brand: Color { Color(nsColor: brandNS) }

    public static var ok: Color { Color(nsColor: okNS) }
    public static var okBg: Color { Color(nsColor: okBgNS) }
    public static var okLine: Color { Color(nsColor: okLineNS) }
    public static var warn: Color { Color(nsColor: warnNS) }
    public static var warnBg: Color { Color(nsColor: warnBgNS) }
    public static var err: Color { Color(nsColor: errNS) }
    public static var errBg: Color { Color(nsColor: errBgNS) }
    public static var errLine: Color { Color(nsColor: errLineNS) }
    public static var lav: Color { Color(nsColor: lavNS) }
    public static var lavBg: Color { Color(nsColor: lavBgNS) }

    public static func applyAppearance(_ mode: AppThemeMode) {
        switch mode {
        case .dark:
            NSApp.appearance = NSAppearance(named: .darkAqua)
        case .light:
            NSApp.appearance = NSAppearance(named: .aqua)
        case .auto:
            NSApp.appearance = nil
        }
    }

    public static func brandedAppName(size: CGFloat = 15, weight: Font.Weight = .bold) -> Text {
        Text("m").foregroundColor(brand).font(.system(size: size, weight: weight))
            + Text("GIT").foregroundColor(text).font(.system(size: size, weight: weight))
    }

    private static func dynamic(dark: Int, light: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return hexColor(isDark ? dark : light)
        }
    }

    private static func dynamicAlpha(
        dark: (CGFloat, CGFloat, CGFloat, CGFloat),
        light: (CGFloat, CGFloat, CGFloat, CGFloat)
    ) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let c = isDark ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: c.3)
        }
    }

    private static func hexColor(_ hex: Int) -> NSColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0)
    }
}

public extension View {
    func matSurface(radius: CGFloat = 12, fill: Color = Theme.panel, floating: Bool = false) -> some View {
        self
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.separator, lineWidth: 0.5)
            )
            .shadow(color: floating ? Color.black.opacity(0.28) : .clear, radius: floating ? 18 : 0, y: floating ? 10 : 0)
    }
}

public extension NSWindow {
    func mgitCenterOnPointerScreen() {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        guard let visible = screen?.visibleFrame else {
            center()
            return
        }
        let x = visible.origin.x + (visible.width - frame.width) / 2
        let y = visible.origin.y + (visible.height - frame.height) / 2
        setFrameOrigin(NSPoint(x: round(x), y: round(y)))
    }

    func mgitCenterOnMainWindow() {
        if let parent = NSApp.windows.first(where: { $0.isVisible && $0 != self && $0.level == .normal }) {
            let pf = parent.frame
            let x = pf.origin.x + (pf.width - frame.width) / 2
            let y = pf.origin.y + (pf.height - frame.height) / 2
            setFrameOrigin(NSPoint(x: round(x), y: round(y)))
        } else {
            mgitCenterOnPointerScreen()
        }
    }
}
