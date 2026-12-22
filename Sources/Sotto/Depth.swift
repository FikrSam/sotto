import AppKit
import SwiftUI

// Surfaces. Flat fills told apart by tone, never by outlines.

extension View {
    /// A surface: a plain fill, never outlined. In light mode a card also
    /// casts a faint shadow, since white has little to stand out from.
    func lifted(_ radius: CGFloat = Radius.container, fill: Color = .card, shadow: Color = .cardShadow) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .fill(fill)
                .shadow(color: shadow, radius: 5, y: 2)
        }
    }

    /// A choice in a grid. The chosen one takes the brand tint.
    func choice(selected: Bool, fill: Color) -> some View {
        lifted(fill: selected ? .chosen : fill)
            .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// A pressed-in surface, for text fields.
    func sunken(_ radius: CGFloat = Radius.inner) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .circular).fill(Color.well))
    }
}
