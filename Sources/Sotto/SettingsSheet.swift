import AppKit
import SwiftUI

enum SettingsSection: String, CaseIterable, Identifiable {
    case general, system, speech, privacy, about
    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: return "General"
        case .system: return "System"
        case .speech: return "Speech"
        case .privacy: return "Data and Privacy"
        case .about: return "About"
        }
    }

    var icon: String {
        switch self {
        case .general: return "settings"
        case .system: return "laptop"
        case .speech: return "microphone"
        case .privacy: return "privacy"
        case .about: return "info"
        }
    }
}

/// Settings as a sheet over the window, with its own sections (⌘,).
struct SettingsSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var model = WindowModel.shared

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Settings").font(.app(16, .semibold)).padding(.leading, 12).padding(.bottom, 14)
                ForEach(SettingsSection.allCases) { section in
                    let selected = model.settingsSection == section
                    Button { model.settingsSection = section } label: {
                        HStack(spacing: 11) {
                            Icon(section.icon, size: 16, filled: selected).frame(width: 18)
                                .foregroundStyle(selected ? Color.accent : Color.soft)
                            Text(section.title).font(.app(14))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selected ? Color.text : Color.soft)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                            .fill(Color.soft.opacity(selected ? 0.18 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("Sotto \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(.app(12))
                    .foregroundStyle(Color.faint)
                    .padding(.leading, 12)
            }
            .padding(16)
            .frame(width: 228)
            .frame(maxHeight: .infinity)
            .background(Color.sidebar)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(model.settingsSection.title).font(.app(28, .semibold))
                    switch model.settingsSection {
                    case .general: GeneralSettings()
                    case .system: SystemSettings()
                    case .speech: SpeechPage(showsHeader: false)
                    case .privacy: PrivacySettings()
                    case .about: AboutSettings()
                    }
                }
                .padding(.horizontal, 36)
                .padding(.vertical, 32)
                .frame(maxWidth: .infinity, alignment: .leading)
                .subtleScrollbars()
            }
            .background(Color.sheet)
        }
        .frame(width: 880, height: 620)
        .overlay(alignment: .topTrailing) {
            IconButton("close", "Close", size: 16) { dismiss() }
                .keyboardShortcut(.cancelAction)
            .padding(14)
        }
        .foregroundStyle(Color.text)
        .tint(Color.accent)
    }
}

/// One setting: icon and name on the left, its control on the right. The
/// explanation shows up when you point at the row.
struct SettingRow<Trailing: View>: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            if let icon { Icon(icon, size: 18).foregroundStyle(Color.soft).frame(width: 20) }
            InfoLabel(title, info: detail, revealed: hover).font(.app(14, .medium))
            Spacer()
            trailing
        }
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
    }
}

/// Setting rows, held together.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ListBox { content }
    }
}

// MARK: Tiles

/// Every settings tile: icon in one corner, its control in the other, the name
/// below. The note shows up when you point at it.
private struct SettingTile<Control: View>: View {
    let icon: String
    let title: String
    var info: String? = nil
    var on = false
    @ViewBuilder var control: Control
    @State private var hover = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 8) {
                Icon(icon, size: 22, filled: on).foregroundStyle(on ? Color.accent : Color.text)
                Spacer(minLength: 8)
                control
            }
            Spacer(minLength: 16)
            HStack(spacing: 6) {
                Text(title).font(.app(16, .semibold)).lineLimit(1)
                if let info { InfoTip(info).opacity(hover ? 1 : 0).accessibilityHidden(true) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
        .choice(selected: on, fill: .card)
        .contentShape(Rectangle())
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
        .animation(.spring(duration: 0.25), value: on)
    }
}

/// A setting you turn on or off by clicking anywhere on its tile.
private struct ToggleTile: View {
    let icon: String
    let title: String
    var info: String? = nil
    @Binding var isOn: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button { isOn.toggle() } label: {
            SettingTile(icon: icon, title: title, info: info, on: isOn) { SwitchShape(on: isOn) }
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityRepresentation { Toggle(title, isOn: $isOn) }
        .accessibilityHint(info ?? "")
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.handsFree) private var handsFree = true
    @AppStorage(Prefs.sounds) private var sounds = true
    @AppStorage(Prefs.theme) private var theme = AppTheme.system.rawValue

    var body: some View {
        VStack(alignment: .leading, spacing: 36) {
            PageSection("Appearance") {
                LazyVGrid(columns: StylePage.columns(3), spacing: 12) {
                    ForEach(AppTheme.allCases) { option in
                        let selected = theme == option.rawValue
                        Button { theme = option.rawValue } label: {
                            SettingTile(icon: option.icon, title: option.title, on: selected) { EmptyView() }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            PageSection("Dictation") {
                LazyVGrid(columns: StylePage.columns(2), spacing: 12) {
                    SettingTile(icon: "keyboard", title: "Talk key",
                                info: "Hold it to talk, let go to paste. Click the key to set any key or combination.") {
                        ShortcutRecorder()
                    }
                    SettingTile(icon: "languages", title: "Languages",
                                info: "Sotto listens only for the languages you speak.") {
                        LanguagesButton()
                    }
                    ToggleTile(icon: "handsfree", title: "Hands-free",
                               info: "Double-tap the key to keep listening. Tap again to stop.", isOn: $handsFree)
                    ToggleTile(icon: "sound", title: "Sounds",
                               info: "A soft tick when Sotto starts and stops listening.", isOn: $sounds)
                }
            }
        }
        .onChange(of: theme) { AppTheme.apply(AppTheme(rawValue: theme) ?? .system) }
    }
}

private struct SystemSettings: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.liveWords) private var liveWords = false
    @AppStorage(Prefs.commands) private var commands = true

    var body: some View {
        LazyVGrid(columns: StylePage.columns(2), spacing: 12) {
            ToggleTile(icon: "power", title: "Open at login",
                       isOn: Binding(get: { app.launchAtLogin }, set: { app.launchAtLogin = $0 }))
            ToggleTile(icon: "command", title: "Voice commands",
                       info: "Say “Sotto, make this more formal” to rewrite selected text.", isOn: $commands)
            ToggleTile(icon: "instant", title: "Instant start",
                       info: "Keeps the mic ready so nothing is cut off. macOS shows the mic dot the whole time.",
                       isOn: Binding(get: { Prefs.bool(Prefs.instantStart) }, set: { app.setInstantStart($0) }))
            ToggleTile(icon: "captions", title: "Live words",
                       info: "Shows your words in the pill as you talk. Needs Apple's speech model.", isOn: $liveWords)
                .disabled(app.onDeviceState != .installed)
        }
    }
}

private struct PrivacySettings: View {
    @EnvironmentObject var app: AppState
    @State private var confirmClear = false

    var body: some View {
        SettingsGroup {
            SettingRow(icon: "history", title: "History", detail: "Your dictations stay on this Mac. Export saves them as a JSON file.") {
                HStack(spacing: 8) {
                    IconButton("export", "Export history", kind: .quiet) { app.exportHistory() }
                    IconButton("trash", "Clear history", kind: .quiet) { confirmClear = true }
                }
                .disabled(app.history.isEmpty)
            }
        }
        .confirmationDialog("Clear all history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { app.clearHistory() }
        } message: {
            Text("This deletes every dictation on this Mac and resets your stats. It can't be undone.")
        }
    }
}

private struct AboutSettings: View {
    var body: some View {
        SettingsGroup {
            HStack(spacing: 14) {
                SottoMarkShape().fill(Color.accent).frame(width: 30, height: 28)
                Text("Sotto").font(.app(22, .semibold))
                Spacer()
                IconButton("play", "Play the welcome again", kind: .quiet) {
                    WindowModel.shared.showSettings = false
                    Welcome.shared.show(replay: true)
                }
                IconButton("external", "View source on GitHub", kind: .quiet) {
                    if let url = URL(string: "https://github.com/FikrSam/sotto") { NSWorkspace.shared.open(url) }
                }
            }
            .padding(.vertical, 20)
            VStack(alignment: .leading, spacing: 10) {
                credit("Sotto", "MIT License")
                credit("Parakeet TDT v3", "NVIDIA, CC-BY-4.0")
                credit("FluidAudio", "Fluid Inference, Apache 2.0")
                credit("Whisper", "OpenAI, MIT")
                credit("WhisperKit", "Argmax, MIT")
                credit("Plus Jakarta Sans", "Tokotype, OFL")
                credit("Geist Mono", "Vercel, OFL")
                credit("SF Symbols", "Apple")
            }
            .padding(.vertical, 18)
        }
    }

    private func credit(_ name: String, _ by: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            Text(by).foregroundStyle(Color.soft)
        }
        .font(.app(13))
    }
}
