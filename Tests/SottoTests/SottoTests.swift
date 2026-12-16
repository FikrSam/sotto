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
