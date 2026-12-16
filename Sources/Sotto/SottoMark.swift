import AppKit
import SwiftUI

/// The Sotto mark: four uneven waveform bars ending in a full stop.
enum SottoMark {
    static let bars: [(x: CGFloat, h: CGFloat)] = [(-38, 22), (-22, 50), (-6, 76), (10, 40)]
    static let barWidth: CGFloat = 10
    static let dot = (x: CGFloat(34), r: CGFloat(5))
    static let bounds = CGRect(x: -38, y: -38, width: 77, height: 76)

    static func path(in rect: CGRect) -> CGPath {
        let s = min(rect.width / bounds.width, rect.height / bounds.height)
        let ox = rect.midX - bounds.midX * s
        let oy = rect.midY - bounds.midY * s
        let p = CGMutablePath()
        let r = barWidth * s * 0.499
        for b in bars {
            p.addRoundedRect(in: CGRect(x: ox + b.x * s, y: oy - b.h / 2 * s, width: barWidth * s, height: b.h * s),
                             cornerWidth: r, cornerHeight: r)
        }
        p.addEllipse(in: CGRect(x: ox + (dot.x - dot.r) * s, y: oy - dot.r * s,
                                width: dot.r * 2 * s, height: dot.r * 2 * s))
        return p
    }

    /// Template image for the menu bar (tinted by the system).
    static func menuBarImage() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 16), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(cgPath: path(in: rect.insetBy(dx: 0.5, dy: 0.5))).fill()
            return true
        }
        image.isTemplate = true
        return image
    }
}

struct SottoMarkShape: Shape {
    func path(in rect: CGRect) -> Path { Path(SottoMark.path(in: rect)) }
}

extension Color {
    /// The logo's two colours: cool ink and cool white.
    static let ink = Color(red: 0x11 / 255, green: 0x13 / 255, blue: 0x17 / 255)
    static let paper = Color(red: 0xF1 / 255, green: 0xF3 / 255, blue: 0xF6 / 255)
}
