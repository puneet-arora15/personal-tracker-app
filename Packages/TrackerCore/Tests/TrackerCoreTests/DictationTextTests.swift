import XCTest
@testable import TrackerCore

final class DictationTextTests: XCTestCase {
    func testGrowingPhraseReplacesItself() {
        var d = DictationText()
        d.hear("Buy")
        d.hear("Buy milk")
        d.hear("Buy milk and eggs")
        XCTAssertEqual(d.text, "Buy milk and eggs")
    }

    func testSpeechFollowsTypedText() {
        var d = DictationText(existing: "For Friday: ")
        XCTAssertEqual(d.text, "For Friday:")
        d.hear("call the plumber")
        XCTAssertEqual(d.text, "For Friday: call the plumber")
    }

    func testWordsBeforeAPauseAreKeptWhenTheRecogniserStartsOver() {
        var d = DictationText()
        d.hear("Buy milk", phraseEnded: true)
        d.hear("Call")
        d.hear("Call the plumber", phraseEnded: true)
        d.hear("Book badminton")
        XCTAssertEqual(d.text, "Buy milk Call the plumber Book badminton")
    }

    func testNextPhraseMayStartWithTheSameWord() {
        var d = DictationText()
        d.hear("Buy milk", phraseEnded: true)
        d.hear("Buy")
        d.hear("Buy eggs")
        XCTAssertEqual(d.text, "Buy milk Buy eggs")
    }

    func testRecogniserThatKeepsGoingAfterAPauseIsNotDoubled() {
        var d = DictationText()
        d.hear("Buy milk", phraseEnded: true)
        d.hear("Buy milk, call the plumber")
        XCTAssertEqual(d.text, "Buy milk, call the plumber")
    }

    func testStartingOverWithoutAPauseMarker() {
        var d = DictationText()
        d.hear("Buy milk and some eggs")
        d.hear("Call")
        XCTAssertEqual(d.text, "Buy milk and some eggs Call")
    }

    func testRewordingIsNotAFreshStart() {
        var d = DictationText()
        d.hear("By milk")
        d.hear("Buy milk")
        XCTAssertEqual(d.text, "Buy milk")
    }

    func testEmptyResultKeepsWhatWasHeard() {
        var d = DictationText()
        d.hear("Buy milk")
        d.hear("", phraseEnded: true)
        d.hear("Eggs")
        XCTAssertEqual(d.text, "Buy milk Eggs")
    }
}
