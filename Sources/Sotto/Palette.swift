import AppKit
import SwiftUI

/// Every colour in the app, in one place. To change the brand colour, change
/// `current`. Text colours must keep 4.5:1 on the surfaces they sit on.
struct Palette {
    typealias Pair = (dark: Int, light: Int)

    var text: Pair
    /// Supporting text.
    var soft: Pair
    /// The quietest text, like timestamps.
    var faint: Pair
    /// The brand colour. Only for the logo, your voice, the current selection
    /// and things that are done.
    var accent: Pair
    /// Main buttons and switches that are on, and the text on top of them.
    var brand: Pair
    var onBrand: Pair
    /// A selected tile.
    var chosen: Pair

    /// The window, then each surface on top of it.
    var window: Pair
    var sidebar: Pair
    var page: Pair
    var card: Pair
    var tile: Pair

    /// The pill looks the same in light and dark: its body and its bars, top to bottom.
    var pill: (top: Int, middle: Int, bottom: Int)
    var bars: (top: Int, middle: Int, bottom: Int)

    /// Platinum: black, white and silver. The only colour on screen comes from
    /// the icons of the apps you dictate into.
    static let current = Palette(
        text: (0xF5F5F6, 0x111113), soft: (0xA6A6AD, 0x5E5E66), faint: (0x96969E, 0x64646C),
        accent: (0xFFFFFF, 0x111113), brand: (0xFFFFFF, 0x111113), onBrand: (0x111113, 0xFFFFFF),
        chosen: (0x48484F, 0xD3D3D9),
        window: (0x0A0A0B, 0xE4E4E7), sidebar: (0x19191C, 0xE8E8EB), page: (0x121214, 0xF2F2F4),
        card: (0x1E1E21, 0xFFFFFF), tile: (0x2C2C30, 0xE6E6E9),
        pill: (0x3A3A3E, 0x121214, 0x050506), bars: (0xFFFFFF, 0xF5F5F6, 0xC9C9CF))
}

extension NSColor {
    convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(srgbRed: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension Color {
    private static func adaptive(dark: @escaping () -> NSColor, light: @escaping () -> NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark() : light()
        })
    }

    private static func role(_ path: KeyPath<Palette, Palette.Pair>, dark: CGFloat = 1, light: CGFloat = 1) -> Color {
        adaptive(dark: { NSColor(hex: Palette.current[keyPath: path].dark, alpha: dark) },
                 light: { NSColor(hex: Palette.current[keyPath: path].light, alpha: light) })
    }

    private static func ink(_ alpha: CGFloat) -> () -> NSColor {
        { NSColor(hex: Palette.current.text.light, alpha: alpha) }
    }

    static let text = role(\.text)
    static let soft = role(\.soft)
    static let faint = role(\.faint)
    static let accent = role(\.accent)
    static let brand = role(\.brand)
    static let onBrand = role(\.onBrand)
    static let chosen = role(\.chosen)

    /// Tint over the frosted window.
    static let wash = role(\.window, dark: 0.92, light: 0.90)
    /// Settings' sidebar: opaque, since a sheet has only the dimmed window
    /// behind it, and light enough to stand out from that.
    static let sidebar = role(\.sidebar)
    /// The inset panel pages sit on.
    static let sheet = role(\.page)
    /// Lists and choice tiles.
    static let card = role(\.card)
    /// Keys and quiet buttons, on a card or a page.
    static let tile = role(\.tile)

    /// Hairline in the sidebar.
    static let line = adaptive(dark: { NSColor(white: 1, alpha: 0.08) }, light: ink(0.10))
    /// The floor of a text field or picker.
    static let well = adaptive(dark: { NSColor(white: 1, alpha: 0.06) }, light: ink(0.07))
    /// Under cards in light mode, where white has little to stand out from.
    static let cardShadow = adaptive(dark: { .clear }, light: ink(0.07))

    /// For the pill, which doesn't follow light and dark.
    static func fixed(_ hex: Int) -> Color { Color(nsColor: NSColor(hex: hex)) }
}
