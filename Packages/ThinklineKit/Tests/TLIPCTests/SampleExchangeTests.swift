import XCTest
@testable import TLIPC

final class SampleExchangeTests: XCTestCase {
    func testCoreWritesASampleAndAClientReadsItBack() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        try SampleRecordStore.save(.hello, in: directory)
        let server = CoreSocketServer(directory: directory)
        try server.start()
        defer { server.stop() }

        let record = try CoreSocketClient.readSample(in: directory)
        XCTAssertEqual(record, .hello)
        XCTAssertEqual(try SampleRecordStore.load(from: directory), .hello)

        let denied = try CoreSocketClient.send(
            IPCRequest(operation: .writeSample, text: "A client must not write."),
            in: directory
        )
        XCTAssertFalse(denied.ok)
        XCTAssertEqual(denied.error, "readersCannotWrite")
        XCTAssertNil(denied.record)
        XCTAssertEqual(try SampleRecordStore.load(from: directory), .hello)
    }

    func testQuitRemovesTheSocketAndStartupReplacesAStaleOne() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try SampleRecordStore.save(.hello, in: directory)
        let socket = IPCLocations.socketURL(in: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        FileManager.default.createFile(atPath: socket.path, contents: Data("stale".utf8))

        let server = CoreSocketServer(directory: directory)
        try server.start()
        XCTAssertEqual(try CoreSocketClient.readSample(in: directory), .hello)

        server.stop()
        XCTAssertFalse(FileManager.default.fileExists(atPath: socket.path))
        XCTAssertThrowsError(try CoreSocketClient.readSample(in: directory)) { error in
            XCTAssertEqual(error as? IPCError, .coreNotRunning)
        }
    }

    func testAMissingCoreIsReported() {
        let directory = temporaryDirectory()
        XCTAssertThrowsError(try CoreSocketClient.readSample(in: directory)) { error in
            XCTAssertEqual(error as? IPCError, .coreNotRunning)
        }
    }

    /// `/tmp` stays short enough for a Unix socket path. The system temp
    /// folder on a Mac can be longer than `sun_path` allows.
    private func temporaryDirectory() -> URL {
        let name = String(UUID().uuidString.prefix(8))
        return URL(fileURLWithPath: "/tmp/tl-\(name)", isDirectory: true)
    }
}