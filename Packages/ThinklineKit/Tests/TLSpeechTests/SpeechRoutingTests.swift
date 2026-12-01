import XCTest
import TLModel
@testable import TLSpeech

final class SpeechRoutingTests: XCTestCase {
    func testHebrewUsesTheIvritModel() {
        XCTAssertEqual(SpeechRouting.modelID(for: .hebrew), SpeechRouting.hebrewModelID)
        XCTAssertEqual(SpeechRouting.modelID(for: .english), SpeechRouting.whisperTurboID)
        XCTAssertEqual(SpeechRouting.modelID(for: .russian), SpeechRouting.whisperTurboID)
        XCTAssertNotEqual(SpeechRouting.hebrewModelID, SpeechRouting.whisperTurboID)
    }
}
