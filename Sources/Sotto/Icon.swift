import SwiftUI

/// An app icon by Sotto's own name, drawn with SF Symbols (outline, medium weight to match
/// the typeface, built into macOS). `filled` marks the current page. Tinted by the foreground style.
struct Icon: View {
    let name: String
    var size: CGFloat = 18

    var filled = false
    var weight = Font.Weight.medium

    init(_ name: String, size: CGFloat = 18, filled: Bool = false, weight: Font.Weight = .medium) {
        self.name = name
        self.size = size
        self.filled = filled
        self.weight = weight
    }

    var body: some View {
        Image(systemName: Self.symbols[name] ?? "questionmark")
            .font(.system(size: size * 0.82, weight: weight))
            .symbolVariant(filled ? .fill : .none)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }

    /// Sotto's icon names → SF Symbols. One picture per idea, never reused.
    static let symbols: [String: String] = [
        // Pages
        "home": "house",
        "insights": "chart.bar",
        "dictionary": "character.book.closed",
        "snippets": "text.append",
        "style": "paintbrush.pointed",
        "settings": "gearshape",
        "help": "questionmark.circle",
        "setup": "checklist",
        "sidebar": "sidebar.left",
        // Settings
        "laptop": "laptopcomputer",
        "microphone": "mic",
        "privacy": "hand.raised",
        "info": "info.circle",
        "appearance": "circle.lefthalf.filled",
        "light": "sun.max",
        "dark": "moon",
        "keyboard": "keyboard",
        "handsfree": "hand.tap",
        "languages": "globe",
        "sound": "speaker.wave.2",
        "muted": "speaker.slash",
        "power": "power",
        "command": "quote.bubble",
        "instant": "bolt.badge.clock",
        "captions": "captions.bubble",
        "history": "clock.arrow.circlepath",
        // Numbers
        "words": "text.alignleft",
        "speed": "gauge.with.needle",
        "saved": "hourglass",
        "streak": "flame",
        // Writing styles
        "clean": "wand.and.stars",
        "chat": "bubble.left",
        "mail": "envelope",
        "code": "chevron.left.forwardslash.chevron.right",
        "notes": "doc.text",
        // Speech engines
        "apple": "apple.logo",
        "bird": "bird",
        "globe": "globe",
        "bolt": "bolt",
        "sparkle": "sparkle",
        "cloud": "cloud",
        "waveform": "waveform",
        "key": "key",
        // First entries
        "person": "person",
        "building": "building.2",
        "correct": "character.cursor.ibeam",
        "place": "mappin.and.ellipse",
        "signature": "signature",
        // Actions
        "add": "plus",
        "copy": "doc.on.doc",
        "check": "checkmark.circle",
        "tick": "checkmark",
        "search": "magnifyingglass",
        "close": "xmark",
        "trash": "trash",
        "undo": "arrow.uturn.backward",
        "reset": "arrow.counterclockwise",
        "download": "arrow.down.circle",
        "export": "square.and.arrow.up",
        "external": "arrow.up.right",
        "becomes": "arrow.right",
        "more": "chevron.down",
        "back": "chevron.left",
        "play": "play.circle",
        // The pill
        "unheard": "waveform.slash",
        "problem": "exclamationmark.circle",
    ]
}

/// A button that is only an icon. Its name shows on hover and is read by VoiceOver.
struct IconButton: View {
    enum Kind { case plain, quiet, main }

    let icon: String
    let label: String
    var kind = Kind.plain
    var size: CGFloat = 15
    let action: () -> Void
    @State private var hover = false
    @Environment(\.isEnabled) private var isEnabled

    init(_ icon: String, _ label: String, kind: Kind = .plain, size: CGFloat = 15, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.kind = kind
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Icon(icon, size: size)
                .foregroundStyle(kind == .main ? Color.onBrand : (hover ? Color.text : Color.soft))
                .frame(width: 30, height: 30)
                .background {
                    let shape = RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                    switch kind {
                    case .plain: shape.fill(Color.soft.opacity(hover ? 0.12 : 0))
                    case .quiet: shape.fill(Color.tile)
                    case .main: shape.fill(Color.brand)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.4)
        .onHover { hover = $0 }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Search that stays an icon until you need it.
struct SearchControl: View {
    @Binding var query: String
    @State private var open = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            if open {
                TextField("Search", text: $query)
                    .textFieldStyle(.plain)
                    .font(.app(13))
                    .focused($focused)
                    .padding(.horizontal, 10)
                    .frame(width: 200, height: 30)
                    .sunken()
                    .onExitCommand(perform: toggle)
            }
            IconButton(open ? "close" : "search", open ? "Close search" : "Search", action: toggle)
        }
    }

    private func toggle() {
        open.toggle()
        if open { focused = true } else { query = "" }
    }
}
