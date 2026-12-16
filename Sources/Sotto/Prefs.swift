import AppKit
import Security

/// Sotto's own light/dark choice, independent of the Mac's.
enum AppTheme: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// nil follows the Mac's setting.
    var appearance: NSAppearance? {
        switch self {
        case .system: return nil
        case .light: return NSAppearance(named: .aqua)
        case .dark: return NSAppearance(named: .darkAqua)
        }
    }

    static var current: AppTheme {
        AppTheme(rawValue: UserDefaults.standard.string(forKey: Prefs.theme) ?? "") ?? .system
    }

    /// Applies to every Sotto window and menu at once.
    static func apply(_ theme: AppTheme = .current) {
        #if DEBUG
        // `--args -appearance light|dark` (DevHooks) wins in debug builds.
        if UserDefaults.standard.string(forKey: "appearance") != nil { return }
        #endif
        NSApp.appearance = theme.appearance
    }
}

enum WritingStyle: String, CaseIterable, Identifiable {
    case clean, message, email, prompt, notes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clean: return "Clean"
        case .message: return "Message"
        case .email: return "Email"
        case .prompt: return "AI prompt"
        case .notes: return "Notes"
        }
    }

    /// Solar icon name.
    var icon: String {
        switch self {
        case .clean: return "sparkles"
        case .message: return "chat"
        case .email: return "mail"
        case .prompt: return "code"
        case .notes: return "notes"
        }
    }

    var instruction: String {
        switch self {
        case .clean:
            return "Keep the speaker's own tone. Light touch: fix only what reads as spoken rather than written."
        case .message:
            return "Casual chat message. Short, relaxed, lowercase is fine if the speaker sounds casual. No sign-off."
        case .email:
            return "A clear, friendly email body. Use paragraphs. Add a greeting or sign-off only if the speaker said one."
        case .prompt:
            return "A precise instruction for an AI assistant. Keep every requirement, name and technical term exactly. Use a numbered list for separate steps."
        case .notes:
            return "Concise notes. Bullet points, fragments are fine, drop filler sentences."
        }
    }
}

enum Prefs {
    static let handsFree = "handsFree"
    static let sounds = "sounds"
    static let polish = "polish" // before clean-up levels; read once to migrate
    static let cleanup = "cleanup"
    static let style = "style"
    static let language = "language"
    static let fnReady = "fnReady"
    static let provider = "provider"
    static let fallback = "fallbackOnDevice"
    static let instantStart = "instantStart"
    static let liveWords = "liveWords"
    static let commands = "voiceCommands"
    static let theme = "theme"
    static let whisperSize = "whisperSize"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            handsFree: true,
            sounds: true,
            polish: true,
            style: WritingStyle.clean.rawValue,
            language: "auto",
            fnReady: false,
            provider: (OnDevice.isSupported ? Provider.onDevice : Provider.groq).rawValue,
            fallback: true,
            instantStart: false,
            AppStyles.matchKey: true,
            liveWords: false,
            commands: true,
            theme: AppTheme.system.rawValue,
        ])
    }


    /// None, Light or Medium. Older installs that had Polish off start at None.
    static var currentCleanup: Cleanup {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: cleanup), let level = Cleanup(rawValue: raw) { return level }
        return d.object(forKey: polish) as? Bool == false ? .none : .light
    }

    static var currentStyle: WritingStyle {
        WritingStyle(rawValue: UserDefaults.standard.string(forKey: style) ?? "") ?? .clean
    }

    static func bool(_ key: String) -> Bool { UserDefaults.standard.bool(forKey: key) }
    static func string(_ key: String) -> String { UserDefaults.standard.string(forKey: key) ?? "" }

    static let languages: [(code: String, name: String)] = [
        ("auto", "Auto-detect"), ("en", "English"), ("es", "Spanish"), ("fr", "French"),
        ("de", "German"), ("it", "Italian"), ("pt", "Portuguese"), ("nl", "Dutch"),
        ("ru", "Russian"), ("tr", "Turkish"), ("ar", "Arabic"), ("am", "Amharic"),
        ("hi", "Hindi"), ("ja", "Japanese"), ("ko", "Korean"), ("zh", "Chinese"),
    ]
}

/// Stores provider API keys in the login keychain.
enum Keychain {
    private static let service = "app.sotto.mac"

    private static func base(_ account: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func read(_ account: String) -> String? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ value: String, account: String) {
        SecItemDelete(base(account) as CFDictionary)
        guard !value.isEmpty else { return }
        var attrs = base(account)
        attrs[kSecValueData as String] = Data(value.utf8)
        attrs[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(attrs as CFDictionary, nil)
    }
}
