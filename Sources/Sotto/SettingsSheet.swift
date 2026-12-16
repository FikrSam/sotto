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
                SectionLabel("Settings").padding(.leading, 12).padding(.bottom, 10)
                ForEach(SettingsSection.allCases) { section in
                    let selected = model.settingsSection == section
                    Button { model.settingsSection = section } label: {
                        HStack(spacing: 11) {
                            Icon(section.icon, size: 16).frame(width: 18)
                            Text(section.title).font(.app(14))
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selected ? .primary : .secondary)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(RoundedRectangle(cornerRadius: Radius.inner, style: .circular)
                            .fill(Color.primary.opacity(selected ? 0.09 : 0)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
                Text("Sotto \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")")
                    .font(.app(12))
                    .foregroundStyle(.tertiary)
                    .padding(.leading, 12)
            }
            .padding(16)
            .frame(width: 228)
            .frame(maxHeight: .infinity)
            .background(Color.wash)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text(model.settingsSection.title).font(.app(26, .semibold))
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
            Button { dismiss() } label: {
                Icon("close", size: 18).foregroundStyle(.secondary).frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close")
            .padding(14)
        }
        .tint(Color.control)
    }
}

/// One setting: title and a short description on the left, its control on the right.
struct SettingRow<Trailing: View>: View {
    let title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 20) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.app(14.5, .medium))
                if let detail {
                    Text(detail).font(.app(13)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            trailing
        }
        .padding(.vertical, 16)
    }
}

/// A card of setting rows with dividers between them.
struct SettingsGroup<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Card(padding: 0) {
            VStack(spacing: 0) { content }.padding(.horizontal, 22)
        }
    }
}

private struct GeneralSettings: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.handsFree) private var handsFree = true
    @AppStorage(Prefs.sounds) private var sounds = true
    @AppStorage(Prefs.language) private var language = "auto"
    @AppStorage(Prefs.theme) private var theme = AppTheme.system.rawValue

    var body: some View {
        SettingsGroup {
            SettingRow(title: "Appearance", detail: "Match your Mac, or always light or dark.") {
                SegmentedControl(options: AppTheme.allCases.map { ($0.rawValue, $0.title) }, selection: $theme)
            }
            RowDivider()
            SettingRow(title: "Talk key", detail: "Hold it to talk, let go to paste. Click to set any key or combination.") {
                ShortcutRecorder()
            }
            RowDivider()
            SettingRow(title: "Hands-free", detail: "Double-tap the key to keep listening. Tap again to stop.") {
                Toggle("", isOn: $handsFree).labelsHidden().toggleStyle(MonoSwitch())
            }
            RowDivider()
            SettingRow(title: "Language", detail: "Auto-detect works for most people.") {
                MenuPicker(options: Prefs.languages.map { ($0.code, $0.name) }, selection: $language)
            }
            RowDivider()
            SettingRow(title: "Sounds", detail: "A soft tick when Sotto starts and stops listening.") {
                Toggle("", isOn: $sounds).labelsHidden().toggleStyle(MonoSwitch())
            }
        }
        // The on-device model is per language.
        .onChange(of: language) { Task { await app.refreshOnDevice() } }
        .onChange(of: theme) { AppTheme.apply(AppTheme(rawValue: theme) ?? .system) }
    }
}

private struct SystemSettings: View {
    @EnvironmentObject var app: AppState
    @AppStorage(Prefs.liveWords) private var liveWords = false
    @AppStorage(Prefs.commands) private var commands = true

    var body: some View {
        SettingsGroup {
            SettingRow(title: "Open at login") {
                Toggle("", isOn: Binding(get: { app.launchAtLogin }, set: { app.launchAtLogin = $0 }))
                    .labelsHidden().toggleStyle(MonoSwitch())
            }
            RowDivider()
            SettingRow(title: "Voice commands", detail: "Say “Sotto, make this more formal” to rewrite selected text.") {
                Toggle("", isOn: $commands).labelsHidden().toggleStyle(MonoSwitch())
            }
            RowDivider()
            SettingRow(title: "Instant start", detail: "Keeps the mic ready so nothing is cut off. macOS shows the mic dot the whole time.") {
                Toggle("", isOn: Binding(get: { Prefs.bool(Prefs.instantStart) }, set: { app.setInstantStart($0) }))
                    .labelsHidden().toggleStyle(MonoSwitch())
            }
            RowDivider()
            SettingRow(title: "Show words while speaking", detail: "Shows your words in the pill as you talk.") {
                Toggle("", isOn: $liveWords).labelsHidden().toggleStyle(MonoSwitch())
                    .disabled(app.onDeviceState != .installed)
            }
        }
    }
}

private struct PrivacySettings: View {
    @EnvironmentObject var app: AppState
    @State private var confirmClear = false

    var body: some View {
        SettingsGroup {
            SettingRow(title: "History", detail: "Your dictations stay on this Mac. Export saves them as a JSON file.") {
                HStack(spacing: 8) {
                    Button("Export…") { app.exportHistory() }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(app.history.isEmpty)
                    Button("Clear…") { confirmClear = true }
                        .buttonStyle(QuietButtonStyle())
                        .disabled(app.history.isEmpty)
                }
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
            SettingRow(title: "Sotto", detail: "Free, open-source dictation for Mac. MIT License.") {
                Button("View source") {
                    if let url = URL(string: "https://github.com/FikrSam/sotto") { NSWorkspace.shared.open(url) }
                }
                .buttonStyle(QuietButtonStyle())
            }
            RowDivider()
            SettingRow(title: "Icons", detail: "SF Symbols, by Apple.") { EmptyView() }
            RowDivider()
            SettingRow(title: "Speech models",
                       detail: "Parakeet TDT v3 by NVIDIA, CC-BY-4.0, run with FluidAudio (Apache 2.0). Whisper by OpenAI, MIT, run with WhisperKit by Argmax (MIT).") { EmptyView() }
        }
    }
}
