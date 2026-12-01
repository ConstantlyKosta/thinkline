import Foundation
import GRDB
import TLModel

public enum EntryKind: String, Codable, Sendable {
    case voice
    case text
    case photo
    case event
}

public struct StoredEntry: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "entry"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var occurredAt: Date
    public var kind: EntryKind
    public var language: Language
    public var audioPath: String?
    public var transcript: String
    public var summary: String
    public var isPrivate: Bool
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String,
        occurredAt: Date,
        kind: EntryKind,
        language: Language,
        audioPath: String? = nil,
        transcript: String = "",
        summary: String = "",
        isPrivate: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.occurredAt = occurredAt
        self.kind = kind
        self.language = language
        self.audioPath = audioPath
        self.transcript = transcript
        self.summary = summary
        self.isPrivate = isPrivate
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
