import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

/// Core listens on `core.sock` inside the shared folder. Other apps connect.
///
/// A client does not write the database. It sends a request, and Core performs
/// the write. A subscribed client stays connected and receives change events.
public final class CoreSocketServer: @unchecked Sendable {
    private let directory: URL
    private let handler: IPCRequestHandler?
    private let queue = DispatchQueue(label: "app.thinkline.core.socket")
    private let clients = DispatchQueue(label: "app.thinkline.core.socket.clients", attributes: .concurrent)
    private let lock = NSLock()
    private var listenFD: Int32 = -1
    private var stopped = true
    private var generation = 0
    private var owned: Set<Int32> = []
    private var subscribers: [Int32] = []

    public init(directory: URL, handler: IPCRequestHandler? = nil) {
        self.directory = directory
        self.handler = handler
    }

    public func start() throws {
        stop()
        let fd = try UnixSocket.bindAndListen(at: IPCLocations.socketURL(in: directory))
        lock.lock()
        listenFD = fd
        stopped = false
        let token = generation
        lock.unlock()
        queue.async { [weak self] in
            self?.acceptLoop(listenFD: fd, generation: token)
        }
    }

    public func stop() {
        lock.lock()
        generation += 1
        stopped = true
        let fd = listenFD
        listenFD = -1
        let sockets = owned
        owned = []
        subscribers = []
        lock.unlock()
        if fd >= 0 {
            _ = shutdown(fd, Int32(SHUT_RDWR))
            _ = close(fd)
        }
        for socket in sockets {
            _ = shutdown(socket, Int32(SHUT_RDWR))
            _ = close(socket)
        }
        // Quit must not leave core.sock behind. A later start also removes a
        // leftover file before it binds, including one left by a crash.
        _ = unlink(IPCLocations.socketURL(in: directory).path)
    }

    /// Tells subscribed clients about a change Core made itself, such as a new note.
    public func notify(_ change: IPCChange) {
        broadcast(change)
    }

    private func acceptLoop(listenFD: Int32, generation: Int) {
        while true {
            lock.lock()
            let shouldStop = stopped || self.generation != generation
            lock.unlock()
            if shouldStop {
                break
            }
            let client = accept(listenFD, nil, nil)
            if client < 0 {
                break
            }
            lock.lock()
            let current = self.generation == generation && !stopped
            if current {
                owned.insert(client)
            }
            lock.unlock()
            if !current {
                _ = close(client)
                break
            }
            clients.async { [weak self] in
                self?.handle(client, generation: generation)
            }
        }
    }

    private func handle(_ fd: Int32, generation: Int) {
        do {
            let request = try IPCCoding.decode(IPCRequest.self, from: UnixSocket.readFrame(fd))
            let response = response(for: request)
            let subscribed = try deliver(response, for: request, on: fd, generation: generation)
            if subscribed {
                while true {
                    _ = try UnixSocket.readFrame(fd)
                }
            } else if response.ok, let change = response.change {
                broadcast(change)
            }
        } catch {
            // The client hung up, or the frame was unusable.
        }
        release(fd, generation: generation)
    }

    /// Writes the reply and, for a subscription, registers the socket before
    /// returning. The lock is held across both so a change cannot be broadcast
    /// in the gap after the snapshot and before the client is listening.
    private func deliver(
        _ response: IPCResponse,
        for request: IPCRequest,
        on fd: Int32,
        generation: Int
    ) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        try UnixSocket.writeFrame(fd, IPCCoding.encode(response))
        guard request.operation == .subscribe, response.ok, self.generation == generation, !stopped else {
            return false
        }
        subscribers.append(fd)
        return true
    }

    private func response(for request: IPCRequest) -> IPCResponse {
        if let handler {
            return handler(request)
        }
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
        default:
            return IPCResponse(id: request.id, ok: false, error: "unsupported")
        }
    }

    private func broadcast(_ change: IPCChange) {
        guard let body = try? IPCCoding.encode(IPCEvent(change: change)) else {
            return
        }
        lock.lock()
        let fds = subscribers
        let token = generation
        lock.unlock()
        for fd in fds {
            do {
                try UnixSocket.writeFrame(fd, body)
            } catch {
                release(fd, generation: token)
            }
        }
    }

    /// Closes `fd` once, and only if this server generation still owns it.
    /// `stop` bumps the generation and closes the sockets itself.
    private func release(_ fd: Int32, generation: Int) {
        lock.lock()
        defer { lock.unlock() }
        guard self.generation == generation else {
            return
        }
        guard owned.remove(fd) != nil else {
            return
        }
        subscribers.removeAll { $0 == fd }
        _ = shutdown(fd, Int32(SHUT_RDWR))
        _ = close(fd)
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
        try UnixSocket.writeFrame(fd, IPCCoding.encode(request))
        let body = try UnixSocket.readFrame(fd)
        return try IPCCoding.decode(IPCResponse.self, from: body)
    }

    public static func subscribe(in directory: URL) throws -> IPCSession {
        let fd = try UnixSocket.connectSocket(to: IPCLocations.socketURL(in: directory))
        do {
            try UnixSocket.writeFrame(fd, IPCCoding.encode(IPCRequest(operation: .subscribe)))
            let body = try UnixSocket.readFrame(fd)
            let response = try IPCCoding.decode(IPCResponse.self, from: body)
            guard response.ok else {
                throw IPCError.rejected(response.error ?? "unknown")
            }
            return IPCSession(fd: fd, entries: response.entries ?? [])
        } catch {
            _ = close(fd)
            throw error
        }
    }
}

public final class IPCSession: @unchecked Sendable {
    private let lock = NSLock()
    private var fd: Int32
    public let entries: [IPCEntrySummary]

    init(fd: Int32, entries: [IPCEntrySummary]) {
        self.fd = fd
        self.entries = entries
    }

    public func receive() throws -> IPCEvent {
        let socket = currentFD()
        guard socket >= 0 else {
            throw IPCError.connectionClosed
        }
        let body = try UnixSocket.readFrame(socket)
        return try IPCCoding.decode(IPCEvent.self, from: body)
    }

    public func close() {
        lock.lock()
        let socket = fd
        fd = -1
        lock.unlock()
        guard socket >= 0 else {
            return
        }
        _ = shutdown(socket, Int32(SHUT_RDWR))
        #if canImport(Darwin)
        _ = Darwin.close(socket)
        #else
        _ = Glibc.close(socket)
        #endif
    }

    private func currentFD() -> Int32 {
        lock.lock()
        defer { lock.unlock() }
        return fd
    }
}
