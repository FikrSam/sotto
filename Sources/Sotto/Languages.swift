import Foundation

/// The languages you speak. Engines only choose among these, so a few words
/// never come out as a language you don't use. The first is your main one.
enum Languages {
    /// Languages Sotto offers (Whisper's codes), by English name.
    static let all: [(code: String, name: String)] = [
        ("af", "Afrikaans"), ("am", "Amharic"), ("ar", "Arabic"), ("bn", "Bengali"), ("bg", "Bulgarian"),
        ("ca", "Catalan"), ("zh", "Chinese"), ("hr", "Croatian"), ("cs", "Czech"), ("da", "Danish"),
        ("nl", "Dutch"), ("en", "English"), ("et", "Estonian"), ("tl", "Filipino"), ("fi", "Finnish"),
        ("fr", "French"), ("de", "German"), ("el", "Greek"), ("gu", "Gujarati"), ("ha", "Hausa"),
        ("he", "Hebrew"), ("hi", "Hindi"), ("hu", "Hungarian"), ("id", "Indonesian"), ("it", "Italian"),
        ("ja", "Japanese"), ("kn", "Kannada"), ("ko", "Korean"), ("lv", "Latvian"), ("lt", "Lithuanian"),
        ("ms", "Malay"), ("ml", "Malayalam"), ("mr", "Marathi"), ("no", "Norwegian"), ("fa", "Persian"),
        ("pl", "Polish"), ("pt", "Portuguese"), ("pa", "Punjabi"), ("ro", "Romanian"), ("ru", "Russian"),
        ("sr", "Serbian"), ("sk", "Slovak"), ("sl", "Slovenian"), ("so", "Somali"), ("es", "Spanish"),
        ("sw", "Swahili"), ("sv", "Swedish"), ("ta", "Tamil"), ("te", "Telugu"), ("th", "Thai"),
        ("tr", "Turkish"), ("uk", "Ukrainian"), ("ur", "Urdu"), ("vi", "Vietnamese"), ("cy", "Welsh"),
        ("yo", "Yoruba"),
    ]

    static func name(_ code: String) -> String {
        all.first { $0.code == code }?.name
            ?? Locale(identifier: "en").localizedString(forLanguageCode: code) ?? code
    }

    private static let key = "spokenLanguages"
    private static let confirmedKey = "languagesConfirmed"

    /// Never empty. The first is the main language.
    static var chosen: [String] {
        let d = UserDefaults.standard
        if let saved = d.stringArray(forKey: key), !saved.isEmpty { return saved }
        return defaults(old: d.string(forKey: "language"))
    }

    static var main: String { chosen[0] }

    static func save(_ codes: [String]) {
        guard !codes.isEmpty else { return }
        UserDefaults.standard.set(codes, forKey: key)
    }

    /// Picked on the Setup page (or in Settings).
    static var confirmed: Bool {
        get { UserDefaults.standard.bool(forKey: confirmedKey) }
        set { UserDefaults.standard.set(newValue, forKey: confirmedKey) }
    }

    /// English, plus your Mac's language when that's another one. Before this
    /// list there was one setting, "Auto-detect" or a single language.
    static func defaults(old: String?, macLanguage: String? = Locale.current.language.languageCode?.identifier) -> [String] {
        if let old, old != "auto", !old.isEmpty { return [old] }
        var codes = ["en"]
        if let mac = macLanguage, mac != "en", all.contains(where: { $0.code == mac }) { codes.append(mac) }
        return codes
    }

    /// "English" · "English and Amharic" · "English, Amharic and French"
    static func summary(_ codes: [String]) -> String {
        let names = codes.map(name)
        guard names.count > 1 else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " and " + names.last!
    }

    /// An engine reported the language it heard, by code ("en") or English name ("english").
    static func code(for reported: String, among codes: [String]) -> String? {
        let r = reported.lowercased()
        return codes.first { $0 == r || name($0).lowercased() == r }
    }
}
