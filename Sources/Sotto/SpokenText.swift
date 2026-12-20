import Foundation

/// Settles the spoken corrections that can only be read one way, before the
/// clean-up model sees them: "in ten, actually fifteen" → "in fifteen". Only a
/// number for a number, a day for a day, a month for a month, a name for a name,
/// or a phrase that starts over ("a coffee, actually a tea"). Everything else is
/// left to the model.
enum SpokenCorrections {
    private static let digits = #"[$€£]?\d++(?:[.,:]\d+)*+%?"#
    private static let numberWord = "(?:zero|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve|thirteen|fourteen|fifteen|sixteen|seventeen|eighteen|nineteen|twenty|thirty|forty|fifty|sixty|seventy|eighty|ninety|hundred|thousand|million)"
    private static let number = "(?:\(digits)|\(numberWord)(?:[ -]\(numberWord)\\b)*+(?: per ?cent\\b)?+)"
    private static let day = "(?:(?:mon|tues|wednes|thurs|fri|satur|sun)day|today|tonight|tomorrow)(?: (?:morning|afternoon|evening|night)\\b)?+"
    private static let month = "(?:january|february|march|april|may|june|july|august|september|october|november|december)"

    private static let cue = "(?:wait,? no|no,? wait|no,? sorry|sorry,? no|no,? actually|actually,? no|no,? i mean|no|actually|sorry|wait|i mean|or rather|make that|scratch that)"

    /// "two, actually three is better" starts a new thought, so it isn't settled here.
    private static let newThought = "(?:more|other|is|was|are|were|will|would|could|can|should|might|may|has|have|had|does|do|did|works?|sounds?|looks?|seems?|suits?|feels?|fits?)\\b|['’]"

    private static let rules: [NSRegularExpression] = {
        var rules = [number, day, month].map { kind in
            // An optional repeated word covers "room twelve, sorry, room twenty".
            regex("(?i)(?<![\\w'’.,:-])((?:(?!\(number)\\b)(\\w+) )?)(\(kind)), \(cue),? (?:\\2 )?(\(kind))(?![\\w-]|[.,:]\\d)(?! ?\(newThought))")
        }
        // Names: capitalised, mid-sentence, with a pause on both sides of the correction.
        let name = "(?!(?i:i|\(day)|\(month))\\b)\\p{Lu}[\\w’'-]*"
        rules.append(regex("(?<=[\\p{Ll}\\d,] )((?:(\\w+) )?)(\(name)), (?:(?i:\(cue)),|(?i:i mean|or rather|make that)) (?:\\2 )?(\(name))(?=[.,;:!?]|$)"))
        // The same opening word twice, with the second phrase ending at a pause.
        let opening = "(?:(?:at|by|in|on|to|for|from|with|as) )?(?:the|an?|my|our|your|his|her|their|this|that)"
        let phrase = "\\w[\\w’'-]*(?: \\w[\\w’'-]*)?"
        rules.append(regex("(?i)\\b()()(\(opening) \(phrase)), \(cue),? (\(opening) \(phrase))(?=[.,;:!?]|$)"))
        return rules
    }()

    private static let negation = "\\b(?:not|never|no|without|cannot|instead|rather)\\b|n['’]t\\b"
    private static let vocative: Set<String> = ["hi", "hey", "hello", "dear", "thanks", "thank", "you", "ok", "okay", "yes", "morning"]

    static func resolve(_ text: String) -> String {
        var out = text
        for rule in rules {
            // Twice, for "at two, no, three, no, four".
            for _ in 0..<2 {
                for m in rule.matches(in: out, range: NSRange(out.startIndex..., in: out)).reversed() {
                    guard let whole = Range(m.range, in: out), let lead = Range(m.range(at: 1), in: out),
                          let old = Range(m.range(at: 3), in: out), let new = Range(m.range(at: 4), in: out) else { continue }
                    let clause = out[..<old.lowerBound].split(omittingEmptySubsequences: false, whereSeparator: { ".,;:!?\n".contains($0) }).last ?? ""
                    let before = clause.split(separator: " ").last?.lowercased() ?? ""
                    // "Hi Tom, sorry, Maria…" isn't a correction.
                    if vocative.contains(before) { continue }
                    // Nor is "not on Monday, actually Tuesday": both days matter.
                    if clause.range(of: negation, options: [.regularExpression, .caseInsensitive]) != nil { continue }
                    // "That one, sorry, one more thing": "one" is often not a number.
                    if out[new].lowercased().split(separator: " ").last == "one" { continue }
                    if out[old].lowercased() == "one", !["at", "to", "by", "in", "from", "until"].contains(before) { continue }
                    var tail = out[whole.upperBound...]
                    if rule === rules.last, opener(out[old]) != opener(out[new]) { continue }
                    // "to Daniel, I mean Daniela, before Friday": the closing comma belongs to the aside.
                    if tail.hasPrefix(", "), rule === rules[3] || rule === rules[4] { tail = tail.dropFirst() }
                    out = out[..<whole.lowerBound] + String(out[lead]) + String(out[new]) + String(tail)
                }
            }
        }
        return out
    }

    /// "by the window" → "by the". "a" and "an" count as the same.
    private static func opener(_ phrase: Substring) -> String {
        let words = phrase.lowercased().split(separator: " ").map { $0 == "an" ? "a" : String($0) }
        let articles: Set<String> = ["the", "a", "my", "our", "your", "his", "her", "their", "this", "that"]
        let end = words.firstIndex(where: articles.contains) ?? 0
        return words[...end].joined(separator: " ")
    }

    private static func regex(_ pattern: String) -> NSRegularExpression { try! NSRegularExpression(pattern: pattern) }
}

/// Takes out email furniture the clean-up model adds on its own: subject lines,
/// greetings, sign-offs and "[Your Name]". Anything the speaker said stays.
enum Invented {
    static func remove(from reply: String, said transcript: String) -> String {
        let said = words(transcript)
        var text = dropSubject(reply, said)
        text = dropPlaceholders(text, transcript)
        text = dropSignOff(text, said)
        text = dropGreeting(text, said)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A clean-up always keeps some of the speaker's words; one that keeps none is made up.
    /// Spoken numbers may all turn into digits ("five five five" → "555").
    static func sharesWords(_ reply: String, _ transcript: String) -> Bool {
        let said = Set(words(transcript))
        let text = reply.replacingOccurrences(of: #"^\d+[.)] "#, with: "", options: .regularExpression)
        return said.count < 4 || text.contains(where: \.isNumber) || words(text).contains(where: said.contains)
    }

    private static let subjectLabels: Set<String> = ["subject", "betreff", "objet", "asunto", "oggetto", "assunto", "onderwerp"]

    private static func dropSubject(_ text: String, _ said: [String]) -> String {
        let lines = text.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        guard let first = lines.first, first.contains(":") else { return text }
        let heading = words(String(first))
        guard let label = heading.first, subjectLabels.contains(label) else { return text }
        // Said as a subject line: it opens the dictation, or its words follow "subject (line) (is)…".
        if said.first == label { return text }
        let title = heading.dropFirst().first { $0 != "line" }
        for (i, word) in said.enumerated() where word == label {
            let next = said[(i + 1)...].first { !["line", "is", "to", "as", "colon", "should", "be"].contains($0) }
            if next != nil, next == title { return text }
        }
        return lines.count > 1 ? String(lines[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }

    private static func dropPlaceholders(_ text: String, _ transcript: String) -> String {
        guard text.contains("["), !transcript.contains("["),
              transcript.range(of: "bracket", options: .caseInsensitive) == nil else { return text }
        return text.replacingOccurrences(
            of: #" ?\[(?:your|my|recipient|sender|name|first name|last name|insert|company|position|job title|contact|phone|email|date)\b[^\]\n]*\]"#,
            with: "", options: [.regularExpression, .caseInsensitive])
    }

    private static let signOff = try! NSRegularExpression(pattern:
        #"(?:(?<=[.!?…])[ \t]+|\n\s*)((?:best|kind|warm|many|yours)? ?(?:regards|wishes|sincerely|thanks|thank you|best|cheers)(?: again| so much| in advance)?)[ \t]*[,.!]*[ \t]*((?:\n\s*[^\n]{0,40}){0,3})\s*$"#,
        options: .caseInsensitive)

    private static func dropSignOff(_ text: String, _ said: [String]) -> String {
        guard let m = signOff.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(m.range, in: text), let closing = Range(m.range(at: 1), in: text) else { return text }
        let names = Range(m.range(at: 2), in: text).map { text[$0] } ?? ""
        // Only the end of the dictation counts: "Thanks for the notes…" isn't a sign-off.
        // It reaches back past whatever follows the sign-off, such as a P.S.
        let end = Set(said.suffix(8 + words(String(names)).count))
        let last = words(String(text[closing]))
        if last.contains(where: { $0.hasPrefix("thank") }) {
            if end.contains(where: { $0.hasPrefix("thank") }) { return text }
        } else if last.contains(where: end.contains) { return text }
        let kept = names.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { words($0).contains(where: end.contains) }
        return ([String(text[..<whole.lowerBound])] + kept).joined(separator: "\n\n")
    }

    /// Includes what speech models hear instead of "Hi" and "Hey".
    private static let greetings: Set<String> = ["hi", "hello", "hey", "dear", "greetings", "high", "hay", "hiya", "hallo"]
    private static let greeting = try! NSRegularExpression(
        pattern: #"^(hi|hello|hey|dear|greetings)\b([^,.!\n]{0,30})[,.!]?(?:\s+|$)"#, options: .caseInsensitive)

    private static func dropGreeting(_ text: String, _ said: [String]) -> String {
        guard greetings.isDisjoint(with: said),
              let m = greeting.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let whole = Range(m.range, in: text), let who = Range(m.range(at: 2), in: text) else { return text }
        let name = text[who].trimmingCharacters(in: .whitespaces)
        let rest = String(text[whole.upperBound...])
        // "Sam, can you…" → "Hi Sam, can you…": only the "Hi" is new.
        if let first = words(name).first, said.contains(first) {
            return said.first == first ? String(text[who.lowerBound...]).trimmingCharacters(in: .whitespaces) : text
        }
        // A greeting runs up to punctuation or a line break; otherwise it's part of a sentence.
        guard name.isEmpty || ["there", "all", "everyone", "team", "sir", "madam", "sir or madam"].contains(name.lowercased())
                || text[who.upperBound...].first.map({ ",!\n".contains($0) }) == true else { return text }
        return text.first?.isUppercase == true ? rest.prefix(1).uppercased() + rest.dropFirst() : rest
    }

    /// Lowercased words, in any language.
    private static func words(_ text: String) -> [String] {
        var out: [String] = []
        text.enumerateSubstrings(in: text.startIndex..., options: .byWords) { word, _, _, _ in
            if let word { out.append(word.lowercased()) }
        }
        return out
    }
}
