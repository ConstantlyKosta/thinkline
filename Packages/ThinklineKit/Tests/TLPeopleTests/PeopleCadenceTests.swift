import XCTest
import TLModel
@testable import TLPeople

final class PeopleCadenceTests: XCTestCase {
    func testAPersonIsOverdueAfterTheCadence() {
        let last = Date(timeIntervalSince1970: 0)
        let person = PersonContact(id: RecordID("ada"), lastContactAt: last, cadenceDays: 7)
        let day: TimeInterval = 24 * 60 * 60
        XCTAssertFalse(PeopleCadence.isOverdue(person, now: last.addingTimeInterval(7 * day)))
        XCTAssertTrue(PeopleCadence.isOverdue(person, now: last.addingTimeInterval(7 * day + 1)))

        let noNudge = PersonContact(id: RecordID("ada"), lastContactAt: last, cadenceDays: 0)
        XCTAssertFalse(PeopleCadence.isOverdue(noNudge, now: last.addingTimeInterval(365 * day)))
    }
}
