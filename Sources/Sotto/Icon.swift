import SwiftUI

/// An app icon by Sotto's own name, drawn with SF Symbols (outline, semibold, built into
/// macOS, no bundled files). Tinted by the foreground style.
struct Icon: View {
    let name: String
    var size: CGFloat = 18

    init(_ name: String, size: CGFloat = 18) {
        self.name = name
        self.size = size
    }

    var body: some View {
        Image(systemName: Self.symbols[name] ?? "questionmark")
            .font(.system(size: size * 0.82, weight: .semibold))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// Sotto's icon names → SF Symbols. Outline style throughout.
    static let symbols: [String: String] = [
        // Navigation
        "insights": "chart.bar",
        "book": "book.closed",
        "snippet": "scissors",
        "pen": "textformat",
        "microphone": "mic",
        "settings": "gearshape",
        "help": "questionmark.circle",
        "checklist": "checklist",
        "history": "clock",
        // Settings sections
        "laptop": "laptopcomputer",
        "privacy": "hand.raised",
        "info": "info.circle",
        // Writing styles
        "sparkles": "sparkles",
        "chat": "bubble.left",
        "mail": "envelope",
        "code": "chevron.left.forwardslash.chevron.right",
        "notes": "doc.text",
        // Providers
        "bolt": "bolt",
        "cloud": "cloud",
        "waveform": "waveform", "hare": "hare", "globe": "globe",
        // Actions
        "copy": "doc.on.doc",
        "check": "checkmark.circle",
        "search": "magnifyingglass",
        "close": "xmark",
        "trash": "trash",
        "undo": "arrow.uturn.backward",
        "external": "arrow.up.right.square",
    ]
}
