import Foundation

/// A Dictionary entry: a word to spell your way, and optionally what the
/// speech model tends to write instead ("cooper netties" → "Kubernetes").
struct WordEntry: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var word: String
    var heardAs: String? = nil
}

/// Say the trigger, get the text.
struct Snippet: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var trigger: String
    var text: String
}

/// How much Sotto rewrites what you said.
enum Cleanup: String, CaseIterable, Identifiable {
    case none, light, medium
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: return "None"
        case .light: return "Light"
        case .medium: return "Medium"
        }
    }

    var summary: String {
        switch self {
        case .none: return "Exactly what you said."
        case .light: return "No ums. Clean punctuation."
        case .medium: return "Tighter and clearer."
        }
    }

    /// Before → after, shown on the Style page.
    var example: String {
        switch self {
        case .none: return "um so I think we should, uh, ship it friday"
        case .light: return "So I think we should ship it Friday."
        case .medium: return "Let's ship it Friday."
        }
    }

    /// Extra instruction for the clean-up model.
    var instruction: String? {
        switch self {
        case .none: return nil
        case .light: return nil
        case .medium: return "Also tighten the wording for clarity and concision, keeping every point and the speaker's meaning."
        }
    }
}

/// Applied to every dictation after clean-up, before it's pasted.
enum TextRules {
    /// Fixes words the speech model keeps getting wrong.
    static func applyCorrections(_ text: String, _ entries: [WordEntry]) -> String {
        var out = text
        for entry in entries {
            guard let heard = entry.heardAs?.trimmingCharacters(in: .whitespacesAndNewlines), !heard.isEmpty else { continue }
            out = replaceWhole(heard, with: entry.word, in: out)
        }
        return out
    }

    /// Expands snippet triggers. A dictation that is only the trigger becomes only the text.
    static func applySnippets(_ text: String, _ snippets: [Snippet]) -> String {
        let bare = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        for s in snippets where !s.trigger.isEmpty {
            if bare.compare(s.trigger, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame {
                return s.text
            }
        }
        var out = text
        for s in snippets where !s.trigger.isEmpty {
            out = replaceWhole(s.trigger, with: s.text, in: out)
        }
        return out
    }

    /// Case-insensitive, whole words only, flexible spaces between words.
    private static func replaceWhole(_ phrase: String, with replacement: String, in text: String) -> String {
        let words = phrase.split(whereSeparator: \.isWhitespace).map { NSRegularExpression.escapedPattern(for: String($0)) }
        guard !words.isEmpty,
              let regex = try? NSRegularExpression(pattern: "(?<![\\w])" + words.joined(separator: "[\\s,]+") + "(?![\\w])",
                                                   options: [.caseInsensitive]) else { return text }
        let range = NSRange(text.startIndex..., in: text)
        return regex.stringByReplacingMatches(in: text, range: range,
                                              withTemplate: NSRegularExpression.escapedTemplate(for: replacement))
    }
}
