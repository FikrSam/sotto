import SwiftUI

// Sotto's own controls: flat, monochrome, modern. Used instead of the stock
// macOS switch, segmented control and pop-up button.

/// A pill switch. On: ink (light mode) or white (dark mode). Off: soft grey.
struct MonoSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                Capsule()
                    .fill(configuration.isOn ? Color.brand : Color.primary.opacity(0.16))
                Circle()
                    .fill(configuration.isOn ? Color.onBrand : Color.knob)
                    .padding(2.5)
            }
            .frame(width: 38, height: 22)
            .animation(.spring(duration: 0.25, bounce: 0.2), value: configuration.isOn)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

/// Segmented choice with a selection that slides.
struct SegmentedControl<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Namespace private var slide

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button { selection = option.value } label: {
                    Text(option.title)
                        .font(.app(12.5, .medium))
                        .foregroundStyle(selected ? Color.primary : Color.secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 26)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: 6, style: .circular)
                                    .fill(Color.segment)
                                    .matchedGeometryEffect(id: "selection", in: slide)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(3)
        .background(RoundedRectangle(cornerRadius: 8, style: .circular).fill(Color.well))
        .animation(.spring(duration: 0.28, bounce: 0.15), value: selection)
    }
}

/// A clean dropdown: the current value and a small chevron.
struct MenuPicker<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value

    private var current: String { options.first { $0.value == selection }?.title ?? "" }

    var body: some View {
        Menu {
            ForEach(options, id: \.value) { option in
                Button {
                    selection = option.value
                } label: {
                    if option.value == selection {
                        Label(option.title, systemImage: "checkmark")
                    } else {
                        Text(option.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(current).font(.app(13, .medium))
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular).fill(Color.well))
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }
}

extension Color {
    /// Switch knob when off.
    static let knob = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 0.85, alpha: 1) : .white
    })
    /// The selected segment.
    static let segment = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? NSColor(white: 1, alpha: 0.14) : .white
    })
}

/// Click, then press the keys you want to hold to talk.
struct ShortcutRecorder: View {
    @EnvironmentObject var app: AppState
    @State private var recording = false
    @State private var monitor: Any?
    @State private var held: [ModKey] = []
    @State private var peak: [ModKey] = []
    @State private var warning: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 8) {
                Button { recording ? stop() : start() } label: {
                    HStack(spacing: 5) {
                        if recording {
                            Text(held.isEmpty ? "Press keys…" : held.map(\.symbol).joined(separator: " "))
                                .font(.app(13, .medium))
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(app.shortcut.parts, id: \.self) { Keycap(label: $0, size: 12) }
                        }
                    }
                    .padding(.horizontal, 10)
                    .frame(minWidth: 130, minHeight: 32)
                    .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                        .fill(recording ? Color.primary.opacity(0.12) : Color.well))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(recording ? "Recording shortcut. Press keys." : "Talk key: \(app.shortcut.display). Click to change.")

                if !recording && app.shortcut != .fn {
                    Button("Reset") { app.setShortcut(.fn) }.buttonStyle(QuietButtonStyle())
                }
            }
            if let warning {
                Text(warning).font(.app(11.5)).foregroundStyle(.secondary)
            }
        }
        .onDisappear { if recording { stop() } }
    }

    private func start() {
        warning = nil
        held = []
        peak = []
        recording = true
        app.pauseHotkey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { event in
            handle(event)
            return nil // keep these keys away from the rest of the window
        }
    }

    private func handle(_ event: NSEvent) {
        let mods = ModKey.held(in: UInt64(event.modifierFlags.rawValue))
        if event.type == .flagsChanged {
            held = mods
            if mods.count > peak.count { peak = mods }
            if mods.isEmpty, !peak.isEmpty { commit(Shortcut(mods: peak)) }
            return
        }
        // A normal key.
        if event.keyCode == 53, mods.isEmpty { stop(); return } // esc cancels
        let keyMods = mods.filter { $0 != .fn || peak.contains(.fn) } // fn rides along on F-keys
        guard !keyMods.isEmpty || Shortcut.usableAlone(event.keyCode) else {
            warning = "Add a modifier, like ⌥ \(Shortcut.name(for: event.keyCode, characters: event.charactersIgnoringModifiers))"
            return
        }
        commit(Shortcut(mods: keyMods, key: event.keyCode,
                        keyName: Shortcut.name(for: event.keyCode, characters: event.charactersIgnoringModifiers)))
    }

    private func commit(_ shortcut: Shortcut) {
        stop()
        app.setShortcut(shortcut)
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
        held = []
        peak = []
        app.resumeHotkey()
    }
}
