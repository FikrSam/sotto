import AppKit
import SwiftUI

// The pill's 3D language, for the rest of the app: surfaces are lit from
// above. Raised things get a light top edge, a shaded bottom edge, a tight
// contact shadow and a soft one. Fields are the opposite: sunken.

extension Color {
    fileprivate static func depth(dark: NSColor, light: NSColor) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
        })
    }

    /// Light catching the top edge.
    static let rim = depth(dark: NSColor(white: 1, alpha: 0.12), light: NSColor(white: 1, alpha: 1))
    /// Shade along the bottom edge.
    static let rimShade = depth(dark: NSColor(white: 0, alpha: 0.5), light: NSColor(red: 0.3, green: 0.24, blue: 0.16, alpha: 0.12))
    /// Soft glow across the top of a raised surface.
    static let sheen = depth(dark: NSColor(white: 1, alpha: 0.035), light: NSColor(white: 1, alpha: 0.55))
    /// Shadow colour: warm in light mode so it sits on cream.
    static let lift = depth(dark: NSColor(white: 0, alpha: 0.55), light: NSColor(red: 0.3, green: 0.22, blue: 0.12, alpha: 0.14))
    /// The floor of a sunken field.
    static let well = depth(dark: NSColor(white: 0, alpha: 0.28), light: NSColor(red: 0.3, green: 0.24, blue: 0.16, alpha: 0.07))
}

private struct Raised: ViewModifier {
    let radius: CGFloat
    let fill: Color
    let depth: CGFloat

    func body(content: Content) -> some View {
        content.background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
            shape
                .fill(fill)
                .overlay(shape.fill(LinearGradient(colors: [Color.sheen, .clear], startPoint: .top, endPoint: .bottom)))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.rim, Color.rim.opacity(0)],
                                                           startPoint: .top, endPoint: .center), lineWidth: 1))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.rimShade.opacity(0), Color.rimShade],
                                                           startPoint: .center, endPoint: .bottom), lineWidth: 1))
                .compositingGroup()
                .shadow(color: Color.lift, radius: max(0.5, 1 * depth), y: max(0.5, 1 * depth))
                .shadow(color: Color.lift.opacity(0.7), radius: 14 * depth, y: 7 * depth)
        }
    }
}

private struct Sunken: ViewModifier {
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.background {
            let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
            shape
                .fill(Color.well)
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.rimShade, Color.rimShade.opacity(0)],
                                                           startPoint: .top, endPoint: .center), lineWidth: 1))
                .overlay(shape.strokeBorder(LinearGradient(colors: [Color.rim.opacity(0), Color.rim.opacity(0.7)],
                                                           startPoint: .center, endPoint: .bottom), lineWidth: 1))
        }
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
