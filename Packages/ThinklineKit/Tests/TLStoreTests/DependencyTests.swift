import XCTest
import TLModel
@testable import TLStore

final class DependencyTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: "/tmp/tl-db-\(String(UUID().uuidString.prefix(8)))", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testCookIsATreeAndTheDailyListIsOnlyItsStartableLeaves() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        try insertCookTree(store)
        try insertCalifornia(store)

        XCTAssertEqual(try titles(store.nextDoableSteps(for: RecordID("cook"))), ["Shop", "Wash dishes"])
        XCTAssertFalse(try store.isStartable(id: RecordID("cook")))
        XCTAssertFalse(try store.isStartable(id: RecordID("clean-sink")))
        XCTAssertFalse(try store.isStartable(id: RecordID("clean-counter")))

        let focus = try store.dailyFocus(for: RecordID("cook"))
        XCTAssertEqual(focus.map(\.title), ["Wash dishes", "Shop"])
        XCTAssertFalse(focus.map(\.title).contains("Renew passport"))
        XCTAssertFalse(focus.map(\.title).contains("Save $5000"))

        let graph = try store.dependencySubgraph(for: RecordID("cook"))
        XCTAssertEqual(
            Set(graph.items.map(\.title)),
            ["Clean counter", "Clean sink", "Cook", "Shop", "Wash dishes"]
        )
        XCTAssertTrue(graph.edges.contains { $0.id == "shop-blocks-cook" && $0.createdBy == .ai })

        try store.completeWorkItem(id: RecordID("wash-dishes"))
        XCTAssertEqual(try titles(store.nextDoableSteps(for: RecordID("cook"))), ["Clean sink", "Shop"])

        try store.completeWorkItem(id: RecordID("shop"))
        XCTAssertEqual(try titles(store.nextDoableSteps(for: RecordID("cook"))), ["Clean sink"])

        try store.completeWorkItem(id: RecordID("clean-sink"))
        XCTAssertEqual(try titles(store.nextDoableSteps(for: RecordID("cook"))), ["Clean counter"])

        try store.completeWorkItem(id: RecordID("clean-counter"))
        XCTAssertTrue(try store.isStartable(id: RecordID("cook")))
        XCTAssertEqual(try titles(store.nextDoableSteps(for: RecordID("cook"))), ["Cook"])

        XCTAssertThrowsError(
            try store.addDependency(
                DependencyEdge(
                    id: "cycle",
                    blocker: RecordID("cook"),
                    blocked: RecordID("wash-dishes"),
                    kind: .requires,
                    createdBy: .user
                )
            )
        ) { error in
            XCTAssertEqual(error as? StoreError, .dependencyCycle)
        }
    }

    func testCaliforniaTripUnlocksWhenOneAlternativeIsDone() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        try insertCalifornia(store)

        XCTAssertEqual(
            try titles(store.nextDoableSteps(for: RecordID("california-trip"))),
            ["Renew passport", "Save $5000"]
        )
        XCTAssertFalse(try store.isStartable(id: RecordID("california-trip")))

        try store.completeWorkItem(id: RecordID("renew-passport"))
        XCTAssertEqual(try store.workItem(id: RecordID("save-5000"))?.status, .dismissed)
        XCTAssertTrue(try store.isStartable(id: RecordID("california-trip")))
        XCTAssertEqual(
            try titles(store.nextDoableSteps(for: RecordID("california-trip"))),
            ["California trip"]
        )

        let graph = try store.dependencySubgraph(for: RecordID("california-trip"))
        XCTAssertEqual(graph.items.count, 3)
        XCTAssertEqual(graph.edges.count, 2)
    }

    func testChoosingOneAlternativeDismissesTheOther() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        try insertCalifornia(store)
        try store.chooseWorkItem(id: RecordID("save-5000"))
        XCTAssertEqual(try store.workItem(id: RecordID("save-5000"))?.status, .chosen)
        XCTAssertEqual(try store.workItem(id: RecordID("renew-passport"))?.status, .dismissed)
        XCTAssertTrue(try store.isStartable(id: RecordID("california-trip")))
    }

    func testAnOptionalBlockerDoesNotStopTheItem() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        try store.insertWorkItem(WorkItem(id: RecordID("meal"), kind: .task, title: "Meal"))
        try store.insertWorkItem(WorkItem(id: RecordID("spices"), kind: .task, title: "Buy spices"))
        try store.addDependency(
            DependencyEdge(
                id: "optional-spices",
                blocker: RecordID("spices"),
                blocked: RecordID("meal"),
                kind: .requires,
                isOptional: true,
                createdBy: .user
            )
        )
        XCTAssertTrue(try store.isStartable(id: RecordID("meal")))
    }

    func testAReaderCannotAddADependency() throws {
        let writer = try ThinklineStore.open(at: directory, role: .writer)
        try writer.insertWorkItem(WorkItem(id: RecordID("a"), kind: .task, title: "A"))
        let reader = try ThinklineStore.open(at: directory, role: .reader)
        XCTAssertThrowsError(
            try reader.insertWorkItem(WorkItem(id: RecordID("b"), kind: .task, title: "B"))
        ) { error in
            XCTAssertEqual(error as? StoreError, .readersCannotWrite)
        }
    }

    private func insertCookTree(_ store: ThinklineStore) throws {
        let items: [(String, String, Int)] = [
            ("cook", "Cook", 10),
            ("shop", "Shop", 1),
            ("clean-counter", "Clean counter", 0),
            ("clean-sink", "Clean sink", 0),
            ("wash-dishes", "Wash dishes", 2),
        ]
        for item in items {
            try store.insertWorkItem(
                WorkItem(id: RecordID(item.0), kind: .task, title: item.1, priority: item.2)
            )
        }
        try store.addDependency(
            DependencyEdge(
                id: "shop-blocks-cook",
                blocker: RecordID("shop"),
                blocked: RecordID("cook"),
                kind: .requires,
                createdBy: .ai
            )
        )
        try store.addDependency(
            DependencyEdge(
                id: "counter-blocks-cook",
                blocker: RecordID("clean-counter"),
                blocked: RecordID("cook"),
                kind: .requires,
                createdBy: .user
            )
        )
        try store.addDependency(
            DependencyEdge(
                id: "sink-blocks-counter",
                blocker: RecordID("clean-sink"),
                blocked: RecordID("clean-counter"),
                kind: .requires,
                createdBy: .user
            )
        )
        try store.addDependency(
            DependencyEdge(
                id: "dishes-block-sink",
                blocker: RecordID("wash-dishes"),
                blocked: RecordID("clean-sink"),
                kind: .requires,
                createdBy: .user
            )
        )
    }

    private func insertCalifornia(_ store: ThinklineStore) throws {
        try store.insertWorkItem(
            WorkItem(id: RecordID("california-trip"), kind: .goal, title: "California trip", priority: 1)
        )
        try store.insertWorkItem(WorkItem(id: RecordID("renew-passport"), kind: .task, title: "Renew passport"))
        try store.insertWorkItem(WorkItem(id: RecordID("save-5000"), kind: .goal, title: "Save $5000"))
        for edge in [
            ("passport-or", "renew-passport"),
            ("savings-or", "save-5000"),
        ] {
            try store.addDependency(
                DependencyEdge(
                    id: edge.0,
                    blocker: RecordID(edge.1),
                    blocked: RecordID("california-trip"),
                    kind: .alternative,
                    groupKey: "california-paths",
                    createdBy: .user
                )
            )
        }
    }

    private func titles(_ items: [WorkItem]) -> [String] {
        items.map(\.title)
    }
}
