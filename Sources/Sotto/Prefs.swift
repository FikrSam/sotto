import AppKit
import Security

enum TalkKey: String, CaseIterable, Identifiable {
    case fn, rightOption, rightCommand, rightControl

    var id: String { rawValue }

    var label: String {
        switch self {
        case .fn: return "fn"
        case .rightOption: return "Right ⌥"
        case .rightCommand: return "Right ⌘"
        case .rightControl: return "Right ⌃"
        }
    }

    var keyCode: UInt16 {
        switch self {
        case .fn: return 63
        case .rightOption: return 61
        case .rightCommand: return 54
        case .rightControl: return 62
        }
    }

    /// Uses device-specific modifier bits so the left-hand key doesn't count.
    func isDown(_ flags: NSEvent.ModifierFlags) -> Bool {
        switch self {
        case .fn: return flags.contains(.function)
        case .rightOption: return flags.rawValue & 0x40 != 0
        case .rightCommand: return flags.rawValue & 0x10 != 0
        case .rightControl: return flags.rawValue & 0x2000 != 0
        }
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
    static let talkKey = "talkKey"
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

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            talkKey: TalkKey.fn.rawValue,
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
        ])
    }

    static var currentTalkKey: TalkKey {
        TalkKey(rawValue: UserDefaults.standard.string(forKey: talkKey) ?? "") ?? .fn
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
