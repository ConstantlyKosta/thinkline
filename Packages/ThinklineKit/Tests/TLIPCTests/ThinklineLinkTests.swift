import XCTest
import TLModel
@testable import TLIPC

final class ThinklineLinkTests: XCTestCase {
    func testPersonLinkRoundTrips() {
        let link = ThinklineLink.person(RecordID("ada"))
        let url = ThinklineLinks.url(for: link)
        XCTAssertEqual(url.absoluteString, "thinkline://person/ada")
        XCTAssertEqual(ThinklineLinks.parse(url), link)
        XCTAssertNil(ThinklineLinks.parse(URL(string: "https://example.com/person/ada")!))
        XCTAssertNil(ThinklineLinks.parse(URL(string: "thinkline://unknown/ada")!))
    }
}
