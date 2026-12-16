import AppKit
import AVFoundation
import Combine
import OSLog
import ServiceManagement
import UniformTypeIdentifiers

/// Diagnostics: `log stream --predicate 'subsystem == "app.sotto.mac"'`.
/// Logs lengths, levels and errors only, never what was said.
private let log = Logger(subsystem: "app.sotto.mac", category: "dictation")

struct HistoryItem: Codable, Identifiable, Equatable {
    var id = UUID()
    let date: Date
    let text: String
    var seconds: Double? = nil
    /// What the speech model heard, before clean-up ("Undo AI edit").
    var raw: String? = nil

    var words: Int { text.split(whereSeparator: \.isWhitespace).count }
}

enum Phase: Equatable {
    case idle
    case recording(locked: Bool)
    case transcribing
    case message(String)
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var phase: Phase = .idle {
        didSet { phase == .idle ? pill.hide() : pill.show() }
    }
    @Published var level: CGFloat = 0
    /// Words so far, when "Show words while speaking" is on.
    @Published private(set) var liveText = ""
    @Published var history: [HistoryItem] = [] { didSet { stats = Stats(history: history) } }
    @Published private(set) var stats = Stats()
    @Published var dictionary: [WordEntry] = [] { didSet { save(dictionary, to: "dictionary.json") } }
    @Published var snippets: [Snippet] = [] { didSet { save(snippets, to: "snippets.json") } }
    /// Words the speech model should know.
    var vocabulary: [String] { dictionary.map(\.word) }
    @Published private(set) var provider: Provider = .onDevice
    @Published private(set) var keys: [Provider: String] = [:]
    @Published private(set) var onDeviceState: OnDevice.ModelState = .unsupported
    @Published private(set) var onDeviceError: String?
    @Published private(set) var micGranted = false
    @Published private(set) var accessibilityGranted = false
    @Published var fnReady = Prefs.bool(Prefs.fnReady) {
        didSet { UserDefaults.standard.set(fnReady, forKey: Prefs.fnReady) }
    }

    /// The talk shortcut: any modifier(s), optionally with one key.
    @Published private(set) var shortcut = Shortcut.current
    /// fn needs a one-time change in Keyboard settings.
    private var usesFn: Bool { shortcut.mods.contains(.fn) }
    /// The languages you speak; the first is your main one. Never empty.
    @Published private(set) var languages = Languages.chosen
    /// Picked during setup (English works until then).
    @Published private(set) var languagesConfirmed = Languages.confirmed

    var isReady: Bool { engineReady && micGranted && accessibilityGranted && (!usesFn || fnReady) }
    var setupTotal: Int { usesFn ? 5 : 4 }
    var setupRemaining: Int {
        [languagesConfirmed, engineReady, micGranted, accessibilityGranted, !usesFn || fnReady].filter { !$0 }.count
    }

    /// The chosen provider can transcribe right now.
    var engineReady: Bool { ready(provider) }

    func ready(_ p: Provider) -> Bool {
        if let model = p.localModel { return LocalModels.shared.isInstalled(model) }
        return p.needsKey ? hasKey(p) : onDeviceState == .installed
    }

    func hasKey(_ p: Provider) -> Bool { !(keys[p] ?? "").isEmpty }

    /// Cloud failed or has no key: use the on-device model instead.
    var canFallBack: Bool {
        provider != .onDevice && Prefs.bool(Prefs.fallback) && onDeviceState == .installed
    }

    private lazy var pill = PillController(state: self)
    private var modelWatch: AnyCancellable?
    private let recorder = AudioRecorder()
    private let hotkey = HotkeyMonitor()
    private var meter: Timer?
    private var permissionTimer: Timer?
    private var pressedAt: Date?
    private var lastTapAt: Date?
    private var peak: CGFloat = 0
    private var messageTask: Task<Void, Never>?
    private var stopLive: (() -> Void)?
    /// The app you were in when you started talking; picks the style.
    private var targetApp: String?
    /// `--args -demo YES`: sample history for previewing the design. Never saved.
    private var demo = false
    /// Showing the pill without recording (`--args -pillHold YES`).
    private var previewing = false

    private let maxSeconds: TimeInterval = 10 * 60

    // MARK: Lifecycle

    func boot() {
        Prefs.registerDefaults()
        AppTheme.apply()
        #if DEBUG
        demo = UserDefaults.standard.bool(forKey: "demo")
        #endif
        history = demo ? Self.demoHistory() : (load("history.json") ?? [])
        // Words used to be a plain list (vocabulary.json).
        dictionary = load("dictionary.json")
            ?? (load("vocabulary.json") as [String]?)?.map { WordEntry(word: $0) }
            ?? []
        snippets = load("snippets.json") ?? []
        provider = Provider(rawValue: Prefs.string(Prefs.provider)) ?? .onDevice
        for p in Provider.allCases where p.needsKey {
            keys[p] = Keychain.read(p.keychainAccount) ?? ""
        }
        fnReady = Prefs.bool(Prefs.fnReady)
        // Downloaded models change what "ready" means.
        modelWatch = LocalModels.shared.objectWillChange.sink { [weak self] _ in self?.objectWillChange.send() }
        warmLocalModel()

        recorder.alwaysWarm = Prefs.bool(Prefs.instantStart)

        hotkey.onDown = { [weak self] in self?.keyDown() }
        hotkey.onUp = { [weak self] in self?.keyUp() }
        hotkey.onOtherKey = { [weak self] code in self?.otherKey(code) }
        hotkey.start(shortcut)

        refreshPermissions()
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshPermissions() }
        }

        Task {
            await refreshOnDevice()
            if !isReady { MainWindowController.shared.show() }
            #if DEBUG
            if UserDefaults.standard.bool(forKey: "pillHold") { previewPill(hold: true) }
            #endif
        }
    }

    // MARK: Engine

    /// Saves the languages you speak. Apple's model is per language, so check it again.
    func setLanguages(_ codes: [String]) {
        guard !codes.isEmpty else { return }
        Languages.save(codes)
        Languages.confirmed = true
        languages = codes
        languagesConfirmed = true
        Task { await refreshOnDevice() }
    }

    func selectProvider(_ p: Provider) {
        provider = p
        UserDefaults.standard.set(p.rawValue, forKey: Prefs.provider)
        warmLocalModel()
    }

    /// Loads a downloaded model into memory, so dictation doesn't wait for it.
    func warmLocalModel() {
        if let model = provider.localModel { LocalModels.shared.warm(model) }
    }

    func refreshOnDevice() async {
        guard onDeviceState != .downloading else { return }
        onDeviceState = await OnDevice.modelState(language: languages[0])
    }

    /// One-time download of Apple's speech model. Started by the user.
    func downloadOnDeviceModel() {
        onDeviceError = nil
        onDeviceState = .downloading
        Task {
            do {
                try await OnDevice.download(language: languages[0])
            } catch {
                onDeviceError = error.localizedDescription
            }
            onDeviceState = .missing // let refresh read the real state
            await refreshOnDevice()
        }
    }

    func setKey(_ key: String, for p: Provider) {
        let clean = key.trimmingCharacters(in: .whitespacesAndNewlines)
        keys[p] = clean
        Keychain.save(clean, account: p.keychainAccount)
    }

    func verifyKey(for p: Provider) async -> String? {
        guard hasKey(p) else { return "No key" }
        do { try await Engine.verify(p, key: keys[p] ?? ""); return nil }
        catch { return error.localizedDescription }
    }

    func refreshPermissions() {
        let ax = Permissions.accessibility
        if ax && !accessibilityGranted {
            hotkey.start(shortcut) // the keyboard tap only works once trusted
        }
        accessibilityGranted = ax
        micGranted = Permissions.microphone == .authorized
    }

    /// Keep the mic open while Sotto runs, for zero-delay starts.
    func setInstantStart(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Prefs.instantStart)
        recorder.alwaysWarm = on
        objectWillChange.send()
    }

    func setShortcut(_ new: Shortcut) {
        shortcut = new
        new.save()
        hotkey.start(new)
    }

    /// While the shortcut recorder listens, the old shortcut mustn't start dictation.
    func pauseHotkey() { hotkey.stop() }
    func resumeHotkey() { hotkey.start(shortcut) }

    func requestMicrophone() {
        Permissions.requestMicrophone { [weak self] _ in self?.refreshPermissions() }
    }

    var launchAtLogin: Bool {
        get { SMAppService.mainApp.status == .enabled }
        set {
            try? newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            objectWillChange.send()
        }
    }

    // MARK: Talk key

    private func keyDown() {
        guard !previewing else { return }
        switch phase {
        case .recording(locked: true):
            finish()
            return
        case .transcribing:
            return
        default:
            break
        }
        guard engineReady || canFallBack else {
            MainWindowController.shared.show()
            return flash(provider.needsKey ? "Add your \(provider.name) key" : "Download the speech model")
        }
        guard micGranted else {
            requestMicrophone()
            return flash("Allow the microphone")
        }
        start()
        pressedAt = Date()
    }

    private func keyUp() {
        guard case .recording(locked: false) = phase, let pressedAt else { return }
        if Date().timeIntervalSince(pressedAt) >= 0.3 {
            finish()
            return
        }
        // A quick tap. Two in a row locks recording on (hands-free).
        if Prefs.bool(Prefs.handsFree), let last = lastTapAt, Date().timeIntervalSince(last) < 0.5 {
            lastTapAt = nil
            phase = .recording(locked: true)
        } else {
            lastTapAt = Date()
            stopMeter()
            endLive()
            recorder.cancel()
            phase = .idle
        }
    }

    private func otherKey(_ code: UInt16) {
        guard case .recording(let locked) = phase else { return }
        if code == 53 { // Escape
            cancel()
            flash("Cancelled")
        } else if !locked {
            cancel() // the talk key was part of a shortcut
        }
    }

    // MARK: Pill preview

    /// Plays the pill with a fake voice: listening, then writing.
    /// `hold` keeps it listening, for design checks (`--args -pillHold YES`).
    func previewPill(hold: Bool = false) {
        guard phase == .idle, !previewing else { return }
        previewing = true
        phase = .recording(locked: false)
        let start = Date()
        meter = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                let t = Date().timeIntervalSince(start)
                self.level = 0.45 + 0.4 * CGFloat(sin(t * 4.3) * sin(t * 1.3))
                guard !hold, t > 2.6 else { return }
                self.stopMeter()
                self.phase = .transcribing
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
                    self.phase = .idle
                    self.previewing = false
                }
            }
        }
    }

    // MARK: Recording

    private func start() {
        messageTask?.cancel()
        targetApp = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        beginLive() // before the recorder, so it sees the pre-roll too
        prewarmCleanup()
        do { try recorder.start() } catch {
            endLive()
            return flash("Microphone unavailable")
        }
        peak = 0
        level = 0
        phase = .recording(locked: false)
        if Prefs.bool(Prefs.sounds) { play("Tink") }
        meter = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
    }

    // MARK: Speed

    private var targetAppName: String? { targetApp.map(AppStyles.name) }

    /// Clean-up is the slow part, so warm its model up while you talk.
    private func prewarmCleanup() {
        let cleanup = Prefs.currentCleanup
        guard cleanup != .none, !(provider == .groq && !(keys[.groq] ?? "").isEmpty) else { return }
        OnDevicePolish.prepare(system: Polisher.systemPrompt(style: AppStyles.style(for: targetApp), cleanup: cleanup,
                                                            vocabulary: vocabulary, app: targetAppName))
    }

    // MARK: Live words (optional)

    private func beginLive() {
        liveText = ""
        guard Prefs.bool(Prefs.liveWords), onDeviceState == .installed, #available(macOS 26, *) else {
            recorder.onBuffer = nil
            return
        }
        let feed = LiveFeed()
        let main = languages[0]
        recorder.onBuffer = { feed.push($0) }
        Task { [weak self] in
            let live = await LiveTranscriber.start(language: main) { [weak self] text in
                if case .recording = self?.phase { self?.liveText = text }
            }
            guard let live else { return }
            guard let self, case .recording = self.phase else { live.stop(); return }
            feed.attach { live.feed($0) }
            self.stopLive = { live.stop() }
        }
    }

    private func endLive() {
        recorder.onBuffer = nil
        stopLive?()
        stopLive = nil
        liveText = ""
    }

    private func tick() {
        let now = recorder.level()
        level = level * 0.55 + now * 0.45
        peak = max(peak, now)
        if recorder.duration > maxSeconds { finish() }
    }

    private func stopMeter() {
        meter?.invalidate()
        meter = nil
        level = 0
    }

    private func cancel() {
        stopMeter()
        endLive()
        recorder.cancel()
        phase = .idle
    }

    private func finish() {
        stopMeter()
        endLive()
        guard let take = recorder.stop() else { phase = .idle; return }
        log.info("take: \(take.duration, format: .fixed(precision: 2))s, peak \(Double(self.peak), format: .fixed(precision: 2))")
        // peak is 0...1 from -50...-5 dB; 0.12 ≈ -45 dB, below which it's silence.
        guard take.duration > 0.25, peak > 0.12 else {
            log.info("dropped: too short or too quiet")
            try? FileManager.default.removeItem(at: take.url)
            return flash("Didn't catch that")
        }
        if Prefs.bool(Prefs.sounds) { play("Pop") }
        phase = .transcribing
        let quiet = peak < 0.3
        Task { await process(take, quiet: quiet) }
    }

    private func process(_ take: AudioRecorder.Take, quiet: Bool) async {
        defer { try? FileManager.default.removeItem(at: take.url) }
        let languages = self.languages
        let main = languages[0]
        let commands = Prefs.bool(Prefs.commands)
        // Help recognition hear the wake word.
        let vocabulary = commands ? self.vocabulary + ["Sotto"] : self.vocabulary
        do {
            var raw: String
            if engineReady {
                do {
                    raw = try await Engine.transcribe(provider, key: keys[provider] ?? "", audio: take.url,
                                                      languages: languages, vocabulary: vocabulary)
                } catch where canFallBack {
                    // Offline, rate-limited or a bad key: the Mac can still do it.
                    log.error("\(self.provider.rawValue) failed, falling back: \(error.localizedDescription)")
                    raw = try await OnDevice.transcribe(take.url, language: main, vocabulary: vocabulary)
                }
            } else {
                raw = try await OnDevice.transcribe(take.url, language: main, vocabulary: vocabulary)
            }
            raw = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            log.info("\(self.provider.rawValue): \(raw.count) characters")
            guard !raw.isEmpty, !(quiet && Self.isHallucination(raw)) else {
                return flash("Didn't catch that")
            }
            if commands, let instruction = Command.instruction(in: raw) {
                log.info("command: \(instruction.count) characters")
                let selection = await Paster.selectedText()
                let result = try await Command.run(instruction: instruction, selection: selection,
                                                   provider: provider, groqKey: keys[.groq] ?? "")
                phase = .idle
                Paster.paste(result)
                remember(result, raw: raw, seconds: take.duration)
                return
            }
            var text = raw
            let cleanup = Prefs.currentCleanup
            if cleanup != .none, raw.split(separator: " ").count > 2,
               let cleaned = await Polish.run(raw, provider: provider, groqKey: keys[.groq] ?? "",
                                              style: AppStyles.style(for: targetApp), cleanup: cleanup,
                                              vocabulary: self.vocabulary, app: targetAppName) {
                text = cleaned
            }
            text = TextRules.applySnippets(TextRules.applyCorrections(text, dictionary), snippets)
            phase = .idle
            Paster.paste(text)
            remember(text, raw: raw, seconds: take.duration)
        } catch {
            log.error("transcription failed: \(error.localizedDescription)")
            flash(error.localizedDescription)
        }
    }

    /// Whisper's habit of inventing these on near-silence.
    private static func isHallucination(_ text: String) -> Bool {
        let t = text.lowercased().trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
        return ["thank you", "thanks for watching", "you", "bye", "thank you for watching"].contains(t)
    }

    private func flash(_ message: String) {
        phase = .message(message)
        messageTask?.cancel()
        messageTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled, let self, self.phase == .message(message) else { return }
            self.phase = .idle
        }
    }

    private func play(_ name: String) {
        guard let sound = NSSound(named: NSSound.Name(name))?.copy() as? NSSound else { return }
        sound.volume = 0.25
        sound.play()
    }

    // MARK: History & storage

    private func remember(_ text: String, raw: String, seconds: Double) {
        history.insert(HistoryItem(date: Date(), text: text, seconds: seconds, raw: raw == text ? nil : raw), at: 0)
        if history.count > 5000 { history.removeLast(history.count - 5000) }
        if !demo { save(history, to: "history.json") }
    }

    func clearHistory() {
        history = []
        if !demo { save(history, to: "history.json") }
    }

    func deleteHistory(_ item: HistoryItem) {
        history.removeAll { $0.id == item.id }
        if !demo { save(history, to: "history.json") }
    }

    /// Saves history as JSON wherever the user picks.
    func exportHistory() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Sotto history.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try? encoder.encode(history).write(to: url, options: .atomic)
    }

    private static func demoHistory() -> [HistoryItem] {
        let lines = [
            "Can you move our sync to Thursday at three? Tuesday is packed for me.",
            "Refactor the paste helper so it restores the clipboard even when the target app is slow.",
            "Thanks for the notes. I'll send the draft over tonight.",
            "Add a hover state to the history rows and keep the copy button subtle.",
        ]
        var items: [HistoryItem] = []
        for day in 0..<30 where day % 7 != 5 && day % 11 != 3 {
            let count = 1 + (day * 7 % 5)
            for n in 0..<count {
                let date = Date().addingTimeInterval(-Double(day) * 86_400 - Double(n) * 2_400 - 600)
                let text = String(repeating: lines[(day + n) % lines.count] + " ", count: 1 + (day + n) % 3)
                    .trimmingCharacters(in: .whitespaces)
                let raw = n % 2 == 0 ? "um so " + text.lowercased().replacingOccurrences(of: ".", with: "") : nil
                items.append(HistoryItem(date: date, text: text, seconds: Double(text.split(separator: " ").count) / 2.4, raw: raw))
            }
        }
        return items.sorted { $0.date > $1.date }
    }

    private static let folder: URL = {
        let url = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Sotto", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    private func load<T: Decodable>(_ name: String) -> T? {
        guard let data = try? Data(contentsOf: Self.folder.appendingPathComponent(name)) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func save<T: Encodable>(_ value: T, to name: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: Self.folder.appendingPathComponent(name), options: .atomic)
    }
}
