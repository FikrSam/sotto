import AppKit
import SwiftUI

/// Picks the writing style from the app you're dictating into.
enum AppStyles {
    static let rulesKey = "appStyles"
    static let matchKey = "matchApp"

    /// Sensible starting points; only installed apps are shown.
    static let builtIn: [String: WritingStyle] = [
        "com.apple.mail": .email,
        "com.microsoft.Outlook": .email,
        "com.readdle.smartemail-Mac": .email,
        "com.tinyspeck.slackmacgap": .message,
        "com.apple.MobileSMS": .message,
        "net.whatsapp.WhatsApp": .message,
        "ru.keepcoder.Telegram": .message,
        "org.telegram.desktop": .message,
        "com.hnc.Discord": .message,
        "com.todesktop.230313mzl4w4u92": .prompt, // Cursor
        "com.microsoft.VSCode": .prompt,
        "dev.zed.Zed": .prompt,
        "com.apple.Terminal": .prompt,
        "com.googlecode.iterm2": .prompt,
        "com.anthropic.claudefordesktop": .prompt,
        "com.openai.chat": .prompt,
        "com.apple.Notes": .notes,
        "md.obsidian": .notes,
    ]

    static var rules: [String: WritingStyle] {
        get {
            guard let stored = UserDefaults.standard.dictionary(forKey: rulesKey) as? [String: String] else {
                return builtIn
            }
            return stored.compactMapValues(WritingStyle.init(rawValue:))
        }
        set {
            UserDefaults.standard.set(newValue.mapValues(\.rawValue), forKey: rulesKey)
        }
    }

    /// The style for a dictation into `bundleID`, falling back to the chosen one.
    static func style(for bundleID: String?) -> WritingStyle {
        guard Prefs.bool(matchKey), let bundleID, let style = rules[bundleID] else {
            return Prefs.currentStyle
        }
        return style
    }

    static func appURL(_ bundleID: String) -> URL? {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    static func name(_ bundleID: String) -> String {
        guard let url = appURL(bundleID) else { return bundleID }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }
}

/// Style page card: per-app rules.
struct PerAppStyles: View {
    @AppStorage(AppStyles.matchKey) private var match = true
    @State private var rules = AppStyles.rules

    private var installed: [String] {
        rules.keys.filter { AppStyles.appURL($0) != nil }
            .sorted { AppStyles.name($0).localizedCaseInsensitiveCompare(AppStyles.name($1)) == .orderedAscending }
    }

    private var addable: [NSRunningApplication] {
        let seen = Set(rules.keys)
        var unique: [String: NSRunningApplication] = [:]
        for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
            guard let id = app.bundleIdentifier, !seen.contains(id), id != Bundle.main.bundleIdentifier else { continue }
            unique[id] = app
        }
        return unique.values.sorted { ($0.localizedName ?? "") < ($1.localizedName ?? "") }
    }

    @Environment(\.roomy) private var roomy

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                InfoLabel("Match the app",
                          info: "Uses a style for the app you're dictating into, like Email in Mail or AI prompt in Cursor. Other apps use the voice above.")
                    .font(.app(roomy ? 18 : 16, .semibold))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Toggle("Match the app", isOn: $match).labelsHidden().toggleStyle(MonoSwitch())
            }
            if match {
                LazyVGrid(columns: StylePage.columns(5), spacing: 12) {
                    ForEach(installed, id: \.self) { id in
                        AppTile(id: id, style: Binding(get: { rules[id] ?? .clean }, set: { set(id, $0) })) { remove(id) }
                    }
                    addTile
                }
            }
        }
    }

    private var addTile: some View {
        Menu {
            ForEach(addable, id: \.processIdentifier) { app in
                Button(app.localizedName ?? app.bundleIdentifier ?? "App") {
                    if let id = app.bundleIdentifier { set(id, .clean) }
                }
            }
        } label: {
            Icon("add", size: 22)
                .foregroundStyle(Color.soft)
                .frame(maxWidth: .infinity, minHeight: roomy ? 136 : 104)
                .background(RoundedRectangle(cornerRadius: Radius.container, style: .circular).fill(Color.well))
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .help("Add app")
        .accessibilityLabel("Add app")
    }

    private func set(_ id: String, _ style: WritingStyle) {
        rules[id] = style
        AppStyles.rules = rules
    }

    private func remove(_ id: String) {
        rules[id] = nil
        AppStyles.rules = rules
    }
}

/// One app and the style it gets. Click to change the style or remove the app.
private struct AppTile: View {
    let id: String
    @Binding var style: WritingStyle
    let remove: () -> Void

    @Environment(\.roomy) private var roomy

    var body: some View {
        Menu {
            Picker("Style", selection: $style) {
                ForEach(WritingStyle.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.inline)
            Divider()
            Button("Remove", role: .destructive, action: remove)
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    if let url = AppStyles.appURL(id) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                            .resizable()
                            .frame(width: 28, height: 28)
                            .padding(-2) // app icons carry their own margin
                    }
                    Spacer()
                    Icon(style.icon, size: 16).foregroundStyle(Color.accent)
                }
                Spacer(minLength: 12)
                Text(AppStyles.name(id)).font(.app(14, .medium)).foregroundStyle(Color.text)
                Text(style.title).font(.app(12)).foregroundStyle(Color.soft).padding(.top, 2)
            }
            .lineLimit(1)
            .padding(roomy ? 18 : 14)
            .frame(maxWidth: .infinity, minHeight: roomy ? 136 : 104, alignment: .leading)
            .lifted()
            .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .accessibilityLabel("\(AppStyles.name(id)), \(style.title)")
    }
}
