import AppKit
import Combine
import SwiftUI

/// The first few minutes with Sotto: an opening, a handful of steps, and your
/// first real dictation. It has its own window and stays dark in either theme.
@MainActor
final class Welcome: NSObject, ObservableObject, NSWindowDelegate {
    static let shared = Welcome()

    enum Step: Int, CaseIterable {
        case opening, languages, engine, microphone, access, key, dictation, ready
    }

    @Published private(set) var step = Step.opening
    /// The line's part in the opening and the finish.
    @Published private(set) var scene = VoiceLine.Scene.dark
    /// The logo has landed: show the words under it.
    @Published private(set) var landed = false
    @Published private(set) var heardYou = false
    @Published private(set) var pressedKey = false
    @Published private(set) var result: Result?
    let line = VoiceLine()

    struct Result: Equatable { let raw: String; let text: String }

    private var window: NSWindow?
    private var script: Task<Void, Never>?
    private var watching = Set<AnyCancellable>()
    private var app: AppState { .shared }

    // MARK: Window

    var isOpen: Bool { window != nil }

    func show(replay: Bool = false) {
        if isOpen { return bringForward() }
        // Right ⌥ needs no trip to Keyboard settings; fn does. Only for new
        // people: a key that was already chosen is left alone.
        if !replay, app.shortcut == .fn, !app.fnReady { app.setShortcut(Shortcut(mods: [.rightOption])) }

        let host = NSHostingController(rootView: WelcomeView(welcome: self).environmentObject(app))
        host.sizingOptions = []
        let w = NSWindow(contentViewController: host)
        w.title = "Welcome to Sotto"
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.collectionBehavior = .moveToActiveSpace // opens where you are
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(hex: 0x0A0A0B)
        w.standardWindowButton(.miniaturizeButton)?.isHidden = true
        w.standardWindowButton(.zoomButton)?.isHidden = true
        w.setContentSize(NSSize(width: 1080, height: 720))
        w.center()
        w.delegate = self
        window = w

        _ = AppFont.available // a tenth of a second the first time, so not mid-animation
        app.rehearse(.key) // the talk key does nothing until its own step
        watch()
        w.alphaValue = 0
        bringForward()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.5; w.animator().alphaValue = 1 }
        go(.opening)
    }

    func bringForward() {
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func windowWillClose(_ notification: Notification) {
        cleanUp()
        if !MainWindowController.shared.isOpen { NSApp.setActivationPolicy(.accessory) }
    }

    private func cleanUp() {
        script?.cancel()
        watching.removeAll()
        app.rehearse(nil)
        app.listen(false)
        Sounds.hush()
        window = nil
    }

    /// Fades into the app, on Home, where the first dictation is waiting.
    func finish() {
        guard let w = window else { return }
        UserDefaults.standard.set(true, forKey: Prefs.welcomed)
        cleanUp()
        WindowModel.shared.page = app.isReady ? .home : .setup
        MainWindowController.shared.show()
        w.level = .floating // stays on top while it fades
        NSAnimationContext.runAnimationGroup { $0.duration = 0.6; w.animator().alphaValue = 0 } completionHandler: {
            MainActor.assumeIsolated { w.delegate = nil; w.close() }
        }
    }

    // MARK: Steps

    func next() { go(Step(rawValue: step.rawValue + 1) ?? .ready) }
    func back() { go(Step(rawValue: max(Step.languages.rawValue, step.rawValue - 1)) ?? .languages) }

    private func go(_ new: Step) {
        script?.cancel()
        app.listen(new == .microphone)
        app.rehearse(.key)
        withAnimation(.smooth(duration: 0.5)) {
            step = new
            landed = false
        }
        switch new {
        case .opening: play([(0.6, .dot), (1.1, .line), (0.5, .swell), (1.2, .zoom)], sound: .wake)
        case .languages:
            Sounds.hush()
            line.kick(0.5)
        case .microphone: heardYou = false
        case .key: pressedKey = false
        case .dictation:
            result = nil
            app.rehearse(.dictation { [weak self] raw, text in self?.dictated(raw, text) })
        case .ready: play([(0, .swell), (0.8, .zoom)], sound: .success)
        case .engine, .access: break
        }
    }

    /// Plays scenes one after another, ending on the logo. The opening's times
    /// match the music: the hum starts with the dot, the chord is the logo.
    private func play(_ scenes: [(wait: Double, scene: VoiceLine.Scene)], sound: Sounds) {
        let calm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        line.still = calm
        script = Task {
            // Each wait counts from the last moment due, not the last wake-up, so
            // small delays don't add up and the logo lands with the music.
            var due = ContinuousClock.now
            func wait(_ seconds: Double) async {
                due += .seconds(seconds)
                try? await Task.sleep(until: due, tolerance: .zero, clock: .continuous)
            }
            for (i, next) in (calm ? [] : scenes).enumerated() {
                await wait(next.wait)
                if Task.isCancelled { return }
                if i == 0 { Sounds.play(sound) }
                scene = next.scene
            }
            if !calm { await wait(VoiceLine.zoomTime) }
            if Task.isCancelled { return }
            scene = .mark
            // The words wait until the logo is still: building them takes a moment.
            if !calm { await wait(0.5) }
            if !Task.isCancelled { landed = true }
        }
    }

    func skipOpening() {
        guard step == .opening, !landed else { return }
        script?.cancel()
        Sounds.hush()
        scene = .mark
        landed = true
    }

    private func watch() {
        // You say something: the line answers, and so does the page.
        app.$level.sink { [weak self] level in
            guard let self, step == .microphone, app.micGranted, !heardYou, level > 0.42 else { return }
            withAnimation(.smooth(duration: 0.5)) { self.heardYou = true }
            Sounds.play(.step)
        }.store(in: &watching)

        app.$micGranted.removeDuplicates().dropFirst().filter { $0 }.sink { [weak self] _ in
            DispatchQueue.main.async { // after the value is stored
                guard let self, self.step == .microphone else { return }
                self.app.listen(true)
                self.bringForward()
            }
        }.store(in: &watching)

        app.$accessibilityGranted.removeDuplicates().dropFirst().filter { $0 }.sink { [weak self] _ in
            guard let self, step == .access else { return }
            Sounds.play(.step)
            line.kick()
            bringForward() // back from System Settings
        }.store(in: &watching)

        app.$talkKeyHeld.removeDuplicates().filter { $0 }.sink { [weak self] _ in
            guard let self, step == .key else { return }
            line.kick(1)
            guard !pressedKey else { return }
            withAnimation(.smooth(duration: 0.5)) { self.pressedKey = true }
            if app.shortcut.mods.contains(.fn) { app.fnReady = true }
            Sounds.play(.step)
        }.store(in: &watching)
    }

    private func dictated(_ raw: String, _ text: String) {
        guard isOpen, step == .dictation else { return } // moved on before it was written
        withAnimation(.smooth(duration: 0.5)) { result = Result(raw: raw, text: text) }
    }

    func dictateAgain() { withAnimation(.smooth(duration: 0.5)) { result = nil } }
}

#if DEBUG
extension Welcome {
    /// The window as the window server has it (dev hook `-welcomeShots`).
    func capture() -> CGImage? { window.flatMap(Self.capture) }

    static func capture(_ window: NSWindow) -> CGImage? {
        typealias Grab = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        return unsafeBitCast(symbol, to: Grab.self)(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue()
    }
}
#endif

// MARK: - The stage

struct WelcomeView: View {
    @EnvironmentObject var app: AppState
    @ObservedObject var welcome: Welcome
    @ObservedObject private var models = LocalModels.shared
    @AppStorage(Prefs.sounds) private var sounds = true
    @State private var picking = false

    private var recommended: Provider { .recommended(languages: app.languages) }

    var body: some View {
        ZStack {
            Backdrop(bright: welcome.step != .opening || welcome.scene != .dark,
                     low: ![.opening, .ready].contains(welcome.step))
            VoiceLineView(line: welcome.line, scene: scene, level: app.level)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .id(welcome.step)
                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.4).delay(0.2)),
                                        removal: .opacity.animation(.easeOut(duration: 0.2))))
            chrome
        }
        .foregroundStyle(Color.text)
        .tint(Color.accent)
        .preferredColorScheme(.dark)
        .ignoresSafeArea()
        .sheet(isPresented: $picking) { EnginePicker().environmentObject(app) }
    }

    private var scene: VoiceLine.Scene {
        switch welcome.step {
        case .opening, .ready: return welcome.scene
        case .engine: return download ?? .voice
        case .dictation:
            if app.phase == .transcribing { return .thinking }
            return app.engineReady ? .voice : download ?? .voice
        default: return .voice
        }
    }

    /// How the engine's download is going, as a scene. Nil when there isn't one.
    private var download: VoiceLine.Scene? {
        if let model = app.provider.localModel {
            switch models.state(model) {
            case .downloading(let done): return .progress(done)
            case .preparing: return .thinking
            default: return nil
            }
        }
        return app.provider == .onDevice && app.onDeviceState == .downloading ? .thinking : nil
    }

    @ViewBuilder private var content: some View {
        switch welcome.step {
        case .opening:
            OpeningStep(landed: welcome.landed, skip: welcome.skipOpening, go: welcome.next)
        case .languages:
            LanguagesStep(picked: app.languages, save: app.setLanguages) {
                app.setLanguages(app.languages) // confirms them
                welcome.next()
            }
        case .engine:
            EngineStep(engine: app.engineReady || download != nil ? app.provider : recommended,
                       ready: app.engineReady, download: download, error: engineError,
                       start: startEngine, other: { picking = true }, next: welcome.next)
        case .microphone:
            MicrophoneStep(granted: app.micGranted, heard: welcome.heardYou, allow: app.requestMicrophone, next: welcome.next)
        case .access:
            AccessStep(granted: app.accessibilityGranted, allow: Permissions.requestAccessibility, next: welcome.next)
        case .key:
            KeyStep(shortcut: app.shortcut, held: app.talkKeyHeld, pressed: welcome.pressedKey,
                    fnReady: app.fnReady, canHear: app.accessibilityGranted, choose: app.setShortcut, next: welcome.next)
        case .dictation:
            DictationStep(shortcut: app.shortcut, held: app.talkKeyHeld, phase: app.phase, result: welcome.result,
                          waiting: waiting,
                          english: app.languages.contains("en"),
                          again: welcome.dictateAgain, next: welcome.next)
        case .ready:
            ReadyStep(landed: welcome.landed, shortcut: app.shortcut, go: welcome.finish)
        }
    }

    private var engineError: String? {
        recommended.localModel.flatMap { models.errors[$0] } ?? (recommended == .onDevice ? app.onDeviceError : nil)
    }

    /// What's still missing before you can talk. Steps can be put off, so any of it might be.
    private var waiting: String? {
        if !app.accessibilityGranted { return "Sotto can't hear your key yet. Go back and turn on Accessibility." }
        if !app.micGranted { return "Sotto can't hear you yet. Go back and allow the microphone." }
        if app.engineReady || app.canFallBack { return nil }
        switch download {
        case .progress(let done)?: return "Getting your engine ready, \(Int(done * 100))%"
        case .some: return "Almost there"
        case nil: return "Sotto still needs a speech engine. Go back and pick one."
        }
    }

    private func startEngine() {
        guard !recommended.needsKey else { picking = true; return }
        app.selectProvider(recommended)
        if let model = recommended.localModel { models.download(model) } else { app.downloadOnDeviceModel() }
    }

    /// Progress dots, back, sound, and a download that carries on behind the steps.
    private var chrome: some View {
        let steps = Array(Welcome.Step.allCases.dropFirst().dropLast())
        return VStack {
            HStack(spacing: 14) {
                Spacer()
                if case .progress(let done)? = download, welcome.step != .engine {
                    Text("\(app.provider.name) \(Int(done * 100))%").font(.mono(12)).foregroundStyle(Color.faint)
                }
                IconButton(sounds ? "sound" : "muted", sounds ? "Turn sounds off" : "Turn sounds on", size: 16) {
                    sounds.toggle()
                    if !sounds { Sounds.hush() }
                }
            }
            .frame(height: 30)
            Spacer()
            if steps.contains(welcome.step) {
                HStack(spacing: 7) {
                    ForEach(steps, id: \.self) { s in
                        Capsule()
                            .fill(Color.white.opacity(s == welcome.step ? 0.95 : (s.rawValue < welcome.step.rawValue ? 0.5 : 0.18)))
                            .frame(width: s == welcome.step ? 22 : 6, height: 6)
                    }
                }
                .animation(.spring(duration: 0.45, bounce: 0.25), value: welcome.step)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(welcome.step.rawValue) of \(steps.count)")
                .overlay(alignment: .leading) {
                    if welcome.step != .languages {
                        IconButton("back", "Back", size: 15, action: welcome.back).offset(x: -46)
                    }
                }
                .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 26)
    }
}

/// Near-black, with one soft light that sits behind the line.
struct Backdrop: View {
    let bright: Bool
    let low: Bool

    var body: some View {
        ZStack {
            Color(nsColor: NSColor(hex: 0x0A0A0B))
            GeometryReader { geo in
                let y = geo.size.height * (low ? 0.92 : 0.42)
                Ellipse()
                    .fill(RadialGradient(colors: [.white.opacity(0.15), .white.opacity(0.05), .clear], center: .center, startRadius: 0, endRadius: 470))
                    .frame(width: 940, height: 940)
                    .scaleEffect(x: low ? 1.25 : 1, y: low ? 0.6 : 0.85)
                    .position(x: geo.size.width / 2, y: y)
                    .opacity(bright ? 1 : 0)
            }
        }
        .animation(.easeInOut(duration: 1.4), value: bright)
        .animation(.smooth(duration: 0.9), value: low)
        .accessibilityHidden(true)
    }
}
