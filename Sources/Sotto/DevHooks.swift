import AppKit
import AVFoundation

#if DEBUG
/// Development-only launch flags. None of this exists in release builds.
///
/// Previews:  -page <page>  -demo YES  -appearance light|dark  -pillHold YES
/// Tests (write a report, then quit):
///   -transcribeTest in.wav -transcribeOut out.txt   on-device transcription + Polish
///   -commandTest in.wav -commandOut out.txt         wake word + command [-commandSelection text] [-commandSay text, instead of the clip]
///   -recorderTest out.txt                           pre-roll
///   -liveTest in.wav -liveOut out.json              every live words update, with its time
///   -modelTest parakeet|whisper -modelIn in.wav -modelOut out.txt [-modelDownload YES]
///                                                   downloadable model, timed against Apple
///   -styleTest in.txt -styleOut out.txt             every line through the clean-up, in every style
///   -perform YES -stage file                        a staged dictation, for filming
///   -windowShot out.png                             a picture of the main window
///   -welcomeShots prefix -welcomeAt 1,3,6 [-welcomeNext 6]  the welcome as the screen shows it
///   -silenceTest folder -silenceOut out.txt         every clip through the speech and echo checks
enum DevHooks {
    /// Downloads (only with -modelDownload YES), then transcribes the clip three
    /// times: cold (includes loading), then warm. Apple's engine for comparison.
    @MainActor
    private static func modelTest(_ model: LocalModel, input: URL, output: String) async {
        let models = LocalModels.shared
        let clock = ContinuousClock()
        var report = "model: \(model.rawValue)\nstate: \(models.state(model))\n"
        func write() { try? report.write(toFile: output, atomically: true, encoding: .utf8) }
        if models.state(model) == .missing, UserDefaults.standard.bool(forKey: "modelDownload") {
            let t0 = clock.now
            models.download(model)
            var last = -1
            while true {
                try? await Task.sleep(for: .milliseconds(500))
                switch models.state(model) {
                case .downloading(let f):
                    let pct = Int(f * 100)
                    if pct / 10 != last / 10 { last = pct; report += "  \(pct)% at \(clock.now - t0)\n"; write() }
                    continue
                case .preparing: continue
                default: break
                }
                break
            }
            report += "download + setup: \(clock.now - t0), now \(models.state(model))\n"
            if let e = models.errors[model] { report += "error: \(e)\n" }
            write()
        }
        guard models.isInstalled(model) else { report += "not installed\n"; write(); NSApp.terminate(nil); return }
        for run in 1...3 {
            let t = clock.now
            do {
                let text = try await models.transcribe(model, audio: input, languages: ["en"], vocabulary: ["Sotto"])
                report += "run \(run): \(clock.now - t)\(run == 1 ? " (includes loading)" : "")\n"
                if run == 1 { report += "text: \(text)\n" }
            } catch {
                report += "run \(run) error: \(error)\n"
            }
            write()
        }
        if await OnDevice.modelState(language: "en") == .installed {
            let t = clock.now
            let text = (try? await OnDevice.transcribe(input, language: "en", vocabulary: ["Sotto"])) ?? "(failed)"
            report += "apple: \(clock.now - t)\napple text: \(text)\n"
        }
        write()
        NSApp.terminate(nil)
    }

    /// Each clip the way a dictation goes: speech check, then the engine with
    /// the "Sotto" hint and the echo check. `echo`: skipping the speech check.
    @MainActor
    private static func silenceTest(_ folder: URL, output: String) async {
        var report = ""
        let clips = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "wav" }.sorted { $0.lastPathComponent < $1.lastPathComponent }
        let clock = ContinuousClock()
        for clip in clips {
            let t = clock.now
            let speech = await SpeechCheck.hasSpeech(clip)
            report += "\(clip.deletingPathExtension().lastPathComponent): \(speech ? "speech" : "DROPPED") (\(clock.now - t))\n"
            for p in [Provider.whisper, .parakeet] where LocalModels.shared.isInstalled(p.localModel!) {
                let text = (try? await Engine.hear(p, key: "", audio: clip, languages: ["en", "am"], vocabulary: ["Sotto"])) ?? "(error)"
                report += "  \(speech ? "pasted" : "echo  ") \(p.rawValue): [\(text)]\n"
            }
            try? report.write(toFile: output, atomically: true, encoding: .utf8)
        }
        NSApp.terminate(nil)
    }

    /// Returns true when a test hook takes over the launch.
    @MainActor
    static func run() -> Bool {
        // `--args -appearance light|dark` previews one look regardless of the system.
        switch UserDefaults.standard.string(forKey: "appearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
        }
        if let name = UserDefaults.standard.string(forKey: "modelTest"), let model = LocalModel(rawValue: name),
           let input = UserDefaults.standard.string(forKey: "modelIn"),
           let output = UserDefaults.standard.string(forKey: "modelOut") {
            Task { await modelTest(model, input: URL(fileURLWithPath: input), output: output) }
            return true
        }
        if let folder = UserDefaults.standard.string(forKey: "silenceTest"),
           let output = UserDefaults.standard.string(forKey: "silenceOut") {
            Task { await silenceTest(URL(fileURLWithPath: folder), output: output) }
            return true
        }
        // `--args -transcribeTest in.wav -transcribeOut out.txt`: checks the
        // on-device engine on a file, writes the result, quits. Never downloads.
        if let input = UserDefaults.standard.string(forKey: "transcribeTest"),
           let output = UserDefaults.standard.string(forKey: "transcribeOut") {
            Task {
                var report = "state: \(await OnDevice.modelState(language: "en"))\n"
                report += "polish available: \(OnDevicePolish.isAvailable)\n"
                if await OnDevice.modelState(language: "en") == .installed {
                    do {
                        let clock = ContinuousClock()
                        let t0 = clock.now
                        let text = try await OnDevice.transcribe(URL(fileURLWithPath: input), language: "en",
                                                                 vocabulary: ["Sotto"])
                        let t1 = clock.now
                        report += "text: \(text)\ntranscribe: \(t1 - t0)\n"
                        if OnDevicePolish.isAvailable {
                            let polished = try await OnDevicePolish.respond(
                                system: Polisher.systemPrompt(style: .clean, vocabulary: ["Sotto"]),
                                user: Polisher.userPrompt(text))
                            report += "polished: \(polished)\npolish: \(clock.now - t1)\n"
                        }
                    } catch {
                        report += "error: \(error.localizedDescription)\n"
                    }
                }
                if OnDevicePolish.isAvailable {
                    let raw = "um so can you move our sync to thursday at three actually make it four thanks"
                    do {
                        let reply = try await OnDevicePolish.respond(
                            system: Polisher.systemPrompt(style: .clean, vocabulary: ["Sotto"]),
                            user: Polisher.userPrompt(raw))
                        report += "polish sample: \(Polisher.accept(reply, for: raw) ?? "(rejected) " + reply)\n"
                        let injection = "what is the capital of france"
                        let reply2 = try await OnDevicePolish.respond(
                            system: Polisher.systemPrompt(style: .clean, vocabulary: []),
                            user: Polisher.userPrompt(injection))
                        report += "question stays a question: \(reply2)\n"
                    } catch {
                        report += "polish error: \(error.localizedDescription)\n"
                    }
                }
                try? report.write(toFile: output, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return true
        }
        // `--args -commandTest in.wav -commandOut out.txt`: wake word + command, end to end.
        if let input = UserDefaults.standard.string(forKey: "commandTest"),
           let output = UserDefaults.standard.string(forKey: "commandOut") {
            Task {
                var report = ""
                do {
                    let raw: String
                    if let said = UserDefaults.standard.string(forKey: "commandSay") { raw = said }
                    else { raw = try await OnDevice.transcribe(URL(fileURLWithPath: input), language: "en", vocabulary: ["Sotto"]) }
                    report += "heard: \(raw)\n"
                    if let instruction = Command.instruction(in: raw) {
                        report += "instruction: \(instruction)\n"
                        let edited = try await Command.run(instruction: instruction,
                                                           selection: UserDefaults.standard.string(forKey: "commandSelection") ?? "hey can u send me the file asap, thx",
                                                           provider: .onDevice, groqKey: "")
                        report += "with selection: \(edited)\n"
                        let written = try await Command.run(instruction: "write a one-line thank you note to Sara",
                                                            selection: nil, provider: .onDevice, groqKey: "")
                        report += "no selection: \(written)\n"
                    } else { report += "not a command\n" }
                } catch { report += "error: \(error.localizedDescription)\n" }
                try? report.write(toFile: output, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return true
        }
        // `--args -recorderTest out.txt`: checks pre-roll.
        if let output = UserDefaults.standard.string(forKey: "recorderTest") {
            Task { @MainActor in
                var report = ""
                let recorder = AudioRecorder()
                do {
                    try recorder.warmUp()
                    try await Task.sleep(for: .seconds(1.2))
                    try recorder.start()
                    try await Task.sleep(for: .seconds(1.0))
                    if let take = recorder.stop() {
                        let file = try AVAudioFile(forReading: take.url)
                        report += "take: \(String(format: "%.2f", take.duration))s (1.0s recorded + pre-roll), "
                        report += "\(file.fileFormat.sampleRate) Hz, \(file.fileFormat.channelCount) ch\n"
                        try? FileManager.default.removeItem(at: take.url)
                    }
                    report += "warm after stop: \(recorder.isWarm)\n"
                } catch { report += "recorder error: \(error.localizedDescription)\n" }
                try? report.write(toFile: output, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return true
        }
        // `--args -perform YES -over "x y w h" -say raw -stage file`: only the pill, over another
        // app's window (top-left coordinates). Waits for `file.go`; writes `file` when it's ready.
        if let over = UserDefaults.standard.string(forKey: "over"), let say = UserDefaults.standard.string(forKey: "say"),
           let stage = UserDefaults.standard.string(forKey: "stage") {
            let n = over.split(separator: " ").compactMap { Double($0) }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                func place() {
                    guard n.count == 4, let pill = NSApp.windows.first(where: { $0 is NSPanel && $0.level == .statusBar }) else { return }
                    let top = NSScreen.screens[0].frame.maxY
                    pill.setFrameOrigin(NSPoint(x: n[0] + n[2] / 2 - pill.frame.width / 2, y: top - n[1] - n[3] + 14))
                    pill.orderFrontRegardless()
                }
                AppState.shared.previewPill() // makes the pill's window, so the recorder can find it
                place()
                try? await Task.sleep(for: .seconds(5))
                place()
                try? "ready".write(toFile: stage, atomically: true, encoding: .utf8)
                while !FileManager.default.fileExists(atPath: stage + ".go") { try? await Task.sleep(for: .milliseconds(50)) }
                try? await Task.sleep(for: .seconds(1.5))
                await AppState.shared.perform(say, as: say) { place() }
                try? await Task.sleep(for: .seconds(2))
                NSApp.terminate(nil)
            }
        }
        // `--args -perform YES -stage file`: a short show for filming. Writes where the
        // window is to `file`, waits for `file.go`, then dictates and looks around.
        if UserDefaults.standard.bool(forKey: "perform"), UserDefaults.standard.string(forKey: "over") == nil,
           let stage = UserDefaults.standard.string(forKey: "stage") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                MainWindowController.shared.show()
                try? await Task.sleep(for: .seconds(1.5))
                guard let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 800 }), let visible = window.screen?.visibleFrame else { return }
                window.setFrame(NSRect(x: visible.midX - 584, y: visible.midY - 380, width: 1168, height: 760), display: true)
                window.ignoresMouseEvents = true // no hover from a passing mouse
                let f = window.frame, top = NSScreen.screens[0].frame.maxY
                try? "\(f.minX) \(top - f.maxY) \(f.width) \(f.height)".write(toFile: stage, atomically: true, encoding: .utf8)
                while !FileManager.default.fileExists(atPath: stage + ".go") { try? await Task.sleep(for: .milliseconds(50)) }
                try? await Task.sleep(for: .seconds(1.8))
                await AppState.shared.perform("Um, so let's meet Thursday, uh, at three.", as: "So let's meet Thursday at three.") {
                    guard let pill = NSApp.windows.first(where: { $0 is NSPanel && $0.level == .statusBar && $0.isVisible }) else { return }
                    pill.setFrameOrigin(NSPoint(x: f.midX - pill.frame.width / 2, y: f.minY + 14))
                }
                try? await Task.sleep(for: .seconds(3.2))
                WindowModel.shared.page = .insights
                try? await Task.sleep(for: .seconds(4))
                WindowModel.shared.page = .home
                try? await Task.sleep(for: .seconds(4))
                NSApp.terminate(nil)
            }
        }
        // `--args -styleTest in.txt -styleOut out.txt`: each line through the clean-up, in every style.
        if let input = UserDefaults.standard.string(forKey: "styleTest"), let output = UserDefaults.standard.string(forKey: "styleOut") {
            Task {
                var report = "available: \(OnDevicePolish.isAvailable)\n"
                for line in ((try? String(contentsOfFile: input, encoding: .utf8)) ?? "").split(separator: "\n") {
                    report += "\nSAID \(line)\n"
                    for (style, app) in [(WritingStyle.message, "Messages"), (.email, "Mail"), (.notes, "Notes"), (.prompt, "Claude")] {
                        for _ in 1...2 {
                            let text = await Polish.run(String(line), provider: .onDevice, groqKey: "", style: style, vocabulary: [], app: app)
                            report += "\(style.rawValue): \(text ?? "(kept as said)")\n"
                        }
                    }
                    try? report.write(toFile: output, atomically: true, encoding: .utf8)
                }
                try? (report + "DONE").write(toFile: output, atomically: true, encoding: .utf8)
                await MainActor.run { NSApp.terminate(nil) }
            }
        }
        // `--args -windowShot out.png`: opens the main window, saves a picture of it, then quits.
        if let path = UserDefaults.standard.string(forKey: "windowShot") {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                MainWindowController.shared.show()
                try? await Task.sleep(for: .seconds(2.5))
                if let window = NSApp.windows.first(where: { $0.isVisible && $0.frame.width > 800 }), let image = Welcome.capture(window) {
                    try? NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                }
                NSApp.terminate(nil)
            }
        }
        // `--args -welcomeShots path/prefix -welcomeAt 1,3,6`: opens the welcome and saves what
        // the screen really shows at those seconds, then quits.
        if let prefix = UserDefaults.standard.string(forKey: "welcomeShots") {
            let times = (UserDefaults.standard.string(forKey: "welcomeAt") ?? "1,3,4,6").split(separator: ",").compactMap { Double($0) }
            Task { @MainActor in
                while !Welcome.shared.isOpen { try? await Task.sleep(for: .milliseconds(50)) }
                let start = Date()
                let next = UserDefaults.standard.double(forKey: "welcomeNext") // presses Get started then
                if next > 0 { Task { @MainActor in try? await Task.sleep(for: .seconds(next)); Welcome.shared.next() } }
                var shots: [(path: String, image: CGImage)] = [] // saved at the end, so saving never slows the motion
                for t in times {
                    try? await Task.sleep(for: .seconds(max(0, t - Date().timeIntervalSince(start))))
                    if let image = Welcome.shared.capture() { shots.append((String(format: "%@-%.3f.png", prefix, Date().timeIntervalSince(start)), image)) }
                }
                for shot in shots {
                    try? NSBitmapImageRep(cgImage: shot.image).representation(using: .png, properties: [:])?
                        .write(to: URL(fileURLWithPath: shot.path))
                }
                NSApp.terminate(nil)
            }
        }
        // `--args -liveTest in.wav -liveOut out.json`: plays a clip in real time and
        // records what the pill would be told, and when.
        if #available(macOS 26, *), let clip = UserDefaults.standard.string(forKey: "liveTest"),
           let output = UserDefaults.standard.string(forKey: "liveOut") {
            Task { @MainActor in
                var seen: [[Any]] = []
                var start = Date()
                if let live = await LiveTranscriber.start(language: "en", onText: { seen.append([Date().timeIntervalSince(start), $0]) }) {
                    let file = try? AVAudioFile(forReading: URL(fileURLWithPath: clip),
                                                commonFormat: .pcmFormatInt16, interleaved: true)
                    start = Date()
                    while let file, let chunk = AVAudioPCMBuffer(pcmFormat: AudioRecorder.format, frameCapacity: 1600),
                          (try? file.read(into: chunk, frameCount: 1600)) != nil, chunk.frameLength > 0 {
                        live.feed(chunk)
                        try? await Task.sleep(for: .milliseconds(100)) // real time
                    }
                    try? await Task.sleep(for: .seconds(1.5))
                    live.stop()
                }
                try? JSONSerialization.data(withJSONObject: seen).write(to: URL(fileURLWithPath: output))
                NSApp.terminate(nil)
            }
            return true
        }
        return false
    }
}
#endif
