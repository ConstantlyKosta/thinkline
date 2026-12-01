import Foundation

public enum IPCOperation: String, Codable, Sendable {
    case readSample
    case writeSample
}

public struct IPCRequest: Codable, Equatable, Sendable {
    public var id: String
    public var operation: IPCOperation
    public var text: String?

    public init(id: String = UUID().uuidString, operation: IPCOperation, text: String? = nil) {
        self.id = id
        self.operation = operation
        self.text = text
    }
}

public struct IPCResponse: Codable, Equatable, Sendable {
    public var id: String
    public var ok: Bool
    public var record: SampleRecord?
    public var error: String?

    public init(id: String, ok: Bool, record: SampleRecord? = nil, error: String? = nil) {
        self.id = id
        self.ok = ok
        self.record = record
        self.error = error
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
