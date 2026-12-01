import Foundation
import TLModel

public enum AILogOutcome: String, Codable, Equatable, Sendable {
    case completed
    case queued
    case refused
    case failed
}

/// One AI request. `content` is nil for private, health, and People data.
public struct AILogEntry: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var createdAt: Date
    public var providerID: String
    public var modelID: String
    public var task: AITaskKind
    public var language: Language
    public var durationMilliseconds: Int
    public var promptTokens: Int?
    public var completionTokens: Int?
    public var outcome: AILogOutcome
    public var content: String?

    public init(
        id: UUID = UUID(),
        createdAt: Date,
        providerID: String,
        modelID: String,
        task: AITaskKind,
        language: Language,
        durationMilliseconds: Int,
        promptTokens: Int?,
        completionTokens: Int?,
        outcome: AILogOutcome,
        content: String?
    ) {
        self.id = id
        self.createdAt = createdAt
        self.providerID = providerID
        self.modelID = modelID
        self.task = task
        self.language = language
        self.durationMilliseconds = durationMilliseconds
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
        self.outcome = outcome
        self.content = content
    }
}

public protocol AILogStore: Sendable {
    func append(_ entry: AILogEntry) throws
    func entries() throws -> [AILogEntry]
}

public final class MemoryAILog: AILogStore, @unchecked Sendable {
    private let lock = NSLock()
    private var stored: [AILogEntry] = []

    public init() {}

    public func append(_ entry: AILogEntry) throws {
        lock.lock()
        stored.append(entry)
        lock.unlock()
    }

    public func entries() throws -> [AILogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return stored
    }
}

public final class JSONFileAILog: AILogStore, @unchecked Sendable {
    public let fileURL: URL
    private let lock = NSLock()

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public func append(_ entry: AILogEntry) throws {
        lock.lock()
        defer { lock.unlock() }
        var entries = try JSONFileBox.read([AILogEntry].self, from: fileURL) ?? []
        entries.append(entry)
        try JSONFileBox.write(entries, to: fileURL)
    }

    public func entries() throws -> [AILogEntry] {
        lock.lock()
        defer { lock.unlock() }
        return try JSONFileBox.read([AILogEntry].self, from: fileURL) ?? []
    }
}

enum JSONFileBox {
    static func read<T: Decodable>(_ type: T.Type, from url: URL) throws -> T? {
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Data(contentsOf: url)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw JSONFileBoxError.unreadable
        }
    }

    static func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: url, options: .atomic)
    }
}

enum JSONFileBoxError: Error {
    case unreadable
}
