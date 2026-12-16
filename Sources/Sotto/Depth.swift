import AppKit
import SwiftUI

// Surfaces. Flat: plain fills, told apart by contrast alone.

extension Color {
    fileprivate static func depth(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Light catching the top edge.
    static let rim = depth(dark: NSColor(white: 1, alpha: 0.12), light: NSColor(white: 1, alpha: 1))
    /// Shade along the bottom edge.
    static let rimShade = depth(dark: NSColor(white: 0, alpha: 0.5), light: NSColor(red: 0.10, green: 0.13, blue: 0.20, alpha: 0.12))
    /// Soft glow across the top of a raised surface.
    static let sheen = depth(dark: NSColor(white: 1, alpha: 0.035), light: NSColor(white: 1, alpha: 0.55))
    /// Shadow colour: a cool slate in light mode.
    static let lift = depth(dark: NSColor(white: 0, alpha: 0.55), light: NSColor(red: 0.08, green: 0.11, blue: 0.18, alpha: 0.14))
    /// The floor of a sunken field.
    static let well = depth(dark: NSColor(white: 1, alpha: 0.06), light: NSColor(red: 0.10, green: 0.13, blue: 0.20, alpha: 0.07))
}

/// Flat surface: a plain fill. (Formerly raised with edges and shadows; the
/// app is flat now, so `depth` is accepted but unused.)
private struct Raised: ViewModifier {
    let radius: CGFloat
    let fill: Color
    let depth: CGFloat

    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: radius, style: .circular).fill(fill))
    }
}

/// Flat field: a slightly darker fill than what it sits on.
private struct Sunken: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.background(RoundedRectangle(cornerRadius: radius, style: .circular).fill(Color.well))
    }
}

extension View {
    /// A raised, lit-from-above surface. `depth` scales the shadows (1 = card).
    func lifted(_ radius: CGFloat = Radius.container, fill: Color = .card, depth: CGFloat = 1) -> some View {
        modifier(Raised(radius: radius, fill: fill, depth: depth))
    }

    /// A pressed-in surface, for text fields.
    func sunken(_ radius: CGFloat = Radius.inner) -> some View {
        modifier(Sunken(radius: radius))
    }
}
