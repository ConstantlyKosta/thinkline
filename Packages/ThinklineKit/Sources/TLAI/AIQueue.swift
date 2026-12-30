import Foundation

/// A request waiting on this Mac. The text stays here so it can run locally later.
public struct QueuedAIJob: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var job: AIJob
    public var reason: AIQueueReason
    public var queuedAt: Date

    public init(id: UUID = UUID(), job: AIJob, reason: AIQueueReason, queuedAt: Date) {
        self.id = id
        self.job = job
        self.reason = reason
        self.queuedAt = queuedAt
    }
}

public protocol AIRequestQueue: Sendable {
    func enqueue(_ item: QueuedAIJob) throws
    func list() throws -> [QueuedAIJob]
    func remove(id: UUID) throws
}

public final class MemoryAIQueue: AIRequestQueue, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [QueuedAIJob] = []

    public init() {}

    public func enqueue(_ item: QueuedAIJob) throws {
        lock.lock()
        stored.append(item)
        lock.unlock()
    }

    public func list() throws -> [QueuedAIJob] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }

    public func remove(id: UUID) throws {
        lock.lock()
        stored.removeAll { $0.id == id }
        lock.unlock()
    }
}

public final class JSONFileAIQueue: AIRequestQueue, @unchecked Sendable {
    public let fileURL: URL
    private let lock = NSLock()

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func enqueue(_ item: QueuedAIJob) throws {
        lock.lock()
        defer { lock.unlock() }
        var items = try JSONFileBox.read([QueuedAIJob].self, from: fileURL) ?? []
        items.append(item)
        try JSONFileBox.write(items, to: fileURL)
    }

    public func list() throws -> [QueuedAIJob] {
        lock.lock()
        defer { lock.unlock() }
        return try JSONFileBox.read([QueuedAIJob].self, from: fileURL) ?? []
    }

    public func remove(id: UUID) throws {
        lock.lock()
        defer { lock.unlock() }
        var items = try JSONFileBox.read([QueuedAIJob].self, from: fileURL) ?? []
        items.removeAll { $0.id == id }
        try JSONFileBox.write(items, to: fileURL)
    }
}
