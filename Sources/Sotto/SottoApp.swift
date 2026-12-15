import AppKit
import SwiftUI

@main
struct SottoApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var app = AppState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuBarMenu().environmentObject(app)
        } label: {
            Image(nsImage: SottoMark.menuBarImage())
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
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
                        let text = try await OnDevice.transcribe(URL(fileURLWithPath: input), language: "en",
                                                                 vocabulary: ["Sotto"])
                        report += "text: \(text)\n"
                        if OnDevicePolish.isAvailable {
                            let polished = try await OnDevicePolish.respond(
                                system: Polisher.systemPrompt(style: .clean, vocabulary: ["Sotto"]),
                                user: Polisher.userPrompt(text))
                            report += "polished: \(polished)\n"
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
            return
        }
        MainActor.assumeIsolated { AppState.shared.boot() }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        MainActor.assumeIsolated { MainWindowController.shared.show() }
        return true
    }
}

private struct MenuBarMenu: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        if app.isReady {
            Text("Hold \(app.talkKey.label) to talk")
        } else {
            Button("Finish setup…") { MainWindowController.shared.show() }
        }

        if !app.history.isEmpty {
            Divider()
            Text("Copy recent")
            ForEach(app.history.prefix(3)) { item in
                Button(Self.preview(item.text)) { Paster.copy(item.text) }
            }
        }

        Divider()
        Button("Open Sotto") { MainWindowController.shared.show() }
            .keyboardShortcut(",")
        Button("Quit Sotto") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }

    private static func preview(_ text: String) -> String {
        let line = text.replacingOccurrences(of: "\n", with: " ")
        return line.count > 42 ? String(line.prefix(40)) + "…" : line
    }
}
