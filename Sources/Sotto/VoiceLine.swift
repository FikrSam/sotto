import SwiftUI

/// The line that carries the whole welcome: 61 bars that are a dot, then a
/// voice, then (up close) the logo. It never cuts. Every bar is on a spring, so whatever
/// the scene asks for, it gets there from where it was.
@MainActor
final class VoiceLine {
    enum Scene: Equatable {
        case dark, dot, line, swell
        /// Moves in on the end of the wave, where its last few bars are the logo.
        case zoom
        case mark
        /// Follows `level`, spreading out from the middle.
        case voice
        case thinking
        case progress(Double)
    }

    static let count = 61
    private static let middle = 30
    /// The last five bars are the logo, seen from up close.
    private static let logo = 56...60
    /// How far the camera moves in: bars 13 apart end up 40 apart, like the logo's.
    private static let closeUp = 40.0 / 13
    static let zoomTime = 1.4

    /// The camera, 0 (the whole wave) to 1 (its last five bars).
    private var camera = 0.0, cameraSpeed = 0.0, cameraFrom = 0.0
    /// Reduce Motion: the camera cuts instead of moving.
    var still = false

    /// x, y (centre), width, height, opacity.
    private typealias Values = SIMD8<Double>
    private var now = [Values](repeating: .zero, count: count)
    private var speed = [Values](repeating: .zero, count: count)
    private var last: Double?
    private var scene = Scene.dark
    private var sceneStart = 0.0
    /// Loudness, newest first; index is the distance from the middle.
    private var echo = [Double](repeating: 0, count: middle + 1)
    private var echoClock = 0.0
    private var pulse = 0.0

    var level = 0.0

    /// Sends one ripple outwards, like something was struck.
    func kick(_ strength: Double = 1) { pulse = strength }

    struct Bar { let rect: CGRect; let opacity: Double }

    /// Moves everything on to `time` and returns what to draw.
    func bars(at time: Double, in size: CGSize, scene next: Scene) -> [Bar] {
        if next != scene {
            if case .progress = next, case .progress = scene {} else { sceneStart = time; cameraFrom = camera }
            scene = next
        }
        let first = last == nil
        var left = first ? 0 : min(0.1, max(0, time - last!)) // a stall never makes it explode
        last = time
        if first { for i in 0..<Self.count { now[i] = target(i, time, size) } }
        while left > 0 {
            let dt = min(left, 1.0 / 120)
            left -= dt
            hear(dt)
            move(dt, time - left)
            // The logo's bars stretch a touch past their height and settle.
            let damping = scene == .mark ? Values(0.92, 0.92, 0.85, 0.62, 1, 1, 1, 1) : Values(repeating: 0.92)
            for i in 0..<Self.count {
                let k = stiffness(i)
                let pull = k * (target(i, time - left, size) - now[i])
                speed[i] += (pull - 2 * damping * k.squareRoot() * speed[i]) * dt
                now[i] += speed[i] * dt
                if !(now[i].sum() + speed[i].sum()).isFinite { // never let one bad number stick
                    now[i] = target(i, time, size)
                    speed[i] = .zero
                }
            }
        }
        // Through the camera: everything grows from the last bars, as they slide to the middle.
        let zoom = pow(Self.closeUp, camera)
        let end = focus(size), endOnScreen = end + (size.width / 2 - end) * camera
        return now.map { v in
            let w = max(0, v[2]) * zoom, h = max(0, v[3]) * zoom
            return Bar(rect: CGRect(x: endOnScreen + (v[0] - end) * zoom - w / 2, y: v[1] - h / 2, width: w, height: h),
                       opacity: min(1, max(0, v[4])))
        }
    }

    /// Where bar `i` stands before the camera.
    private func place(_ i: Int, _ size: CGSize) -> Double {
        size.width / 2 + Double(i - Self.middle) * min(13, (size.width - 160) / Double(Self.count))
    }

    private func focus(_ size: CGSize) -> Double { place(58, size) }

    private func move(_ dt: Double, _ t: Double) {
        if scene == .zoom, !still { // one long, even push
            let u = min(1, max(0, t - sceneStart) / Self.zoomTime)
            camera = cameraFrom + (1 - cameraFrom) * u * u * u * (u * (u * 6 - 15) + 10)
            cameraSpeed = 0
            return
        }
        let goal = scene == .mark || scene == .zoom ? 1.0 : 0
        if still { camera = goal; return }
        let k = goal == 1 ? 60.0 : 34
        cameraSpeed += (k * (goal - camera) - 2 * k.squareRoot() * cameraSpeed) * dt
        camera += cameraSpeed * dt
    }

    private func hear(_ dt: Double) {
        echoClock += dt
        while echoClock > 1.0 / 45 {
            echoClock -= 1.0 / 45
            echo.removeLast()
            echo.insert(min(1, level * 0.9 + pulse), at: 0)
            pulse *= 0.72
            if pulse < 0.01 { pulse = 0 }
        }
    }

    /// Heights are quick, places are slow, and the outer bars trail the middle.
    private func stiffness(_ i: Int) -> Values {
        let d = Double(abs(i - Self.middle)) / Double(Self.middle)
        switch scene {
        case .zoom: return Values(60, 70, 50, 260, 45, 1, 1, 1)
        case .mark: return Values(120, 90, 170, 190, 160, 1, 1, 1)
        default: return Values(60 * (1 - 0.45 * d), 70, 90, 420, 60, 1, 1, 1)
        }
    }

    private func target(_ i: Int, _ t: Double, _ size: CGSize) -> Values {
        let offset = Double(i - Self.middle)
        let d = abs(offset) / Double(Self.middle)
        let cx = size.width / 2
        let stage = size.height * 0.42 // the opening and the finish
        let floor = size.height * 0.80 // under each step
        let spread = place(i, size)
        let edge = 1 - 0.85 * d * d

        func at(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ a: Double) -> Values {
            Values(x, y, w, h, a, 0, 0, 0)
        }

        func wave(_ grow: Double) -> Double {
            let roll = 0.5 + 0.5 * sin(t * 5.2 - d * 7 + sin(t * 1.9 + offset * 0.35))
            let ripple = 0.75 + 0.25 * sin(t * 11 + offset * 1.7)
            return 230 * grow * pow(max(0, cos(d * .pi / 2)), 1.3) * roll * ripple
        }

        /// The logo at 2.5 times its drawn size, as it stands before the camera.
        func mark(_ height: Double, _ width: Double = 1) -> Values {
            let slot = i - Self.logo.lowerBound, dot = slot == SottoMark.bars.count
            let x = dot ? Double(SottoMark.dot.x) - 0.5 : Double(SottoMark.bars[slot].x) + 4.5
            let h = dot ? 10 : Double(SottoMark.bars[slot].h)
            let scale = 2.5 / Self.closeUp
            return at(focus(size) + x * scale, stage, 10 * scale * width, max(10 * width, h * height) * scale, 1)
        }

        switch scene {
        case .dark:
            return at(cx, stage, 5, 5, 0)
        case .dot:
            let breath = 0.75 + 0.25 * sin(t * 4)
            return at(cx, stage, 9, 9, i == Self.middle ? breath : 0)
        case .line:
            return at(spread, stage, 4, 4, edge)
        case .swell:
            // Catching up on a frame can ask for a moment before the scene began.
            let grow = pow(min(1, max(0, t - sceneStart) / 1.1), 1.6)
            return at(spread, stage, 4 + 1.5 * grow, 4 + wave(grow), edge)
        case .zoom:
            let u = min(1, max(0, t - sceneStart) / Self.zoomTime)
            if Self.logo.contains(i) { // the last syllable, one bar after another
                let said = min(1, max(0, (u - 0.22 - 0.07 * Double(i - Self.logo.lowerBound)) / 0.3))
                guard said > 0 else { return at(spread, stage, 4, 4, max(edge, u * 2)) }
                return mark(said * (0.62 + 0.16 * sin(t * 9 + offset * 1.7)), 0.55 + 0.3 * u)
            }
            // The rest trails off behind it, after a short pause.
            let pause = min(1, max(0, Double(54 - i) / 14))
            let fade = min(1, max(0, (u - 0.45) / 0.35))
            return at(spread, stage, 5.5 - 2 * u, 4 - u + wave(1 - 0.75 * u) * pause, edge * (1 - fade))
        case .mark:
            return Self.logo.contains(i) ? mark(1) : at(spread, stage, 3, 3, 0)
        case .voice:
            let idle = 2.5 * (1 + sin(t * 1.8 - d * 6)) * edge
            let loud = echo[abs(i - Self.middle)] * (0.8 + 0.2 * sin(t * 13 + offset * 1.9))
            return at(spread, floor, 4, 4 + idle + 130 * pow(max(0, loud), 1.25) * edge, edge * 0.95)
        case .thinking:
            return at(spread, floor, 4, 5 + 34 * edge * pow(0.5 + 0.5 * sin(t * 6 - d * 8), 2), edge)
        case .progress(let done):
            let filled = Double(i) / Double(Self.count - 1) <= done
            let ripple = filled ? 5 * (1 + sin(t * 3 - Double(i) * 0.3)) : 0
            return at(spread, floor, 4, (filled ? 9 : 4) + ripple, filled ? 0.95 : 0.25)
        }
    }
}

/// Draws the line, with a soft glow under it.
struct VoiceLineView: View {
    let line: VoiceLine
    let scene: VoiceLine.Scene
    let level: CGFloat

    var body: some View {
        TimelineView(.animation) { context in
            Canvas { canvas, size in
                line.level = Double(level)
                let bars = line.bars(at: context.date.timeIntervalSinceReferenceDate, in: size, scene: scene)
                    .filter { $0.opacity > 0.01 }
                // Touches every corner. Otherwise the layer is cropped to the bars, and
                // while they change shape the crop can trail the picture: they jump.
                canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white.opacity(0.002)))
                // Blurred as one picture, so close bars don't add up to a glare.
                var glow = canvas
                glow.opacity = 0.4
                glow.addFilter(.blur(radius: 18))
                glow.drawLayer { layer in
                    for bar in bars { layer.fill(Self.shape(bar.rect), with: .color(.white.opacity(bar.opacity))) }
                }
                for bar in bars {
                    let top = Color.white.opacity(bar.opacity), low = Color(white: 0.8).opacity(bar.opacity)
                    canvas.fill(Self.shape(bar.rect), with: .linearGradient(
                        Gradient(colors: [top, low]), startPoint: CGPoint(x: 0, y: bar.rect.minY),
                        endPoint: CGPoint(x: 0, y: bar.rect.maxY)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func shape(_ rect: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: min(rect.width, rect.height) / 2, style: .circular)
    }
}
