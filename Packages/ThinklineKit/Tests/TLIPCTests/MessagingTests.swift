import XCTest
@testable import TLIPC

final class MessagingTests: XCTestCase {
    func testAWriteReachesASubscriber() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let memory = MemoryCommands()
        let server = CoreSocketServer(directory: directory, handler: memory.handle)
        try server.start()
        defer { server.stop() }

        let session = try CoreSocketClient.subscribe(in: directory)
        defer { session.close() }
        XCTAssertTrue(session.entries.isEmpty)

        let created = try CoreSocketClient.send(
            IPCRequest(operation: .createEntry, text: "Buy milk", language: "en"),
            in: directory
        )
        XCTAssertTrue(created.ok)
        let createdEvent = try session.receive()
        XCTAssertEqual(createdEvent.change.kind, "entry")
        XCTAssertEqual(createdEvent.change.action, "created")
        XCTAssertEqual(createdEvent.change.entry?.text, "Buy milk")

        let updated = try CoreSocketClient.send(
            IPCRequest(operation: .updateEntry, text: "Buy oat milk", recordID: created.change?.id),
            in: directory
        )
        XCTAssertTrue(updated.ok)
        XCTAssertEqual(try session.receive().change.entry?.text, "Buy oat milk")

        let task = try CoreSocketClient.send(
            IPCRequest(operation: .createTask, text: "Shop"),
            in: directory
        )
        XCTAssertTrue(task.ok)
        XCTAssertEqual(try session.receive().change.task?.status, "open")

        let renamed = try CoreSocketClient.send(
            IPCRequest(operation: .updateTask, text: "Groceries", recordID: task.change?.id),
            in: directory
        )
        XCTAssertTrue(renamed.ok)
        XCTAssertEqual(try session.receive().change.task?.title, "Groceries")

        let completed = try CoreSocketClient.send(
            IPCRequest(operation: .completeTask, recordID: task.change?.id),
            in: directory
        )
        XCTAssertTrue(completed.ok)
        let completedEvent = try session.receive()
        XCTAssertEqual(completedEvent.change.kind, "task")
        XCTAssertEqual(completedEvent.change.action, "completed")
        XCTAssertEqual(completedEvent.change.task?.status, "done")

        let rejected = try CoreSocketClient.send(
            IPCRequest(operation: .updateEntry, text: "Missing", recordID: "nope"),
            in: directory
        )
        XCTAssertFalse(rejected.ok)
        XCTAssertNil(rejected.change)
    }

    func testASubscriberReconnectsWhenCoreStarts() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let memory = MemoryCommands()
        let connection = CoreConnection(directory: directory, retryInterval: 0.05)
        let phases = PhaseLog()
        connection.start { phase in
            phases.add(phase)
        } onEntries: { _ in
        }
        defer { connection.stop() }

        waitUntil { phases.values.contains(.coreNotRunning) }

        let server = CoreSocketServer(directory: directory, handler: memory.handle)
        try server.start()
        waitUntil { phases.values.contains(.live) }

        server.stop()
        waitUntil { phases.values.filter { $0 == .coreNotRunning }.count >= 2 }

        try server.start()
        waitUntil { phases.values.filter { $0 == .live }.count >= 2 }
        server.stop()
    }

    private func waitUntil(_ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if condition() {
                return
            }
            Thread.sleep(forTimeInterval: 0.02)
        }
        XCTFail("Timed out waiting for Core")
    }

    private func temporaryDirectory() -> URL {
        let name = String(UUID().uuidString.prefix(8))
        return URL(fileURLWithPath: "/tmp/tl-\(name)", isDirectory: true)
    }
}

private final class PhaseLog: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [CoreConnection.Phase] = []

    var values: [CoreConnection.Phase] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    func add(_ phase: CoreConnection.Phase) {
        lock.lock()
        stored.append(phase)
        lock.unlock()
    }
}

private final class MemoryCommands: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [IPCEntrySummary] = []
    private var tasks: [IPCTaskSummary] = []

    func handle(_ request: IPCRequest) -> IPCResponse {
        lock.lock()
        defer { lock.unlock() }
        switch request.operation {
        case .subscribe, .listEntries:
            return IPCResponse(id: request.id, ok: true, entries: entries)
        case .createEntry:
            guard let text = request.text, !text.isEmpty else {
                return IPCResponse(id: request.id, ok: false, error: "invalid")
            }
            let entry = IPCEntrySummary(id: UUID().uuidString, text: text, occurredAt: Date())
            entries.insert(entry, at: 0)
            return IPCResponse(
                id: request.id,
                ok: true,
                change: IPCChange(kind: "entry", action: "created", id: entry.id, entry: entry)
            )
        case .updateEntry:
            guard let id = request.recordID, let text = request.text,
                  let index = entries.firstIndex(where: { $0.id == id }) else {
                return IPCResponse(id: request.id, ok: false, error: "unknown")
            }
            entries[index].text = text
            let entry = entries[index]
            return IPCResponse(
                id: request.id,
                ok: true,
                change: IPCChange(kind: "entry", action: "updated", id: id, entry: entry)
            )
        case .updateTask:
            guard let id = request.recordID, let title = request.text,
                  let index = tasks.firstIndex(where: { $0.id == id }) else {
                return IPCResponse(id: request.id, ok: false, error: "unknown")
            }
            tasks[index].title = title
            let renamed = tasks[index]
            return IPCResponse(
                id: request.id,
                ok: true,
                change: IPCChange(kind: "task", action: "updated", id: id, task: renamed)
            )
        case .createTask:
            guard let title = request.text, !title.isEmpty else {
                return IPCResponse(id: request.id, ok: false, error: "invalid")
            }
            let task = IPCTaskSummary(id: UUID().uuidString, title: title, status: "open")
            tasks.append(task)
            return IPCResponse(
                id: request.id,
                ok: true,
                change: IPCChange(kind: "task", action: "created", id: task.id, task: task)
            )
        case .completeTask:
            guard let id = request.recordID, let index = tasks.firstIndex(where: { $0.id == id }) else {
                return IPCResponse(id: request.id, ok: false, error: "unknown")
            }
            tasks[index].status = "done"
            let task = tasks[index]
            return IPCResponse(
                id: request.id,
                ok: true,
                change: IPCChange(kind: "task", action: "completed", id: id, task: task)
            )
        default:
            return IPCResponse(id: request.id, ok: false, error: "unsupported")
        }
    }
}
