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
struct PerAppCard: View {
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

    var body: some View {
        Card(padding: 14) {
            VStack(spacing: 0) {
                CardRow(title: "Match the app",
                        info: "Uses a style for the app you're dictating into, like Email in Mail or AI prompt in Cursor. Other apps use the style above.") {
                    Toggle("", isOn: $match).labelsHidden().toggleStyle(.switch)
                }
                if match {
                    ForEach(installed, id: \.self) { id in
                        RowDivider()
                        row(id)
                    }
                    RowDivider()
                    HStack {
                        Spacer()
                        Menu("Add app") {
                            ForEach(addable, id: \.processIdentifier) { app in
                                Button(app.localizedName ?? app.bundleIdentifier ?? "App") {
                                    if let id = app.bundleIdentifier { set(id, .clean) }
                                }
                            }
                        }
                        .menuStyle(.button)
                        .buttonStyle(QuietButtonStyle())
                        .fixedSize()
                    }
                    .frame(minHeight: 46)
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private func row(_ id: String) -> some View {
        HStack(spacing: 10) {
            if let url = AppStyles.appURL(id) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                    .resizable()
                    .frame(width: 22, height: 22)
            }
            Text(AppStyles.name(id)).font(.system(size: 14))
            Spacer()
            Picker("", selection: Binding(get: { rules[id] ?? .clean }, set: { set(id, $0) })) {
                ForEach(WritingStyle.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            Button { remove(id) } label: {
                Icon("close", size: 14).foregroundStyle(.tertiary)
            }
            .buttonStyle(.plain)
            .help("Remove")
        }
        .frame(minHeight: 44)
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
