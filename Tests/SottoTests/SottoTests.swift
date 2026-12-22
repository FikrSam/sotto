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

    func testAskingForShorterIsNoticed() {
        for yes in ["make it shorter", "Shorten this", "be more concise"] { XCTAssertTrue(Command.wantsItShorter(yes), yes) }
        for no in ["make this more formal", "translate the briefing", "make it longer"] { XCTAssertFalse(Command.wantsItShorter(no), no) }
    }

    func testRepeatedInstructionsAndTagsAreRemoved() {
        XCTAssertEqual(Command.clean("<instruction>\nmake it formal</instruction>\n<text>\nDear Noor.</text>"), "Dear Noor.")
        XCTAssertEqual(Command.clean("<text>Dear Noor,  \nHello.</text>"), "Dear Noor,\nHello.")
        XCTAssertEqual(Command.clean("Use <b>bold</b> here."), "Use <b>bold</b> here.")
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
        XCTAssertEqual(Set(Provider.onThisMac + Provider.freeWithKey + Provider.paid), Set(Provider.allCases))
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

    func testOwnNameIsSpelledRight() {
        for (said, want) in [
            ("Inspect the UI of Soto and tell me what's wrong.", "Inspect the UI of Sotto and tell me what's wrong."),
            ("Is Soto open? I like Soto's icon.", "Is Sotto open? I like Sotto's icon."),
            ("Improve the UI for Soto, the app. Soto", "Improve the UI for Sotto, the app. Sotto"),
        ] { XCTAssertEqual(TextRules.spellOwnName(said, []), want) }
    }

    func testPeopleCalledSotoKeepTheirName() {
        for said in ["Juan Soto hit a home run.", "Ask Mr. Soto.", "Hernando de Soto", "Soto Zen", "Sotogrande", "chicken soto"] {
            XCTAssertEqual(TextRules.spellOwnName(said, []), said)
        }
        XCTAssertEqual(TextRules.spellOwnName("Call Soto. I saw Soto", [WordEntry(word: "Soto")]), "Call Soto. I saw Soto")
    }

    func testEmailsOpenWithCapitals() {
        func check(_ text: String, _ expected: String, words: [String] = []) {
            XCTAssertEqual(TextRules.capitalizeOpening(text, words), expected)
        }
        check("Hi Noor,\n\nthanks for the first draft.", "Hi Noor,\n\nThanks for the first draft.")
        check("hey team!\ncan we move it?", "Hey team!\nCan we move it?")
        check("hi Noor, thanks for the draft.", "Hi Noor, thanks for the draft.")
        check("Good morning Ana,  \n\ni’m running late.", "Good morning Ana,  \n\nI’m running late.")
        for same in ["Hi Noor, thanks for the draft.", "Hi Noor,\n\nThanks!", "Hi Noor,\n\niPhone sales are up.",
                     "Hi Anna,\n\nvielen Dank für den Entwurf, ich melde mich morgen.", "High hopes\nare fine.", "iPhone sales are up.", "sotto.app is live"] {
            check(same, same)
        }
        check("Hi Sam,\n\nnpm is down.", "Hi Sam,\n\nnpm is down.", words: ["npm"])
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

final class WordLineTests: XCTestCase {
    /// What Apple's recogniser really sent for one spoken sentence, corrections included.
    private let heard = ["Cell", "So I", "So I was", "So I was thinking", "So I was thinking we should",
                         "So I was thinking we should probably meet at three", "So I was thinking we should probably meet at 3:30",
                         "So I was thinking we should probably meet at 3:30 on Friday and bring the design",
                         "So I was thinking we should probably meet at 3:30 on Friday and bring the designs with us"]

    private func update(_ line: inout WordLine, _ text: String) { line.update(text) { CGFloat($0.count) * 7 } }

    func testEarlierWordsOnlyMoveLeft() {
        var line = WordLine()
        for text in heard {
            let before = line
            update(&line, text)
            XCTAssertGreaterThanOrEqual(line.length, before.length, text)
            // On screen the pill is centred, so a word sits at x - slide - visible / 2.
            for (old, new) in zip(before.words, line.words) where old.text == new.text {
                XCTAssertLessThanOrEqual(new.x - line.slide - line.visible / 2, old.x - before.slide - before.visible / 2, new.text)
            }
        }
        XCTAssertEqual(line.words.map(\.text).joined(separator: " "), heard.last)
        XCTAssertEqual(line.visible, WordLine.maxWidth)
    }

    func testBigCorrectionClosesTheGap() {
        var line = WordLine()
        update(&line, "a very long first guess")
        update(&line, "short")
        XCTAssertEqual(line.length, 35)
        update(&line, "")
        XCTAssertTrue(line.drawn.isEmpty)
    }

    func testOnlyDrawsWordsNearTheView() {
        var line = WordLine()
        update(&line, Array(repeating: "word", count: 500).joined(separator: " "))
        XCTAssertLessThan(line.drawn.count, 20)
        XCTAssertEqual(line.drawn.last, line.words.last)
    }

    func testCorrectedWordIsANewWordButALongerOneIsNot() {
        var line = WordLine()
        update(&line, "at three design")
        let before = line.words.map(\.id)
        update(&line, "at 3:30 designs")
        XCTAssertEqual(line.words[0].id, before[0])
        XCTAssertFalse(before.contains(line.words[1].id))
        XCTAssertEqual(line.words[2].id, before[2])
        XCTAssertEqual(Set(line.words.map(\.id)).count, 3)
    }
}

final class EditsTests: XCTestCase {
    private func dropped(_ raw: String, _ text: String) -> [String] {
        let words = raw.split(separator: " ").map(String.init)
        return zip(words, Edits.kept(words, in: text.split(separator: " ").map(String.init))).filter { !$1 }.map(\.0)
    }

    func testStrikesOnlyWhatWasDropped() {
        XCTAssertEqual(dropped("um so I think we should, uh, ship it friday", "So I think we should ship it Friday."), ["um", "uh,"])
        XCTAssertEqual(dropped("meet at three thirty", "Meet at 3:30."), ["three", "thirty"])
        XCTAssertEqual(dropped("hello there", "Hello there!"), [])
    }

    func testACommandIsNotAnEdit() {
        XCTAssertEqual(dropped("Sotto make this more formal", "Dear all, please find the report attached."), [])
        XCTAssertEqual(dropped("", "Anything"), [])
    }

    func testMarkedTextKeepsEveryWord() {
        XCTAssertEqual(String(Edits.marked("um  hello\nthere", against: "Hello there").characters), "um hello there")
    }
}

final class RecommendedEngineTests: XCTestCase {
    func testFitsTheMacAndTheLanguages() {
        XCTAssertEqual(Provider.recommended(languages: ["en", "de"], appleSilicon: true, appleModel: true), .parakeet)
        XCTAssertEqual(Provider.recommended(languages: ["en", "am"], appleSilicon: true, appleModel: true), .whisper)
        XCTAssertEqual(Provider.recommended(languages: ["en"], appleSilicon: false, appleModel: true), .onDevice)
        XCTAssertEqual(Provider.recommended(languages: ["en"], appleSilicon: false, appleModel: false), .groq)
    }
}

final class WelcomeTests: XCTestCase {
    func testPiecesReadAsBothTexts() {
        let raw = "um so let's meet thursday uh at three", text = "So, let's meet on Thursday at 3."
        let pieces = Edits.pieces(raw, text)
        XCTAssertEqual(pieces.compactMap(\.said).joined(separator: " "), raw)
        XCTAssertEqual(pieces.compactMap(\.wrote).joined(separator: " "), text)
        XCTAssertEqual(pieces.filter { $0.wrote == nil }.compactMap(\.said), ["um", "uh", "three"])
        XCTAssertEqual(Set(pieces.map(\.id)).count, pieces.count)
        XCTAssertTrue(Edits.pieces("", "").isEmpty)
    }

    func testOffersYourLanguagesFirst() {
        let offered = LanguagesStep.offer(["am"], mac: ["sv-SE", "xx-YY", "en-US"])
        XCTAssertEqual(Array(offered.prefix(3)), ["am", "sv", "en"])
        XCTAssertEqual(Set(offered).count, offered.count)
        XCTAssertFalse(offered.contains("xx"))
    }

    /// At every common refresh rate the opening ends on the logo, at full size.
    /// (Catching up on a frame from before a scene change once made sizes NaN,
    /// and the bars vanished.)
    @MainActor func testOpeningEndsOnTheLogo() {
        let size = CGSize(width: 1080, height: 720)
        for rate in [24.0, 30, 60, 75, 120, 144] {
            let line = VoiceLine()
            var t = 1000.0, bars: [VoiceLine.Bar] = []
            for (scene, seconds) in [(VoiceLine.Scene.dark, 0.6), (.dot, 1.5), (.line, 0.7), (.swell, 1.2), (.zoom, 1.4), (.mark, 2.5)] {
                for _ in 0..<Int(seconds * rate) {
                    t += 1 / rate
                    bars = line.bars(at: t, in: size, scene: scene)
                }
                if scene == .swell { XCTAssertGreaterThan(bars.map(\.rect.height).max()!, 40, "\(rate) Hz") }
            }
            XCTAssertEqual(bars.map(\.rect.height).max()!, 190, accuracy: 2, "\(rate) Hz")
            let shown = bars.filter { $0.opacity > 0.01 }
            XCTAssertEqual(shown.count, 5, "\(rate) Hz")
            XCTAssertTrue(shown.allSatisfy { abs($0.rect.width - 25) < 1 && $0.opacity > 0.98 }, "\(rate) Hz")
            XCTAssertEqual((shown.first!.rect.minX + shown.last!.rect.maxX) / 2, 540, accuracy: 6, "\(rate) Hz")
            for (a, b) in zip(shown, shown.dropFirst()) { XCTAssertGreaterThan(b.rect.minX, a.rect.maxX + 10, "bars apart") }
        }
    }

    /// Whatever scene follows whatever, bars stay finite and near the window.
    @MainActor func testLineNeverBlowsUp() {
        let line = VoiceLine(), size = CGSize(width: 1080, height: 720)
        var t = 0.0
        for scene in [VoiceLine.Scene.dark, .dot, .line, .swell, .zoom, .mark, .voice, .progress(0.4), .thinking, .mark, .swell] {
            line.level = 1
            line.kick()
            for step in [1.0 / 120, 1.0 / 30, 5] { // smooth, choppy, and a long stall
                for _ in 0..<20 {
                    t += step
                    for bar in line.bars(at: t, in: size, scene: scene) {
                        XCTAssertTrue(bar.rect.width > 0 && bar.rect.height > 0 && bar.rect.minX.isFinite, "\(scene) \(bar.rect)")
// Up close the rest of the wave is off to the side; nothing is ever taller than the window.
                        XCTAssertTrue(bar.rect.height < 720 && abs(bar.rect.midX) < 4000, "\(scene) \(bar.rect)")
                    }
                }
            }
        }
    }
}
