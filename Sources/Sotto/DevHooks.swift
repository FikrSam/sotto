import AppKit
import AVFoundation

#if DEBUG
/// Development-only launch flags. None of this exists in release builds.
///
/// Previews:  -page <page>  -demo YES  -appearance light|dark  -pillHold YES
/// Tests (write a report, then quit):
///   -transcribeTest in.wav -transcribeOut out.txt   on-device transcription + Polish
///   -commandTest in.wav -commandOut out.txt         wake word + command
///   -recorderTest out.txt [-liveClip in.wav]        pre-roll and live words
enum DevHooks {
    /// Returns true when a test hook takes over the launch.
    @MainActor
    static func run() -> Bool {
        // `--args -appearance light|dark` previews one look regardless of the system.
        switch UserDefaults.standard.string(forKey: "appearance") {
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        default: break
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
                    let raw = try await OnDevice.transcribe(URL(fileURLWithPath: input), language: "en", vocabulary: ["Sotto"])
                    report += "heard: \(raw)\n"
                    if let instruction = Command.instruction(in: raw) {
                        report += "instruction: \(instruction)\n"
                        let edited = try await Command.run(instruction: instruction,
                                                           selection: "hey can u send me the file asap, thx",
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
        // `--args -recorderTest out.txt [-liveClip in.wav]`: checks pre-roll and live words.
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

                if #available(macOS 26, *), let clip = UserDefaults.standard.string(forKey: "liveClip") {
                    var seen: [String] = []
                    if let live = await LiveTranscriber.start(language: "en", onText: { seen.append($0) }) {
                        let file = try? AVAudioFile(forReading: URL(fileURLWithPath: clip),
                                                    commonFormat: .pcmFormatInt16, interleaved: true)
                        while let file, let chunk = AVAudioPCMBuffer(pcmFormat: AudioRecorder.format, frameCapacity: 1600),
                              (try? file.read(into: chunk, frameCount: 1600)) != nil, chunk.frameLength > 0 {
                            live.feed(chunk)
                            try? await Task.sleep(for: .milliseconds(100)) // real time
                        }
                        try? await Task.sleep(for: .seconds(1.5))
                        live.stop()
                        report += "live updates: \(seen.count)\nlive first: \(seen.first ?? "")\nlive last: \(seen.last ?? "")\n"
                    } else { report += "live: unavailable\n" }
                }
                try? report.write(toFile: output, atomically: true, encoding: .utf8)
                NSApp.terminate(nil)
            }
            return true
        }
        return false
    }
}
#endif
