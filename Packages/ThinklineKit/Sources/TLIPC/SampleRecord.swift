import Foundation

/// The placeholder record Core writes so Line can prove the shared folder works.
public struct SampleRecord: Codable, Equatable, Sendable {
    public var id: String
    public var text: String

    public init(id: String, text: String) {
        self.id = id
        self.text = text
    }

    public static let hello = SampleRecord(
        id: "sample-hello",
        text: "Hello from Thinkline Core."
    )
}

public enum SampleRecordStore {
    public static func save(_ record: SampleRecord, in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(record)
        try data.write(to: IPCLocations.sampleRecordURL(in: directory), options: .atomic)
    }

    public static func load(from directory: URL) throws -> SampleRecord {
        let data = try Data(contentsOf: IPCLocations.sampleRecordURL(in: directory))
        return try JSONDecoder().decode(SampleRecord.self, from: data)
    }
}
