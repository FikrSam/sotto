import Foundation

/// Voice commands: start with "Sotto" and say what to do. With text selected,
/// Sotto rewrites it; with nothing selected, it writes new text.
enum Command {
    /// How "Sotto" tends to come out of speech recognition.
    private static let wakeWords = ["hey sotto", "hey soto", "hey sato", "sotto", "soto"]

    /// "Sotto, make this formal" → "make this formal". Nil when it's plain dictation.
    static func instruction(in transcript: String) -> String? {
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased()
        for wake in wakeWords where lower.hasPrefix(wake) {
            // "Sotto" must be a whole word: not "Sottovoce…".
            let after = text.dropFirst(wake.count)
            if let next = after.first, next.isLetter { continue }
            let rest = after.trimmingCharacters(in: CharacterSet(charactersIn: " ,.:;!-—").union(.whitespacesAndNewlines))
            return rest.isEmpty ? nil : rest
        }
        return nil
    }

    static func systemPrompt(editing: Bool) -> String {
        editing
            ? """
              You edit text for the user. The user message has the text between <text> tags and what to do between <instruction> tags. Apply the instruction to the text. Keep the text's language unless the instruction says otherwise. Output only the resulting text: no quotes, tags, preamble or explanation.
              """
            : """
              You write text for the user. Do what the <instruction> asks and write that text. Output only the text itself: no quotes, tags, preamble or explanation.
              """
    }

    static func userPrompt(instruction: String, selection: String?) -> String {
        if let selection {
            return "<instruction>\n\(instruction)\n</instruction>\n<text>\n\(selection)\n</text>"
        }
        return "<instruction>\n\(instruction)\n</instruction>"
    }

    /// Runs on Groq when that's the engine, otherwise on Apple Intelligence.
    static func run(instruction: String, selection: String?, provider: Provider, groqKey: String) async throws -> String {
        let system = systemPrompt(editing: selection != nil)
        let user = userPrompt(instruction: instruction, selection: selection)
        var reply: String?
        if provider == .groq, !groqKey.isEmpty {
            reply = try? await OpenAIStyle.chat(base: OpenAIStyle.groq, key: groqKey, model: "openai/gpt-oss-20b",
                                                system: system, user: user)
        }
        if reply == nil {
            guard OnDevicePolish.isAvailable else {
                throw EngineError("Commands need Apple Intelligence or Groq")
            }
            reply = try await OnDevicePolish.respond(system: system, user: user)
        }
        let text = (reply ?? "")
            .replacingOccurrences(of: "<text>", with: "")
            .replacingOccurrences(of: "</text>", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw EngineError("Couldn't do that") }
        return text
    }
}
