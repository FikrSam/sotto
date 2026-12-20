import AVFoundation
import XCTest
@testable import Sotto

final class CommandTests: XCTestCase {
    func testWakeWordIsStripped() {
        XCTAssertEqual(Command.instruction(in: "Sotto, make this more formal."), "make this more formal")
        XCTAssertEqual(Command.instruction(in: "Hey Soto make it shorter"), "make it shorter")
        XCTAssertEqual(Command.instruction(in: "  sotto — translate to Amharic"), "translate to Amharic")
    }

    func testPlainDictationIsNotACommand() {
        XCTAssertNil(Command.instruction(in: "Can you send me the file?"))
        XCTAssertNil(Command.instruction(in: "Sottovoce is an Italian word"))
        XCTAssertNil(Command.instruction(in: "Sotto."), "wake word alone has nothing to do")
    }

    func testPromptKeepsSelectionSeparate() {
        let prompt = Command.userPrompt(instruction: "shorter", selection: "long text")
        XCTAssertTrue(prompt.contains("<instruction>\nshorter\n</instruction>"))
        XCTAssertTrue(prompt.contains("<text>\nlong text\n</text>"))
        XCTAssertFalse(Command.userPrompt(instruction: "write", selection: nil).contains("<text>"))
    }
}

final class PolisherTests: XCTestCase {
    func testStripsTagsAndQuotes() {
        XCTAssertEqual(Polisher.accept("<dictation>\nHello there.\n</dictation>", for: "hello there"), "Hello there.")
        XCTAssertEqual(Polisher.accept("\"Hello there.\"", for: "hello there"), "Hello there.")
    }

    func testRejectsRepliesThatAnswerInsteadOfCleaning() {
        let transcript = "what is the capital of france"
        let essay = String(repeating: "Paris is the capital of France. ", count: 20)
        XCTAssertNil(Polisher.accept(essay, for: transcript))
        XCTAssertNil(Polisher.accept("   ", for: transcript))
    }
}

final class SpokenCorrectionsTests: XCTestCase {
    private func check(_ said: String, _ want: String, line: UInt = #line) {
        XCTAssertEqual(SpokenCorrections.resolve(said), want, line: line)
    }

    func testLikeForLikeCorrectionsAreSettled() {
        check("Running uh, late, be there in ten, actually fifteen.", "Running uh, late, be there in fifteen.")
        check("Send it on Wednesday, actually Thursday, once it's ready.", "Send it on Thursday, once it's ready.")
        check("The budget is forty thousand, sorry, fourteen thousand dollars.", "The budget is fourteen thousand dollars.")
        check("It costs $40, no, $45.50 a month.", "It costs $45.50 a month.")
        check("We're in room twelve, sorry, room twenty, at nine.", "We're in room twenty, at nine.")
        check("Not today. Come at two, no, three, no, four.", "Not today. Come at four.")
        check("The export does nothing in Safari, no, Firefox. Can you fix it?", "The export does nothing in Firefox. Can you fix it?")
        check("Send it to Daniel, I mean Daniela, before Friday.", "Send it to Daniela before Friday.")
        check("Fly to Boston, wait, no, to Austin, for the week.", "Fly to Austin for the week.")
        check("Sales rose twenty percent, I mean twelve percent, this year.", "Sales rose twelve percent, this year.")
        check("I'll call tonight, no wait, tomorrow morning, from home.", "I'll call tomorrow morning, from home.")
    }

    func testPhrasesThatStartOverAreSettled() {
        check("Get me a coffee, actually a tea, when you go.", "Get me a tea when you go.")
        check("Update the login page, scratch that, the signup page, before launch.", "Update the signup page before launch.")
        check("Put it by the window, no, by the door.", "Put it by the door.")
        check("Bring an apple, sorry, a pear.", "Bring a pear.")
        for said in ["I like the car, actually my sister does too.", "It's not the red one, actually the blue one.",
                     "Turn off the light, sorry, the one in the hall.", "I have a car, no, the garage is empty."] {
            check(said, said)
        }
    }

    func testEverythingElseIsLeftToTheModel() {
        for said in [
            "I actually think it's better.", "No, I don't think so.", "We have no milk, no eggs and no bread.",
            "Not Monday, actually Tuesday is better.", "It's not on Monday, actually Tuesday.",
            "I need ten, actually fifteen would be better.", "I need ten, actually fifteen hundred is better.",
            "I can't do today, sorry, tomorrow works.", "I'll take that one, sorry, one more thing.",
            "See you at ten, sorry, two more things.", "Hi Tom, sorry, Maria, I was late.",
            "I asked Tom, no, Maria already left.", "Dear Tom, sorry, Monday is full.",
            "Make it blue, no, green.", "It was five, actually.", "There were ten, no one left.",
        ] { check(said, said) }
    }

    func testModelSeesTheSettledText() {
        XCTAssertTrue(Polisher.userPrompt("be there in ten, actually fifteen").contains("be there in fifteen"))
    }
}

final class InventedTests: XCTestCase {
    private func check(_ reply: String, said: String, _ want: String?, line: UInt = #line) {
        XCTAssertEqual(Polisher.accept(reply, for: said), want, line: line)
    }

    func testInventedSubjectLineIsDropped() {
        check("Subject: Running late\n\nI'll be there in fifteen.", said: "I'll be there in fifteen", "I'll be there in fifteen.")
        check("**Subject:** Pricing\n\nThe subject of the meeting is pricing.", said: "the subject of the meeting is pricing",
              "The subject of the meeting is pricing.")
        check("Betreff: Termin\n\nIch komme morgen.", said: "ich komme morgen", "Ich komme morgen.")
        check("Subject: Late", said: "I will be there soon", nil)
    }

    func testSpokenSubjectLineStays() {
        let reply = "Subject: Quarterly report\n\nHi team, the numbers are in."
        check(reply, said: "Subject, quarterly report. Hi team, the numbers are in.", reply)
        check(reply, said: "Make the subject line quarterly report. Hi team, the numbers are in.", reply)
        check("The subject is wrong.", said: "the subject is wrong", "The subject is wrong.")
    }

    func testInventedGreetingAndSignOffAreDropped() {
        check("Hello, the build is done.", said: "the build is done", "The build is done.")
        check("Hi [Name],\n\nThe build is done.\n\nBest regards,\n[Your Name]", said: "the build is done", "The build is done.")
        check("Hi Sam,\n\nCan you look?", said: "Sam, can you look?", "Sam,\n\nCan you look?")
        check("Can you fix it and add a test?\n\nThanks.", said: "can you fix it and add a test", "Can you fix it and add a test?")
        check("Can you fix it? Thank you!", said: "can you fix it", "Can you fix it?")
        check("Thanks for the notes. I'll send the draft on Thursday afternoon.\n\nBest,\nSotto",
              said: "thanks for the notes I'll send the draft on Thursday afternoon",
              "Thanks for the notes. I'll send the draft on Thursday afternoon.")
    }

    func testSpokenGreetingAndSignOffStay() {
        let reply = "Hi Anna,\n\nJust checking in.\n\nThanks,\nBen"
        check(reply, said: "Hi Anna, just checking in. Thanks, Ben.", reply)
        check("Hi everyone, we shipped it.", said: "high everyone we shipped it", "Hi everyone, we shipped it.")
        let ps = "It's done.\n\nThanks,\nBen\n\nP.S. Can you bring the blue folder?"
        check(ps, said: "it's done thanks Ben P S can you bring the blue folder", ps)
        check("It's done. Thanks!", said: "it's done thank you", "It's done. Thanks!")
        check("Dear diary is a good title.", said: "deer diary is a good title", "Dear diary is a good title.")
    }

    func testSpokenBracketsStay() {
        check("Use [name] as the key.", said: "use open bracket name close bracket as the key", "Use [name] as the key.")
        check("Read items[0] first.", said: "read items zero first", "Read items[0] first.")
    }

    func testReplyThatKeepsNothingIsRejected() {
        check("1. Sotto.", said: "I actually think the new design is better", nil)
        check("555-1234", said: "five five five one two three four", "555-1234")
    }
}

final class StatsTests: XCTestCase {
    private let now = Date()
    private func item(_ daysAgo: Int, _ text: String, seconds: Double) -> HistoryItem {
        HistoryItem(date: now.addingTimeInterval(-Double(daysAgo) * 86_400), text: text, seconds: seconds)
    }

    func testCountsWordsAndStreak() {
        let history = [item(0, "one two three", seconds: 1.2), item(1, "four five", seconds: 0.8),
                       item(3, "six", seconds: 0.5)]
        let stats = Stats(history: history, now: now)
        XCTAssertEqual(stats.total, 3)
        XCTAssertEqual(stats.today, 1)
        XCTAssertEqual(stats.wordsToday, 3)
        XCTAssertEqual(stats.wordsAll, 6)
        XCTAssertEqual(stats.streak, 2, "today and yesterday; the gap breaks it")
    }

    func testSpeakingSpeedAndTimeSaved() {
        // 150 words in 60 s → 150 wpm. Typing 150 words at 40 wpm takes 3.75 min; saved ≈ 2.75 min.
        let words = Array(repeating: "word", count: 150).joined(separator: " ")
        let stats = Stats(history: [item(0, words, seconds: 60)], now: now)
        XCTAssertEqual(stats.wpm, 150)
        XCTAssertEqual(stats.minutesSaved, 3)
    }

    func testEmptyHistory() {
        let stats = Stats(history: [], now: now)
        XCTAssertEqual(stats.streak, 0)
        XCTAssertEqual(stats.wpm, 0)
        XCTAssertEqual(stats.recentWords(30).count, 30)
    }
}

final class ProviderTests: XCTestCase {
    func testFreeAndPaidCoverEveryProvider() {
        XCTAssertEqual(Set(Provider.free + Provider.paid), Set(Provider.allCases))
        XCTAssertFalse(Provider.onDevice.needsKey)
        XCTAssertEqual(Provider.groq.keychainAccount, "groq-api-key", "existing Groq keys keep working")
    }
}

final class TextRulesTests: XCTestCase {
    func testCorrectionsReplaceWholeWordsAnyCase() {
        let entries = [WordEntry(word: "Kubernetes", heardAs: "cooper netties"), WordEntry(word: "Sotto")]
        XCTAssertEqual(TextRules.applyCorrections("Deploy it on Cooper Netties today.", entries),
                       "Deploy it on Kubernetes today.")
        XCTAssertEqual(TextRules.applyCorrections("cooper nettiesque", entries), "cooper nettiesque",
                       "only whole words")
    }

    func testSnippetAloneBecomesTheText() {
        let s = [Snippet(trigger: "my address", text: "12 Example Street\nSpringfield")]
        XCTAssertEqual(TextRules.applySnippets("My address.", s), "12 Example Street\nSpringfield")
    }

    func testSnippetInsideASentenceIsSwappedInPlace() {
        let s = [Snippet(trigger: "my calendar link", text: "cal.com/me")]
        XCTAssertEqual(TextRules.applySnippets("Book a time at my calendar link, thanks.", s),
                       "Book a time at cal.com/me, thanks.")
        XCTAssertEqual(TextRules.applySnippets("Nothing to expand here.", s), "Nothing to expand here.")
    }

    func testSnippetTextIsInsertedLiterally() {
        let s = [Snippet(trigger: "price", text: "$5 \\1")]
        XCTAssertEqual(TextRules.applySnippets("The price is fine", s), "The $5 \\1 is fine")
    }

    func testMediumCleanupAsksForTighterText() {
        XCTAssertNil(Cleanup.light.instruction)
        let prompt = Polisher.systemPrompt(style: .clean, cleanup: .medium, vocabulary: [])
        XCTAssertTrue(prompt.contains("tighten the wording"))
    }
}

final class ShortcutTests: XCTestCase {
    private func key(_ code: CGKeyCode, down: Bool, flags: CGEventFlags = []) -> CGEvent {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!
        e.flags = flags
        return e
    }

    private func modifiers(_ bits: UInt64, keyCode: CGKeyCode) -> CGEvent {
        let e = CGEvent(keyboardEventSource: nil, virtualKey: keyCode, keyDown: true)!
        e.type = .flagsChanged
        e.flags = CGEventFlags(rawValue: bits)
        return e
    }

    func testModifierOnlyShortcutStartsAndStopsAndPassesThrough() {
        let m = HotkeyMonitor()
        var log: [String] = []
        m.onDown = { log.append("down") }
        m.onUp = { log.append("up") }
        m.configure(Shortcut(mods: [.rightOption]))
        let press = modifiers(CGEventFlags.maskAlternate.rawValue | ModKey.rightOption.bit, keyCode: 61)
        XCTAssertTrue(m.handle(.flagsChanged, press) != nil, "modifier events are never swallowed")
        XCTAssertTrue(m.handle(.flagsChanged, modifiers(0, keyCode: 61)) != nil)
        XCTAssertEqual(log, ["down", "up"])
    }

    func testLeftOptionDoesNotTriggerRightOption() {
        let m = HotkeyMonitor()
        var downs = 0
        m.onDown = { downs += 1 }
        m.configure(Shortcut(mods: [.rightOption]))
        _ = m.handle(.flagsChanged, modifiers(CGEventFlags.maskAlternate.rawValue | ModKey.leftOption.bit, keyCode: 58))
        XCTAssertEqual(downs, 0)
    }

    func testComboWithKeySwallowsTheKey() {
        let m = HotkeyMonitor()
        var log: [String] = []
        m.onDown = { log.append("down") }
        m.onUp = { log.append("up") }
        m.configure(Shortcut(mods: [.leftOption], key: 49, keyName: "Space"))
        let opt = CGEventFlags(rawValue: CGEventFlags.maskAlternate.rawValue | ModKey.leftOption.bit)
        XCTAssertTrue(m.handle(.keyDown, key(49, down: true, flags: opt)) == nil, "the space mustn't be typed")
        XCTAssertTrue(m.handle(.keyDown, key(49, down: true, flags: opt)) == nil, "auto-repeat swallowed too")
        XCTAssertTrue(m.handle(.keyUp, key(49, down: false, flags: opt)) == nil)
        XCTAssertEqual(log, ["down", "up"])
        XCTAssertTrue(m.handle(.keyDown, key(49, down: true)) != nil, "a plain space still types")
    }

    func testFunctionKeyAloneIgnoresTheFnFlagItCarries() {
        let m = HotkeyMonitor()
        var downs = 0
        m.onDown = { downs += 1 }
        m.configure(Shortcut(mods: [], key: 96, keyName: "F5"))
        XCTAssertTrue(m.handle(.keyDown, key(96, down: true, flags: .maskSecondaryFn)) == nil)
        XCTAssertEqual(downs, 1)
    }

    func testDisplayAndMigrationNames() {
        XCTAssertEqual(Shortcut(mods: [.rightOption]).display, "Right ⌥")
        XCTAssertEqual(Shortcut(mods: [.leftControl, .leftOption]).display, "⌃ ⌥")
        XCTAssertEqual(Shortcut(mods: [.leftOption], key: 49, keyName: "Space").display, "⌥ Space")
        XCTAssertTrue(Shortcut.fn.isFnOnly)
    }
}

final class LanguagesTests: XCTestCase {
    func testDefaultsAreEnglishPlusTheMacsLanguage() {
        XCTAssertEqual(Languages.defaults(old: nil, macLanguage: "en"), ["en"])
        XCTAssertEqual(Languages.defaults(old: nil, macLanguage: "fr"), ["en", "fr"])
        XCTAssertEqual(Languages.defaults(old: nil, macLanguage: "xx"), ["en"], "a language Sotto doesn't offer")
    }

    func testOldSingleLanguageSettingCarriesOver() {
        XCTAssertEqual(Languages.defaults(old: "am", macLanguage: "en"), ["am"])
        XCTAssertEqual(Languages.defaults(old: "auto", macLanguage: "de"), ["en", "de"])
    }

    func testSummary() {
        XCTAssertEqual(Languages.summary(["en"]), "English")
        XCTAssertEqual(Languages.summary(["en", "am"]), "English and Amharic")
        XCTAssertEqual(Languages.summary(["en", "am", "fr"]), "English, Amharic and French")
    }

    func testReportedLanguageMatchesByCodeOrName() {
        XCTAssertEqual(Languages.code(for: "english", among: ["am", "en"]), "en")
        XCTAssertEqual(Languages.code(for: "Amharic", among: ["am", "en"]), "am")
        XCTAssertEqual(Languages.code(for: "en", among: ["en"]), "en")
        XCTAssertNil(Languages.code(for: "welsh", among: ["en", "am"]))
    }

    func testParakeetKeepsToOneAlphabetOnlyWhenYourLanguagesShareIt() {
        XCTAssertEqual(ModelRunner.parakeetHint(["en", "fr"])?.rawValue, "en")
        XCTAssertNil(ModelRunner.parakeetHint(["en", "ru"]), "Latin and Cyrillic: no hint")
        XCTAssertEqual(ModelRunner.parakeetHint(["am", "en"])?.rawValue, "en", "languages Parakeet doesn't know don't count")
        XCTAssertNil(ModelRunner.parakeetHint(["am"]))
    }
}

final class SpeechCheckTests: XCTestCase {
    func testOnlyHintWords() {
        XCTAssertTrue(SpeechCheck.isOnlyHints("Sotto", ["Sotto"]))
        XCTAssertTrue(SpeechCheck.isOnlyHints("Sotto, sotto.", ["Sotto"]))
        XCTAssertTrue(SpeechCheck.isOnlyHints("Addis Ababa, Sotto", ["Addis Ababa", "Sotto"]))
        XCTAssertFalse(SpeechCheck.isOnlyHints("Sotto, make this formal", ["Sotto"]))
        XCTAssertFalse(SpeechCheck.isOnlyHints("Ababa", ["Addis Ababa"]), "half a hint was said, not repeated")
        XCTAssertFalse(SpeechCheck.isOnlyHints("", ["Sotto"]))
        XCTAssertFalse(SpeechCheck.isOnlyHints("Yes", []))
    }

    func testInventedWords() {
        for t in ["Thank you.", "Thank", "you", " . ", ""] { XCTAssertTrue(SpeechCheck.isInvented(t), t) }
        for t in ["Soto.", "Thank you Sam", "Yes", "አመሰግናለሁ"] { XCTAssertFalse(SpeechCheck.isInvented(t), t) }
    }

    /// Silence and noise of any length aren't speech, however loud a click is.
    func testNoiseIsNotSpeech() async throws {
        var rng = SystemRandomNumberGenerator()
        for seconds in [0.4, 1.7, 4.0] {
            for click in [false, true] {
                let count = Int(seconds * 16_000)
                var samples = (0..<count).map { _ in Int16.random(in: -120...120, using: &rng) }
                if click { for k in 0..<200 { samples[count / 2 + k] = Int16.random(in: -9000...9000, using: &rng) } }
                let url = try wav(samples)
                defer { try? FileManager.default.removeItem(at: url) }
                XCTAssertNotNil(SpeechCheck.score(url), "\(seconds)s must be checkable")
                let speech = await SpeechCheck.hasSpeech(url)
                XCTAssertFalse(speech, "\(seconds)s, click: \(click)")
            }
        }
    }

    func testUncheckableRecordingIsKept() async {
        let speech = await SpeechCheck.hasSpeech(URL(fileURLWithPath: "/nonexistent.wav"))
        XCTAssertTrue(speech, "never lose a dictation because the check failed")
    }

    private func wav(_ samples: [Int16]) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sotto-test-\(UUID().uuidString).wav")
        let buffer = AVAudioPCMBuffer(pcmFormat: AudioRecorder.format, frameCapacity: AVAudioFrameCount(samples.count))!
        for (i, s) in samples.enumerated() { buffer.int16ChannelData![0][i] = s }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        let file = try AVAudioFile(forWriting: url, settings: AudioRecorder.format.settings,
                                   commonFormat: .pcmFormatInt16, interleaved: true)
        try file.write(from: buffer)
        return url
    }
}
