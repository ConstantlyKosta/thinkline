import XCTest
@testable import TLSpeech

final class TranscriptScoreTests: XCTestCase {
    func testAnExactNoteHasNoWordError() {
        XCTAssertEqual(
            TranscriptScore.wordErrorRate(hypothesis: "Buy milk tomorrow.", reference: "buy milk tomorrow"),
            0
        )
        XCTAssertEqual(TranscriptScore.maximumWordErrorRate, 0.20)
    }

    func testOneWrongWordInFiveIsUnderTheLimit() {
        let rate = TranscriptScore.wordErrorRate(
            hypothesis: "Please buy milk and eggs tomorrow",
            reference: "Please buy milk and bread tomorrow"
        )
        XCTAssertEqual(rate, 1.0 / 6.0, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(rate, TranscriptScore.maximumWordErrorRate)
    }
}
