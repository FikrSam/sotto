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

struct PillView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ZStack {
            if app.phase != .idle {
                HStack(spacing: 10) { content }
                    .padding(.horizontal, 18)
                    .frame(height: 40)
                    .background { PillSurface() }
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
            Waveform(level: app.level, thinking: false)
            if !app.liveText.isEmpty { // only with "Show words while speaking" on
                Text(app.liveText)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.cream.opacity(0.85))
                    .lineLimit(1)
                    .truncationMode(.head)
                    .frame(maxWidth: 180, alignment: .trailing)
            }
            if locked {
                Image(systemName: "lock.fill") // SF Symbol, solid
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.cream.opacity(0.6))
            }
        case .transcribing:
            Waveform(level: 0, thinking: true)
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

/// The pill's body: raised, lit from above. A lighter top, a darker bottom,
/// a light top edge and a shaded bottom edge, on a tight + a soft shadow.
private struct PillSurface: View {
    var body: some View {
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
    }
}

/// The logo, alive: bars follow your voice, then ripple while Groq works.
private struct Waveform: View {
    let level: CGFloat
    let thinking: Bool

    /// Slightly embossed, to sit on the raised surface.
    private let ink = LinearGradient(colors: [Color.cream, Color.cream.opacity(0.78)],
                                     startPoint: .top, endPoint: .bottom)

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
