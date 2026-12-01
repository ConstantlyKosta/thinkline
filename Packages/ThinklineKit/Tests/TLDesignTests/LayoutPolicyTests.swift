import XCTest
import TLModel
@testable import TLDesign

final class LayoutPolicyTests: XCTestCase {
    func testHebrewIsMirroredAndThePlaceholderKeepsItsText() {
        XCTAssertTrue(LayoutPolicy.usesLeadingAndTrailing)
        XCTAssertTrue(LayoutPolicy.isMirrored(.hebrew))
        XCTAssertFalse(LayoutPolicy.isMirrored(.english))
        XCTAssertFalse(LayoutPolicy.isMirrored(.russian))

        let screen = PlaceholderScreen(title: "אנשים", message: "האנשים בחייך יופיעו כאן.")
        XCTAssertEqual(screen.title, "אנשים")
        XCTAssertEqual(screen.message, "האנשים בחייך יופיעו כאן.")
    }
}
