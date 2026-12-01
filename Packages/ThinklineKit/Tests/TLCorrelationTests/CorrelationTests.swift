import XCTest
@testable import TLCorrelation

final class CorrelationTests: XCTestCase {
    func testACorrelationNeverStatesACause() {
        let tooSmall = Correlation.assess(sampleCount: 7, coefficient: 0.9)
        XCTAssertNil(tooSmall.coefficient)
        XCTAssertFalse(tooSmall.statesCause)

        let enough = Correlation.assess(sampleCount: 8, coefficient: 0.4)
        XCTAssertEqual(enough.coefficient, 0.4)
        XCTAssertFalse(enough.statesCause)
        XCTAssertTrue(enough.note.contains("not a cause"))
    }
}
