import XCTest
import TLModel
@testable import TLStore

final class TimelineTests: XCTestCase {
    private let due = Date(timeIntervalSince1970: 1_700_000_000)
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: "/tmp/tl-db-\(String(UUID().uuidString.prefix(8)))", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testALongTaskEntersCurrentAndFireEarlier() {
        let long = task(expected: 2 * 86_400)
        let short = task(expected: 2 * 3_600)

        let threeDaysBefore = due.addingTimeInterval(-(3 * 86_400))
        XCTAssertEqual(long.timelineZone(at: threeDaysBefore), .current)
        XCTAssertEqual(short.timelineZone(at: threeDaysBefore), .later)

        let thirtySixHoursBefore = due.addingTimeInterval(-(36 * 3_600))
        XCTAssertEqual(long.timelineZone(at: thirtySixHoursBefore), .fire)
        XCTAssertEqual(short.timelineZone(at: thirtySixHoursBefore), .later)

        let oneHourBefore = due.addingTimeInterval(-3_600)
        XCTAssertEqual(short.timelineZone(at: oneHourBefore), .fire)
        XCTAssertEqual(long.timelineZone(at: oneHourBefore), .fire)
    }

    func testTheDefaultWindowsFollowTheStartByTime() {
        let task = task(expected: 600)
        let startBy = due.addingTimeInterval(-600)
        XCTAssertEqual(task.timelineZone(at: startBy.addingTimeInterval(-3_600)), .current)
        XCTAssertEqual(task.timelineZone(at: startBy.addingTimeInterval(-3_601)), .later)
        XCTAssertEqual(task.timelineZone(at: startBy), .fire)
        XCTAssertEqual(task.timelineZone(at: due), .fire)
        XCTAssertEqual(task.timelineZone(at: due.addingTimeInterval(1)), .expired)
    }

    func testCustomThresholdsMoveTheWindows() {
        let task = task(expected: 10 * 3_600)
        let thresholds = TimelineThresholds(
            currentLeadFactor: 2,
            fireLeadFactor: 0.5,
            minimumCurrentLead: 0,
            minimumFireLead: 0
        )
        let startBy = due.addingTimeInterval(-(10 * 3_600))
        XCTAssertEqual(
            task.timelineZone(at: startBy.addingTimeInterval(-(20 * 3_600)), thresholds: thresholds),
            .current
        )
        XCTAssertEqual(
            task.timelineZone(at: startBy.addingTimeInterval(-(5 * 3_600)), thresholds: thresholds),
            .fire
        )
        XCTAssertEqual(
            task.timelineZone(at: startBy.addingTimeInterval(-(20 * 3_600 + 1)), thresholds: thresholds),
            .later
        )
    }

    func testATaskWithNoDueDateStaysLaterAndAFinishedTaskHasNoZone() {
        var open = StoredTask(id: RecordID("loose"), title: "Loose")
        XCTAssertEqual(open.timelineZone(at: due), .later)
        open.status = .done
        XCTAssertNil(open.timelineZone(at: due.addingTimeInterval(10_000)))
    }

    func testExpiredStaysExpiredUntilCompleteEvenWhenProgressIsSet() {
        var task = task(expected: 3_600)
        let afterDue = due.addingTimeInterval(60)
        task.progress = 1
        XCTAssertEqual(task.timelineZone(at: afterDue), .expired)
        task.status = .done
        task.completedAt = afterDue
        XCTAssertNil(task.timelineZone(at: afterDue))
    }

    func testLoggingTimeAddsToTheTotalAndAnEditIsKept() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        var task = task(expected: 3_600)
        try store.saveTask(task)
        let start = due.addingTimeInterval(-1_800)
        _ = try store.logTime(taskID: task.recordID, startedAt: start, endedAt: due)
        task = try XCTUnwrap(try store.task(id: task.recordID))
        XCTAssertEqual(task.actualTimeSpent, 1_800)

        task.actualTimeSpent = 600
        try store.saveTask(task)
        _ = try store.logTime(
            taskID: task.recordID,
            startedAt: due,
            endedAt: due.addingTimeInterval(600)
        )
        task = try XCTUnwrap(try store.task(id: task.recordID))
        XCTAssertEqual(task.actualTimeSpent, 1_200)
        XCTAssertEqual(task.urgency, 0.25)
        XCTAssertEqual(task.importance, 0.75)
    }

    func testCompletingAnExpiredTaskWritesTheHallOfShame() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        let task = task(expected: 3_600)
        try store.saveTask(task)
        let completedAt = due.addingTimeInterval(5_400)
        XCTAssertEqual(try store.task(id: task.recordID)?.timelineZone(at: completedAt), .expired)

        let recorded = try XCTUnwrap(try store.completeTask(id: task.recordID, at: completedAt))
        XCTAssertEqual(recorded.taskId, "cook")
        XCTAssertEqual(recorded.dueAt, due)
        XCTAssertEqual(recorded.completedAt, completedAt)
        XCTAssertEqual(recorded.overdueSeconds, 5_400)

        let loaded = try XCTUnwrap(try store.task(id: task.recordID))
        XCTAssertEqual(loaded.status, .done)
        XCTAssertNil(loaded.timelineZone(at: completedAt))
        XCTAssertEqual(try store.hallOfShame().count, 1)

        _ = try store.completeTask(id: task.recordID, at: completedAt.addingTimeInterval(100))
        XCTAssertEqual(try store.hallOfShame().count, 1)
        XCTAssertEqual(try store.hallOfShame().first?.overdueSeconds, 5_400)
    }

    func testFinishingOnTimeDoesNotEnterTheHallOfShame() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        let task = task(expected: 3_600)
        try store.saveTask(task)
        let recorded = try store.completeTask(id: task.recordID, at: due)
        XCTAssertNil(recorded)
        XCTAssertTrue(try store.hallOfShame().isEmpty)
        XCTAssertEqual(try store.task(id: task.recordID)?.status, .done)
    }

    func testASliderOutsideZeroToOneIsRejected() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        var task = task(expected: nil)
        task.urgency = 1.2
        XCTAssertThrowsError(try store.saveTask(task)) { error in
            XCTAssertEqual(error as? StoreError, .invalidTask)
        }
    }

    func testAReaderCannotCompleteATask() throws {
        let writer = try ThinklineStore.open(at: directory, role: .writer)
        let task = task(expected: 3_600)
        try writer.saveTask(task)
        let reader = try ThinklineStore.open(at: directory, role: .reader)
        XCTAssertThrowsError(try reader.completeTask(id: task.recordID, at: due.addingTimeInterval(1))) { error in
            XCTAssertEqual(error as? StoreError, .readersCannotWrite)
        }
        XCTAssertTrue(try reader.hallOfShame().isEmpty)
    }

    private func task(expected: TimeInterval?) -> StoredTask {
        StoredTask(
            id: RecordID("cook"),
            title: "Cook",
            dueAt: due,
            urgency: 0.25,
            importance: 0.75,
            expectedDuration: expected
        )
    }
}
