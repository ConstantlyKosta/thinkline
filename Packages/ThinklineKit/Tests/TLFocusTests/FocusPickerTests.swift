import XCTest
import TLModel
@testable import TLFocus

final class FocusPickerTests: XCTestCase {
    func testTheOpenTaskWithTheHighestPriorityIsCurrent() {
        let tasks = [
            TaskSnapshot(id: RecordID("low"), title: "Low", isOpen: true, priority: 1),
            TaskSnapshot(id: RecordID("done"), title: "Done", isOpen: false, priority: 9),
            TaskSnapshot(id: RecordID("high"), title: "High", isOpen: true, priority: 3),
        ]
        XCTAssertEqual(FocusPicker.currentTask(in: tasks)?.id, RecordID("high"))
        XCTAssertNil(FocusPicker.currentTask(in: []))
    }
}
