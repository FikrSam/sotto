import Foundation
import NaturalLanguage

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

    /// Speech engines often write "Soto" for "Sotto", and Parakeet takes no
    /// spelling hints. Leaves it alone where it looks like someone's name
    /// ("Juan Soto", "de Soto", "Soto Zen") or when "Soto" is in the Dictionary.
    static func spellOwnName(_ text: String, _ entries: [WordEntry]) -> String {
        guard !entries.contains(where: { $0.word.range(of: "\\bSoto\\b", options: .regularExpression) != nil }),
              let regex = try? NSRegularExpression(pattern: "(?<!\\w)Soto(?!\\w)") else { return text }
        var out = text
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let range = Range(match.range, in: text), let target = Range(match.range, in: out) else { continue }
            if isPartOfName(before: text[..<range.lowerBound], after: text[range.upperBound...]) { continue }
            out.replaceSubrange(target, with: "Sotto")
        }
        return out
    }

    /// Capitalized or not, these before "Soto" don't make it a surname.
    private static let plainWords: Set<String> = [
        "a", "about", "and", "are", "but", "can", "did", "do", "does", "for", "from", "has", "hey", "hi", "i", "if", "in",
        "is", "my", "ok", "okay", "on", "open", "our", "so", "that", "the", "this", "use", "was", "when", "will", "with", "your",
    ]

    private static func isPartOfName(before: Substring, after: Substring) -> Bool {
        if before.last == " " {
            let previous = before.dropLast().split(whereSeparator: \.isWhitespace).last.map(String.init) ?? ""
            let word = previous.lowercased()
            if ["de", "del", "mr.", "mrs.", "ms.", "dr."].contains(word) { return true }
            if previous.first?.isUppercase == true, previous.last?.isLetter == true, !plainWords.contains(word) { return true }
        }
        return after.first == " " && after.dropFirst().first?.isUppercase == true
            && !after.dropFirst().hasPrefix("I ") && !after.dropFirst().hasPrefix("I'")
    }

    private static let greetingLine = try! NSRegularExpression(
        pattern: #"^(?:hi|hello|hey|dear|good (?:morning|afternoon|evening))\b[^,.!?:\n]{0,40}[,.!:]?[ \t]*\n\s*(\p{Ll}[\w’'-]*)"#, options: .caseInsensitive)

    /// "hi Noor,\n\nthanks…" → "Hi Noor,\n\nThanks…". Leaves "iPhone", your own lowercase
    /// spellings, and German after the greeting, which goes on in lowercase there.
    static func capitalizeOpening(_ text: String, _ vocabulary: [String]) -> String {
        var out = text
        func capitalize(_ range: Range<String.Index>?) {
            guard let range, out[range].first?.isLowercase == true, !out[range].dropFirst().contains(where: \.isUppercase),
                  !vocabulary.contains(String(out[range])) else { return }
            out.replaceSubrange(range, with: out[range].prefix(1).uppercased() + out[range].dropFirst())
        }
        // Not an address or a file name: "sotto.app is live".
        capitalize(out.range(of: #"^\p{Ll}[\w’'-]*(?![\w@/_]|[.:]\S)"#, options: .regularExpression))
        if let m = greetingLine.firstMatch(in: out, range: NSRange(out.startIndex..., in: out)), let next = Range(m.range(at: 1), in: out),
           NLLanguageRecognizer.dominantLanguage(for: String(out[next.lowerBound...])) != .german { capitalize(next) }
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
