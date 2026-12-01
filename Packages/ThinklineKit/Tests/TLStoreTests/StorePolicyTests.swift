import XCTest
@testable import TLStore

final class StorePolicyTests: XCTestCase {
    func testOnlyCoreMayWriteTheDatabase() throws {
        try StorePolicy.authorizeWrite(.writer)
        XCTAssertThrowsError(try StorePolicy.authorizeWrite(.reader)) { error in
            XCTAssertEqual(error as? StoreError, .readersCannotWrite)
        }
        XCTAssertEqual(StorePolicy.appGroupIdentifier, "group.app.thinkline")
        XCTAssertEqual(
            StorePolicy.databasePath(in: "/group/"),
            "/group/thinkline.sqlite"
        )
    }
}
