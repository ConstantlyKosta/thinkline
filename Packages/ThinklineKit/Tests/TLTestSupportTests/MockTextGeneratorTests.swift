import XCTest
@testable import TLTestSupport

final class MockTextGeneratorTests: XCTestCase {
    func testTheMockReturnsTheScriptedReply() {
        let generator = MockTextGenerator(reply: "{\"tasks\":[]}")
        XCTAssertEqual(generator.generate(prompt: "extract"), "{\"tasks\":[]}")
    }
}
