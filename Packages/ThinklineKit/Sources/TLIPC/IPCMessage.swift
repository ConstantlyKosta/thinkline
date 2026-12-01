import Foundation

public enum IPCOperation: String, Codable, Sendable {
    case readSample
    case writeSample
    case subscribe
    case listEntries
    case createEntry
    case updateEntry
    case createTask
    case updateTask
    case completeTask
}

public struct IPCRequest: Codable, Equatable, Sendable {
    public var id: String
    public var operation: IPCOperation
    public var text: String?
    public var recordID: String?
    public var language: String?

    public init(
        id: String = UUID().uuidString,
        operation: IPCOperation,
        text: String? = nil,
        recordID: String? = nil,
        language: String? = nil
    ) {
        self.id = id
        self.operation = operation
        self.text = text
        self.recordID = recordID
        self.language = language
    }
}

public struct IPCEntrySummary: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var text: String
    public var occurredAt: Date

    public init(id: String, text: String, occurredAt: Date) {
        self.id = id
        self.text = text
        self.occurredAt = occurredAt
    }
}

public struct IPCTaskSummary: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var status: String

    public init(id: String, title: String, status: String) {
        self.id = id
        self.title = title
        self.status = status
    }
}

public struct IPCChange: Codable, Equatable, Sendable {
    public var kind: String
    public var action: String
    public var id: String
    public var entry: IPCEntrySummary?
    public var task: IPCTaskSummary?

    public init(
        kind: String,
        action: String,
        id: String,
        entry: IPCEntrySummary? = nil,
        task: IPCTaskSummary? = nil
    ) {
        self.kind = kind
        self.action = action
        self.id = id
        self.entry = entry
        self.task = task
    }
}

public struct IPCEvent: Codable, Equatable, Sendable {
    public var change: IPCChange

    public init(change: IPCChange) {
        self.change = change
    }
}

public struct IPCResponse: Codable, Equatable, Sendable {
    public var id: String
    public var ok: Bool
    public var record: SampleRecord?
    public var entries: [IPCEntrySummary]?
    public var change: IPCChange?
    public var error: String?

    public init(
        id: String,
        ok: Bool,
        record: SampleRecord? = nil,
        entries: [IPCEntrySummary]? = nil,
        change: IPCChange? = nil,
        error: String? = nil
    ) {
        self.id = id
        self.ok = ok
        self.record = record
        self.entries = entries
        self.change = change
        self.error = error
    }
}

public typealias IPCRequestHandler = @Sendable (IPCRequest) -> IPCResponse

enum IPCCoding {
    static func encoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    static func encode<T: Encodable>(_ value: T) throws -> Data {
        try encoder().encode(value)
    }

    static func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        try decoder().decode(type, from: data)
    }
}

public enum IPCLocations {
    public static let socketFileName = "core.sock"
    public static let sampleRecordFileName = "sample-record.json"

    public static func socketURL(in directory: URL) -> URL {
        directory.appendingPathComponent(socketFileName)
    }

    public static func sampleRecordURL(in directory: URL) -> URL {
        directory.appendingPathComponent(sampleRecordFileName)
    }
}
