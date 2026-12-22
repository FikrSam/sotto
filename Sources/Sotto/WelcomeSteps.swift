import SwiftUI

// The welcome's pages. Each one gets plain values and hands back what you did.

// MARK: - Shared pieces

/// Words that come up one after another, out of a slight blur.
private struct Rise: View {
    let text: String
    var size: CGFloat = 40
    var delay = 0.0
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    init(_ text: String, size: CGFloat = 40, delay: Double = 0) {
        self.text = text
        self.size = size
        self.delay = delay
    }

    var body: some View {
        HStack(spacing: size * 0.24) {
            ForEach(Array(text.split(separator: " ").enumerated()), id: \.offset) { i, word in
                Text(word)
                    .opacity(shown ? 1 : 0)
                    .blur(radius: shown || calm ? 0 : 8)
                    .offset(y: shown || calm ? 0 : size * 0.45)
                    .animation(.smooth(duration: 0.7).delay(delay + 0.2 + Double(i) * 0.06), value: shown)
            }
        }
        .font(.app(size, .semibold))
        .fixedSize()
        .onAppear { shown = true }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
    }
}

/// Everything after the headline comes up a little later.
private struct Follow: ViewModifier {
    let delay: Double
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var calm

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown || calm ? 0 : 14)
            .onAppear { withAnimation(.smooth(duration: 0.6).delay(delay)) { shown = true } }
    }
}

private extension View {
    func follows(_ delay: Double) -> some View { modifier(Follow(delay: delay)) }
}

/// A page: headline, a line about it, what you do, then the way on. The space
/// under it belongs to the line.
private struct StepPage<Content: View, Actions: View>: View {
    let title: String
    let note: String
    @ViewBuilder var content: Content
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                // A new headline (the page answering you) comes up like the first.
                Rise(title).id(title).transition(.opacity)
                Text(note)
                    .font(.app(17))
                    .foregroundStyle(Color.soft)
                    .multilineTextAlignment(.center)
                    .lineSpacing(4)
                    .frame(maxWidth: 560)
                    .follows(0.45)
            }
            content
                .frame(maxHeight: .infinity)
                .follows(0.6)
            HStack(spacing: 18) { actions }
                .frame(height: 48)
                .follows(0.75)
        }
        .padding(.top, 92)
        .padding(.bottom, 220) // the line lives here
    }
}

struct WelcomeButton: ButtonStyle {
    @State private var hover = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(16, .semibold))
            .foregroundStyle(Color.onBrand)
            .padding(.horizontal, 28)
            .frame(height: 46)
            .background(Capsule().fill(Color.brand).shadow(color: .white.opacity(hover ? 0.35 : 0.12), radius: hover ? 22 : 14))
            .scaleEffect(configuration.isPressed ? 0.97 : (hover ? 1.03 : 1))
            .opacity(isEnabled ? 1 : 0.35)
            .onHover { hover = $0 }
            .animation(.spring(duration: 0.3, bounce: 0.3), value: hover)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

/// The quieter way on.
private struct QuietLink: View {
    let title: String
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title).font(.app(15, .medium)).foregroundStyle(hover ? Color.text : Color.soft).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

// MARK: - Opening and finish

struct OpeningStep: View {
    let landed: Bool
    let skip: () -> Void
    let go: () -> Void

    var body: some View {
        ZStack {
            // Anywhere, or Return, skips ahead.
            Button(action: skip) { Color.clear.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .keyboardShortcut(landed ? nil : .defaultAction)
                .accessibilityLabel("Skip the opening")
            if landed {
                VStack(spacing: 0) {
                    Rise("Sotto", size: 64, delay: -0.15)
                    Text("Your voice, written.").font(.app(20)).foregroundStyle(Color.soft)
                        .padding(.top, 10)
                        .follows(0.35)
                    Button("Get started", action: go)
                        .buttonStyle(WelcomeButton())
                        .keyboardShortcut(.defaultAction)
                        .padding(.top, 34)
                        .follows(0.7)
                }
                .padding(.top, 432)
                .frame(maxHeight: .infinity, alignment: .top)
            }
        }
    }
}

struct ReadyStep: View {
    let landed: Bool
    let shortcut: Shortcut
    let go: () -> Void

    var body: some View {
        if landed {
            VStack(spacing: 0) {
                Rise("You're ready", size: 48, delay: -0.15)
                HStack(spacing: 8) {
                    Text("Hold")
                    ForEach(shortcut.parts, id: \.self) { Keycap(label: $0, size: 14) }
                    Text("in any app, and talk.")
                }
                .font(.app(18))
                .foregroundStyle(Color.soft)
                .padding(.top, 14)
                .follows(0.6)
                Button("Open Sotto", action: go)
                    .buttonStyle(WelcomeButton())
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 40)
                    .follows(1)
            }
            .padding(.top, 440)
            .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

// MARK: - Languages

struct LanguagesStep: View {
    let picked: [String]
    let save: ([String]) -> Void
    let next: () -> Void
    @State private var offered: [String] = []
    @State private var more = false

    var body: some View {
        StepPage(title: "What do you speak?", note: "Pick every language you talk in. Sotto listens only for those.") {
            FlowLayout(spacing: 10, centered: true) {
                ForEach(Array(offered.enumerated()), id: \.element) { i, code in
                    LanguageChip(name: Languages.name(code), on: picked.contains(code)) { toggle(code) }
                        .follows(0.6 + Double(i) * 0.03)
                }
                QuietChip(title: "More") { more = true }.follows(0.6 + Double(offered.count) * 0.03)
            }
            .frame(width: 720)
        } actions: {
            Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
        }
        .onAppear { offered = Self.offer(picked) }
        .onChange(of: picked) { offered += picked.filter { !offered.contains($0) } }
        .sheet(isPresented: $more) { LanguagePicker().environmentObject(AppState.shared) }
    }

    /// Yours first, then what your Mac is set to, then the most spoken.
    static func offer(_ picked: [String], mac: [String] = Locale.preferredLanguages) -> [String] {
        let known = Set(Languages.all.map(\.code))
        let macCodes = mac.compactMap { Locale(identifier: $0).language.languageCode?.identifier }.filter(known.contains)
        var out: [String] = []
        for code in picked + macCodes + ["en", "es", "fr", "de", "pt", "hi", "ar", "zh", "ja", "ru", "it", "ko", "am"]
        where !out.contains(code) { out.append(code) }
        return out
    }

    private func toggle(_ code: String) {
        var codes = picked
        if let i = codes.firstIndex(of: code) {
            guard codes.count > 1 else { return }
            codes.remove(at: i)
        } else { codes.append(code) }
        withAnimation(.spring(duration: 0.3, bounce: 0.3)) { save(codes) }
    }
}

private struct LanguageChip: View {
    let name: String
    let on: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(name)
                .font(.app(17, .medium))
                .foregroundStyle(on ? Color.onBrand : Color.text)
                .padding(.horizontal, 20)
                .frame(height: 44)
                .background(Capsule().fill(on ? Color.brand : Color.white.opacity(hover ? 0.16 : 0.09)))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct QuietChip: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) { Icon("add", size: 14); Text(title) }
                .font(.app(17, .medium))
                .foregroundStyle(Color.soft)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Engine

struct EngineStep: View {
    let engine: Provider
    let ready: Bool
    let download: VoiceLine.Scene?
    let error: String?
    let start: () -> Void
    let other: () -> Void
    let next: () -> Void

    var body: some View {
        StepPage(title: engine.needsKey ? "Pick your engine" : "Your voice stays here", note: note) {
            VStack(spacing: 18) {
                Icon(engine.icon, size: 72, filled: true)
                    .shadow(color: .white.opacity(0.35), radius: 24)
                VStack(spacing: 6) {
                    Text(engine.name).font(.app(22, .semibold))
                    Text(status).font(.app(14)).foregroundStyle(Color.soft).contentTransition(.numericText())
                }
            }
        } actions: {
            if ready || download != nil {
                Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
            } else {
                Button(engine.needsKey ? "Choose" : "Download", action: start)
                    .buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                QuietLink(title: "Other engines", action: other)
            }
        }
    }

    private var note: String {
        if engine.needsKey { return "This turns your speech into text. \(engine.name) runs online with your own key." }
        return "\(engine.name) turns speech into text right on this Mac. Nothing you say is uploaded, and it works offline."
    }

    private var status: String {
        if let error, download == nil { return "That didn't work: \(error)" }
        switch download {
        case .progress(let done)?: return "\(Int(done * 100))%. You can carry on while it downloads."
        case .some: return "Setting up. You can carry on."
        case nil: break
        }
        if ready { return "Ready" }
        if let model = engine.localModel { return "Free, one download of \(LocalModels.shared.size(model)) MB" }
        return engine.needsKey ? "Needs a key" : "Free, one download from Apple"
    }
}

/// Every engine, for people who want to choose.
struct EnginePicker: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack(spacing: 0) {
            ScrollView { SpeechPage(showAll: true).padding(32).subtleScrollbars() }
            HStack { Spacer(); Button("Done") { dismiss() }.buttonStyle(BrandButtonStyle()).keyboardShortcut(.defaultAction) }
                .padding(16)
        }
        .frame(width: 720, height: 600)
        .foregroundStyle(Color.text)
        .background(Color.sheet)
        .preferredColorScheme(.dark)
    }
}

// MARK: - Microphone

struct MicrophoneStep: View {
    let granted: Bool
    let heard: Bool
    let allow: () -> Void
    let next: () -> Void

    var body: some View {
        StepPage(title: !granted ? "Can I hear you?" : (heard ? "There you are" : "Say hello"),
                 note: !granted ? "Sotto only listens while you hold your talk key."
                     : (heard ? "Loud and clear. Keep going, it's fun." : "Out loud, to your Mac. Go on.")) {
            Icon("microphone", size: 80, filled: granted)
                .foregroundStyle(granted ? Color.text : Color.soft)
                .shadow(color: .white.opacity(heard ? 0.5 : 0), radius: 28)
                .contentTransition(.symbolEffect(.replace))
        } actions: {
            if granted {
                Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                    .opacity(heard ? 1 : 0.55)
            } else {
                Button("Allow microphone", action: allow).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                QuietLink(title: "Later", action: next)
            }
        }
    }
}

// MARK: - Accessibility

struct AccessStep: View {
    let granted: Bool
    let allow: () -> Void
    let next: () -> Void

    var body: some View {
        StepPage(title: granted ? "That's the hard part done" : "Let it type for you",
                 note: granted ? "Sotto can hear your talk key and write in any app."
                     : "Turn on Sotto in the list that opens. That's how it hears your talk key and writes where your cursor is.") {
            SwitchHint(on: granted)
        } actions: {
            if granted {
                Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
            } else {
                Button("Open System Settings", action: allow).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                QuietLink(title: "Later", action: next)
            }
        }
    }
}

/// What to look for in System Settings: Sotto's row, being switched on.
private struct SwitchHint: View {
    let on: Bool
    @State private var demo = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let lit = on || demo
        HStack(spacing: 14) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 38, height: 38)
            Text("Sotto").font(.app(17, .medium))
            Spacer()
            ZStack(alignment: lit ? .trailing : .leading) {
                Capsule().fill(lit ? Color.white : Color.white.opacity(0.18))
                Circle().fill(lit ? Color.black : Color.white.opacity(0.9)).padding(3)
            }
            .frame(width: 50, height: 29)
            .overlay(alignment: .bottomTrailing) {
                Image(systemName: "cursorarrow").font(.system(size: 22, weight: .medium))
                    .shadow(color: .black, radius: 3)
                    .offset(x: demo ? 6 : 34, y: demo ? 14 : 36)
                    .opacity(on ? 0 : 1)
            }
        }
        .padding(.horizontal, 20)
        .frame(width: 400, height: 72)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.08)))
        .animation(.spring(duration: 0.5, bounce: 0.2), value: lit)
        .accessibilityHidden(true)
        .task(id: on) {
            guard !on, !calm else { return }
            while !Task.isCancelled { // on, a moment, off again
                try? await Task.sleep(for: .seconds(demo ? 1.6 : 1.1))
                demo.toggle()
            }
        }
    }
}

// MARK: - Talk key

struct KeyStep: View {
    let shortcut: Shortcut
    let held: Bool
    let pressed: Bool
    let fnReady: Bool
    let canHear: Bool
    let choose: (Shortcut) -> Void
    let next: () -> Void

    private static let easy = [ModKey.rightOption, .rightCommand, .fn].map { Shortcut(mods: [$0]) }
    private var options: [Shortcut] { Self.easy.contains(shortcut) ? Self.easy : [shortcut] + Self.easy }

    var body: some View {
        StepPage(title: pressed ? "That's the one" : "This is your talk key",
                 note: pressed ? "Hold it, talk, let go. Tap it twice to keep listening."
                     : (canHear ? "Find it on your keyboard and hold it down." : "It works once Accessibility is on. Go back to turn it on, or do it later.")) {
            VStack(spacing: 30) {
                BigKeys(shortcut: shortcut, held: held)
                VStack(spacing: 10) {
                    HStack(spacing: 4) {
                        ForEach(options, id: \.display) { option in
                            Button { choose(option) } label: {
                                Text(option.display)
                                    .font(.app(14, .medium))
                                    .foregroundStyle(option == shortcut ? Color.text : Color.soft)
                                    .padding(.horizontal, 14)
                                    .frame(height: 32)
                                    .background(Capsule().fill(Color.white.opacity(option == shortcut ? 0.14 : 0)))
                                    .contentShape(Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option == shortcut ? .isSelected : [])
                        }
                    }
                    if shortcut.mods.contains(.fn), !fnReady {
                        QuietLink(title: "Set “Press 🌐 key to” to “Do Nothing” in Keyboard settings", action: Permissions.openKeyboardSettings)
                    }
                }
            }
        } actions: {
            Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                .opacity(pressed ? 1 : 0.55)
        }
    }
}

/// Your talk key, large. It goes down when the real one does.
struct BigKeys: View {
    let shortcut: Shortcut
    let held: Bool
    var size: CGFloat = 96

    var body: some View {
        HStack(spacing: size * 0.14) {
            ForEach(shortcut.parts, id: \.self) { key($0) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(shortcut.display)
    }

    private func key(_ label: String) -> some View {
        let words = label.split(separator: " ").map(String.init)
        let symbol = words.last ?? label, side = words.count > 1 ? words[0].lowercased() : nil
        let radius = size * 0.2, depth = size * 0.09
        return VStack(spacing: size * 0.02) {
            Text(symbol).font(symbol.count > 1 ? .app(size * 0.28, .medium) : .system(size: size * 0.4, weight: .medium))
            if let side { Text(side).font(.app(size * 0.145, .medium)).foregroundStyle(Color.soft) }
        }
        .foregroundStyle(Color.text)
        .padding(.horizontal, size * 0.2)
        .frame(minWidth: size, minHeight: size)
        .background {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(LinearGradient(colors: held ? [.fixed(0x2A2A2E), .fixed(0x1C1C1F)] : [.fixed(0x46464B), .fixed(0x242427)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(alignment: .top) { // light catching the top edge
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(LinearGradient(colors: [.white.opacity(held ? 0.05 : 0.2), .clear], startPoint: .top, endPoint: .center))
                }
        }
        .offset(y: held ? depth * 0.75 : 0)
        .background { // the body it sinks into
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color.fixed(0x111113))
                .offset(y: depth)
                .shadow(color: .black.opacity(0.6), radius: held ? 6 : 18, y: held ? 4 : 14)
                .shadow(color: .white.opacity(held ? 0.35 : 0.06), radius: held ? 30 : 12)
        }
        .animation(.spring(duration: 0.18, bounce: 0.35), value: held)
    }
}

// MARK: - First dictation

struct DictationStep: View {
    let shortcut: Shortcut
    let held: Bool
    let phase: Phase
    let result: Welcome.Result?
    /// Why you can't talk yet, while the engine downloads.
    let waiting: String?
    let english: Bool
    let again: () -> Void
    let next: () -> Void
    @State private var tidied = false

    static let line = "“Um, so let's meet Thursday, uh, at three.”"

    private var recording: Bool { if case .recording = phase { return true }; return false }

    var body: some View {
        StepPage(title: title, note: note) {
            if let result {
                CleanUp(raw: result.raw, text: result.text, tidied: $tidied)
                    .id(result.raw)
                    .transition(.opacity)
            } else {
                VStack(spacing: 34) {
                    Text(english ? Self.line : "Anything you like. Don't tidy it up.")
                        .font(.app(30, .medium))
                        .opacity(waiting != nil ? 0.35 : (phase == .transcribing ? 0.3 : 1))
                        .scaleEffect(recording ? 1.03 : 1)
                        .shadow(color: .white.opacity(recording ? 0.35 : 0), radius: 20)
                    BigKeys(shortcut: shortcut, held: held, size: 72).opacity(waiting == nil ? 1 : 0.35)
                }
                .animation(.smooth(duration: 0.4), value: phase)
                .transition(.opacity)
            }
        } actions: {
            if result != nil {
                Button("Continue", action: next).buttonStyle(WelcomeButton()).keyboardShortcut(.defaultAction)
                    .opacity(tidied ? 1 : 0)
                QuietLink(title: "Say something else") { tidied = false; again() }.opacity(tidied ? 1 : 0)
            } else {
                QuietLink(title: "Skip", action: next)
            }
        }
        .animation(.smooth(duration: 0.4), value: tidied)
    }

    private var title: String {
        guard let result else {
            if waiting != nil { return "Nearly time to talk" }
            if phase == .transcribing { return "Writing it down" }
            return recording ? "Listening" : "Now, just talk"
        }
        guard tidied else { return "You said" }
        return Edits.pieces(result.raw, result.text).contains { $0.wrote == nil } ? "Sotto wrote" : "Just like that"
    }

    private var note: String {
        if result != nil { return tidied ? "Your words, without the stumbles. It works like this in every app." : "Every word, just as it came out." }
        if let waiting { return waiting }
        if case .message(let text) = phase { return text + ". Hold the key and try again." }
        if recording { return "Let go when you're done." }
        return english ? "Hold your key and read this out loud, ums and all." : "Hold your key and say something, ums and all."
    }
}

/// What you said turning into what Sotto wrote: the stumbles are struck out,
/// fall away, and the rest closes up.
struct CleanUp: View {
    let raw: String
    let text: String
    @Binding var tidied: Bool
    @State private var shown = false
    @State private var struck = false
    @Environment(\.accessibilityReduceMotion) private var calm

    var body: some View {
        let pieces = Edits.pieces(raw, text)
        let size: CGFloat = pieces.count > 45 ? 19 : (pieces.count > 20 ? 26 : 34)
        FlowLayout(spacing: size * 0.28, centered: true) {
            ForEach(pieces.filter { tidied ? $0.wrote != nil : $0.said != nil }) { piece in
                let dropped = piece.wrote == nil
                Text((tidied ? piece.wrote : piece.said) ?? "")
                    .contentTransition(.identity)
                    .opacity(shown ? (dropped && struck ? 0.45 : 1) : 0)
                    .overlay {
                        if dropped {
                            Capsule().fill(Color.text).frame(height: max(2, size * 0.07))
                                .scaleEffect(x: struck ? 1 : 0, anchor: .leading)
                                .offset(y: size * 0.06)
                        }
                    }
                    .blur(radius: shown || calm ? 0 : 6)
                    .animation(.smooth(duration: 0.45).delay(Double(min(piece.id, 24)) * 0.045), value: shown)
                    .transition(.asymmetric(insertion: .opacity, removal: calm ? .opacity : .fallAway))
            }
        }
        .font(.app(size, .medium))
        .frame(width: 860)
        .task {
            guard !tidied else { shown = true; return }
            shown = true
            try? await Task.sleep(for: .seconds(1.3 + Double(min(pieces.count, 24)) * 0.045))
            if pieces.contains(where: { $0.wrote == nil }) {
                withAnimation(.easeInOut(duration: 0.4)) { struck = true }
                try? await Task.sleep(for: .seconds(0.75))
            }
            guard !Task.isCancelled else { return }
            Sounds.play(.success)
            withAnimation(.spring(duration: 0.7, bounce: 0.15)) { tidied = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tidied ? text : raw)
    }
}

private struct Falling: ViewModifier {
    let gone: Bool
    func body(content: Content) -> some View {
        content.opacity(gone ? 0 : 1).blur(radius: gone ? 6 : 0).rotationEffect(.degrees(gone ? 9 : 0)).offset(y: gone ? 46 : 0)
    }
}

private extension AnyTransition {
    static let fallAway = AnyTransition.modifier(active: Falling(gone: true), identity: Falling(gone: false))
}
