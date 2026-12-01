import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Core listens on `core.sock` inside the shared folder. Other apps connect.
///
/// A client cannot write. Core writes the sample record itself, then serves reads.
public final class CoreSocketServer: @unchecked Sendable {
    private let directory: URL
    private let queue = DispatchQueue(label: "app.thinkline.core.socket")
    private let lock = NSLock()
    private var listenFD: Int32 = -1
    private var stopped = true

    public init(directory: URL) {
        self.directory = directory
    }

    public func start() throws {
        stop()
        let fd = try UnixSocket.bindAndListen(at: IPCLocations.socketURL(in: directory))
        lock.lock()
        listenFD = fd
        stopped = false
        lock.unlock()
        queue.async { [weak self] in
            self?.acceptLoop(listenFD: fd)
        }
    }

    public func stop() {
        lock.lock()
        stopped = true
        let fd = listenFD
        listenFD = -1
        lock.unlock()
        if fd >= 0 {
            _ = shutdown(fd, Int32(SHUT_RDWR))
            _ = close(fd)
        }
        // Quit must not leave core.sock behind. A later start also removes a
        // leftover file before it binds, including one left by a crash.
        _ = unlink(IPCLocations.socketURL(in: directory).path)
    }

    private func acceptLoop(listenFD: Int32) {
        while true {
            lock.lock()
            let shouldStop = stopped
            lock.unlock()
            if shouldStop {
                break
            }
            let client = accept(listenFD, nil, nil)
            if client < 0 {
                break
            }
            reply(on: client)
            _ = close(client)
        }
    }

    private func reply(on client: Int32) {
        do {
            let body = try UnixSocket.readFrame(client)
            let request = try JSONDecoder().decode(IPCRequest.self, from: body)
            let response = response(for: request)
            try UnixSocket.writeFrame(client, JSONEncoder().encode(response))
        } catch {
            return
        }
    }

    private func response(for request: IPCRequest) -> IPCResponse {
        switch request.operation {
        case .writeSample:
            return IPCResponse(id: request.id, ok: false, error: "readersCannotWrite")
        case .readSample:
            do {
                let record = try SampleRecordStore.load(from: directory)
                return IPCResponse(id: request.id, ok: true, record: record)
            } catch {
                return IPCResponse(id: request.id, ok: false, error: "sampleMissing")
            }
        }
    }
}

public enum CoreSocketClient {
    public static func readSample(in directory: URL) throws -> SampleRecord {
        let response = try send(IPCRequest(operation: .readSample), in: directory)
        guard response.ok, let record = response.record else {
            throw IPCError.rejected(response.error ?? "unknown")
        }
        return record
    }

    public static func send(_ request: IPCRequest, in directory: URL) throws -> IPCResponse {
        let fd = try UnixSocket.connectSocket(to: IPCLocations.socketURL(in: directory))
        defer { _ = close(fd) }
        try UnixSocket.writeFrame(fd, JSONEncoder().encode(request))
        let body = try UnixSocket.readFrame(fd)
        return try JSONDecoder().decode(IPCResponse.self, from: body)
    }
}
