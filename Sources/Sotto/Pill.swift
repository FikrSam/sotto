import AppKit
import SwiftUI

/// The floating pill at the bottom of the screen. Never takes focus.
@MainActor
final class PillController {
    private let panel: NSPanel
    private var visible = false
    private static let size = NSSize(width: 420, height: 90)

    init(state: AppState) {
        panel = NSPanel(contentRect: NSRect(origin: .zero, size: Self.size),
                        styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = NSHostingView(rootView: PillView().environmentObject(state))
    }

    func show() {
        guard !visible else { return }
        visible = true
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        if let frame = screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.midX - Self.size.width / 2, y: frame.minY + 12))
        }
        panel.orderFrontRegardless()
    }

    func hide() {
        guard visible else { return }
        visible = false
        // Let SwiftUI's exit transition play before removing the window.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            guard let self, !self.visible else { return }
            self.panel.orderOut(nil)
        }
    }
}

struct PillView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            if app.phase != .idle {
                HStack(spacing: 10) { content }
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .clipShape(Capsule()) // words never spill out as it closes
                    .background { PillSurface() }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .frame(width: 420, height: 90)
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.28, bounce: 0.25), value: app.phase)
        .animation(.smooth(duration: 0.45), value: app.liveText.isEmpty)
    }

    private static func icon(_ message: String) -> String {
        switch message {
        case "Cancelled": return "close"
        case "Didn't catch that": return "unheard"
        case "Allow the microphone", "Microphone unavailable": return "microphone"
        case _ where message.hasPrefix("Add your"): return "key"
        case "Download the speech model": return "download"
        default: return "problem"
        }
    }

    @ViewBuilder private var content: some View {
        switch app.phase {
        case .recording(let locked):
            Waveform(level: app.level, thinking: false)
            if !app.liveText.isEmpty { // only with "Live words" on
                LiveWords(text: app.liveText)
            }
            if locked {
                Image(systemName: "lock.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(Color.fixed(Palette.current.bars.middle))
                    .accessibilityLabel("Hands-free")
            }
        case .transcribing:
            Waveform(level: 0, thinking: true)
        case .message(let text):
            Icon(Self.icon(text), size: 17, weight: .bold).foregroundStyle(Color.fixed(Palette.current.bars.middle))
            if text != "Cancelled" { // the ✕ says it
                Text(text)
                    .font(.app(13, .medium))
                    .foregroundStyle(Color.fixed(Palette.current.text.dark))
                    .lineLimit(1)
            }
        case .idle:
            EmptyView()
        }
    }
}

/// Where each live word sits. The whole line has one length, and everything on
/// screen follows from it, so nothing can drift out of step. Apple's recogniser
/// rewrites words as it goes ("three" becomes "3:30"), so the line never shrinks
/// for a small correction: earlier words only ever glide left.
struct WordLine: Equatable {
    struct Word: Identifiable, Equatable {
        let id: Int // the same while a word only gains or loses letters
        let text: String
        let x: CGFloat
        let width: CGFloat
    }

    static let maxWidth: CGFloat = 240
    static let gap: CGFloat = 4
    /// Room left by a shorter correction that the next word will fill.
    private static let slack: CGFloat = 48

    private(set) var words: [Word] = []
    private(set) var length: CGFloat = 0
    private var nextID = 0

    /// What shows of the line, and how far it has slid left.
    var visible: CGFloat { min(length, Self.maxWidth) }
    var slide: CGFloat { max(0, length - Self.maxWidth) }
    /// Only words in view, or just out of it, need drawing.
    var drawn: ArraySlice<Word> { words[(words.firstIndex { $0.x + $0.width > slide - 120 } ?? words.endIndex)...] }

    mutating func update(_ text: String, measure: (String) -> CGFloat = WordLine.measure) {
        let next = text.split(whereSeparator: \.isWhitespace).map(String.init)
        var line = Array(zip(words, next).prefix { $0.text == $1 }.map(\.0))
        for text in next.dropFirst(line.count) {
            let old = line.count < words.count ? words[line.count] : nil
            let grown = old.map { $0.text.hasPrefix(text) || text.hasPrefix($0.text) } ?? false
            if !grown { nextID += 1 }
            line.append(Word(id: grown ? old!.id : nextID, text: text, x: line.last.map { $0.x + $0.width + Self.gap } ?? 0, width: measure(text)))
        }
        words = line
        let natural = line.last.map { $0.x + $0.width } ?? 0
        length = length - natural > Self.slack ? natural : max(length, natural)
    }

    static let font: NSFont = {
        guard AppFont.available else { return .systemFont(ofSize: 13, weight: .medium) }
        let medium = NSFontDescriptor(fontAttributes: [.family: AppFont.family, .traits: [NSFontDescriptor.TraitKey.weight: NSFont.Weight.medium]])
        return NSFont(descriptor: medium, size: 13) ?? .systemFont(ofSize: 13, weight: .medium)
    }()

    static func measure(_ word: String) -> CGFloat { ceil((word as NSString).size(withAttributes: [.font: font]).width) }
}

/// Your words as you say them. The pill opens up, each new word sharpens into
/// place, and the earlier ones glide left, soften, and fade out at the edge. A
/// corrected word fades out and the new one fades in, on the same spot.
struct LiveWords: View {
    let text: String
    @State private var line = WordLine()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .leading) {
            ForEach(line.drawn) { word in
                Text(word.text)
                    .contentTransition(.identity)
                    .fixedSize()
                    .opacity(word.id == line.words.last?.id ? 1 : 0.7)
                    .transition(.asymmetric(insertion: reduceMotion ? .opacity : .arrive,
                                            removal: .opacity.animation(.easeOut(duration: 0.12))))
                    .offset(x: word.x)
            }
        }
        .font(Font(WordLine.font as CTFont))
        .foregroundStyle(Color.fixed(Palette.current.text.dark))
        .modifier(Strip(length: line.length))
        .onChange(of: text, initial: true) {
            withAnimation(.smooth(duration: 0.45)) { line.update(text) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// Slides the words as one rigid piece. SwiftUI would animate each word on its
/// own, and they'd drift apart; here every frame places them all from one number.
private struct Strip: ViewModifier, Animatable {
    var length: CGFloat
    var animatableData: CGFloat {
        get { length }
        set { length = newValue }
    }

    func body(content: Content) -> some View {
        let slide = max(0, length - WordLine.maxWidth)
        content
            .geometryGroup()
            .offset(x: -slide)
            .frame(width: min(max(0, length), WordLine.maxWidth), height: 24, alignment: .leading)
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(1 - min(1, slide / 30)), .black], startPoint: .leading, endPoint: .trailing)
                        .frame(width: 44)
                    Color.black
                    LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                }
                .padding(.trailing, -16) // new words emerge from the pill's edge
            }
    }
}

private struct Arriving: ViewModifier {
    let away: Bool
    func body(content: Content) -> some View {
        content.opacity(away ? 0 : 1).blur(radius: away ? 4 : 0)
    }
}

private extension AnyTransition {
    /// Starts a beat late, once the line has made room.
    static let arrive = AnyTransition.modifier(active: Arriving(away: true), identity: Arriving(away: false))
        .animation(.easeOut(duration: 0.3).delay(0.08))
}

/// The pill's body: raised, lit from above. A lighter top, a darker
/// bottom, a light top edge and a shaded bottom edge, on a tight + a soft shadow.
private struct PillSurface: View {
    var body: some View {
        Capsule()
            .fill(LinearGradient(colors: [.fixed(Palette.current.pill.top), .fixed(Palette.current.pill.middle),
                                          .fixed(Palette.current.pill.bottom)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay {
                Capsule()
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .white.opacity(0)],
                                                 startPoint: .top, endPoint: .center), lineWidth: 1)
            }
            .overlay {
                Capsule()
                    .strokeBorder(LinearGradient(colors: [.black.opacity(0), .black.opacity(0.55)],
                                                 startPoint: .center, endPoint: .bottom), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.4), radius: 1.5, y: 1.5)
            .shadow(color: .black.opacity(0.3), radius: 16, y: 10)
    }
}

/// The logo, alive: bars follow your voice, then ripple while Groq works.
private struct Waveform: View {
    let level: CGFloat
    let thinking: Bool

    /// Slightly embossed, to sit on the raised surface.
    private let paint = LinearGradient(colors: [.fixed(Palette.current.bars.top), .fixed(Palette.current.bars.bottom)],
                                      startPoint: .top, endPoint: .bottom)

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.6) {
                ForEach(0..<SottoMark.bars.count, id: \.self) { i in
                    Capsule()
                        .fill(paint)
                        .frame(width: 3.5, height: height(i, t))
                }
                Circle()
                    .fill(paint)
                    .frame(width: 3.5, height: 3.5)
                    .opacity(thinking ? 0.4 + 0.6 * abs(sin(t * 3)) : 1)
                    .padding(.leading, 1.5)
            }
            .frame(height: 22)
            // The bars sit slightly raised off the surface.
            .shadow(color: .black.opacity(0.55), radius: 0.6, y: 0.8)
        }
    }

    private func height(_ i: Int, _ t: TimeInterval) -> CGFloat {
        let shape = SottoMark.bars[i].h / 76
        if thinking {
            let wave = 0.5 + 0.5 * sin(t * 6 - Double(i) * 0.9)
            return 3.5 + 12 * CGFloat(wave) * sqrt(shape)
        }
        let wobble = 0.85 + 0.15 * sin(t * 9 + Double(i) * 1.7)
        return max(3.5, 22 * shape * (0.15 + 0.85 * level) * CGFloat(wobble))
    }
}
