import AppKit
import SwiftUI

/// The floating pill at the bottom of the screen. Never takes focus.
@MainActor
final class PillController {
    private let panel: NSPanel
    private var visible = false
    private static let size = NSSize(width: 280, height: 90)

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

/// Pill experiments (branch experiment/pill-3d). Picked in Settings.
enum PillLook: String, CaseIterable, Identifiable {
    case flat, raised, glass
    var id: String { rawValue }
    var title: String {
        switch self {
        case .flat: return "Flat"
        case .raised: return "Raised"
        case .glass: return "Glass"
        }
    }
}

struct PillView: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.pillLook) private var lookRaw = PillLook.raised.rawValue

    private var look: PillLook { PillLook(rawValue: lookRaw) ?? .raised }

    var body: some View {
        ZStack {
            if app.phase != .idle {
                HStack(spacing: 10) { content }
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background { PillSurface(look: look) }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
        }
        .frame(width: 280, height: 90)
        .environment(\.colorScheme, .dark)
        .animation(.spring(duration: 0.28, bounce: 0.25), value: app.phase)
    }

    @ViewBuilder private var content: some View {
        switch app.phase {
        case .recording(let locked):
            Waveform(level: app.level, thinking: false, embossed: look != .flat)
            if locked {
                Icon("lock-keyhole-minimalistic", size: 13)
                    .foregroundStyle(Color.cream.opacity(0.6))
            }
        case .transcribing:
            Waveform(level: 0, thinking: true, embossed: look != .flat)
        case .message(let text):
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Color.cream)
                .lineLimit(1)
        case .idle:
            EmptyView()
        }
    }
}

/// The pill's body in each look.
private struct PillSurface: View {
    let look: PillLook

    var body: some View {
        switch look {
        case .flat:
            // No border at all: just ink and a soft shadow.
            Capsule()
                .fill(Color.ink)
                .shadow(color: .black.opacity(0.3), radius: 14, y: 6)

        case .raised:
            // Lit from above: lighter top, darker bottom, a light top edge and
            // a shaded bottom edge, sitting on a tight + a soft shadow.
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.21), Color.ink, Color(white: 0.04)],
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

        case .glass:
            // Dark frosted glass with a sheen across the top half.
            ZStack {
                Capsule().fill(.ultraThinMaterial)
                Capsule().fill(Color.ink.opacity(0.6))
                Capsule()
                    .fill(LinearGradient(colors: [.white.opacity(0.18), .white.opacity(0)],
                                         startPoint: .top, endPoint: .center))
                    .padding(.horizontal, 8)
                    .padding(.top, 1.5)
                    .padding(.bottom, 14)
            }
            .overlay {
                Capsule()
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.4), .white.opacity(0.06)],
                                                 startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            }
            .shadow(color: .black.opacity(0.35), radius: 2, y: 1.5)
            .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
        }
    }
}

/// The logo, alive: bars follow your voice, then ripple while Groq works.
private struct Waveform: View {
    let level: CGFloat
    let thinking: Bool
    var embossed = false

    private var ink: AnyShapeStyle {
        embossed
            ? AnyShapeStyle(LinearGradient(colors: [Color.cream, Color.cream.opacity(0.78)],
                                           startPoint: .top, endPoint: .bottom))
            : AnyShapeStyle(Color.cream)
    }

    var body: some View {
        TimelineView(.animation) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: 2.6) {
                ForEach(0..<SottoMark.bars.count, id: \.self) { i in
                    Capsule()
                        .fill(ink)
                        .frame(width: 3.5, height: height(i, t))
                }
                Circle()
                    .fill(ink)
                    .frame(width: 3.5, height: 3.5)
                    .opacity(thinking ? 0.4 + 0.6 * abs(sin(t * 3)) : 1)
                    .padding(.leading, 1.5)
            }
            .frame(height: 22)
            // Embossed: the bars sit slightly raised off the surface.
            .shadow(color: .black.opacity(embossed ? 0.55 : 0), radius: 0.6, y: 0.8)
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
