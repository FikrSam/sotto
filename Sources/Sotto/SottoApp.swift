import AppKit
import AVFoundation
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
        #if DEBUG
        if MainActor.assumeIsolated({ DevHooks.run() }) { return } // a test hook took over
        #endif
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
            Text("Hold \(app.shortcut.display) to talk")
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
