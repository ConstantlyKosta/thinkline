import XCTest
@testable import TLModel

final class LanguageTests: XCTestCase {
    func testHebrewIsRightToLeftAndSensitiveDataStaysOnTheMac() {
        XCTAssertTrue(Language.hebrew.isRightToLeft)
        XCTAssertFalse(Language.english.isRightToLeft)
        XCTAssertFalse(Language.russian.isRightToLeft)
        XCTAssertEqual(Set(Language.allCases.map(\.rawValue)), ["en", "ru", "he"])

        XCTAssertTrue(DataSensitivity.private.staysOnThisMac)
        XCTAssertTrue(DataSensitivity.health.staysOnThisMac)
        XCTAssertTrue(DataSensitivity.people.staysOnThisMac)
        XCTAssertFalse(DataSensitivity.ordinary.staysOnThisMac)

        XCTAssertEqual(RecordKind.allCases.count, 10)
        XCTAssertEqual(RecordID("note-1"), RecordID(rawValue: "note-1"))
    }
}
