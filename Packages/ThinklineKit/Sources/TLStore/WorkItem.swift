import Foundation
import GRDB
import TLModel

public enum WorkItemKind: String, Codable, Sendable {
    case task
    case goal
    case event
    case reminder
}

public enum WorkItemStatus: String, Codable, Sendable {
    case open
    case done
    case dismissed
    case chosen
}

/// A task, goal, event, or reminder. Dependencies point at these ids.
public struct WorkItem: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "work_item"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var kind: WorkItemKind
    public var title: String
    public var status: WorkItemStatus
    /// Higher numbers are more important, matching `FocusPicker`.
    public var priority: Int
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: RecordID,
        kind: WorkItemKind,
        title: String,
        status: WorkItemStatus = .open,
        priority: Int = 0,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id.rawValue
        self.kind = kind
        self.title = title
        self.status = status
        self.priority = priority
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var recordID: RecordID {
        RecordID(id)
    }
}

public enum DependencyKind: String, Codable, Sendable {
    /// Every non-optional `requires` blocker must be done or chosen.
    case requires
    /// One of the edges that share `groupKey` is enough. The others are dismissed.
    case alternative
}

public enum DependencyAuthor: String, Codable, Sendable {
    case user
    case ai
}

public struct DependencyEdge: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "item_dependency"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var blockerId: String
    public var blockedId: String
    public var kind: DependencyKind
    public var groupKey: String?
    public var isOptional: Bool
    public var createdBy: DependencyAuthor
    public var createdAt: Date

    public init(
        id: String,
        blocker: RecordID,
        blocked: RecordID,
        kind: DependencyKind,
        groupKey: String? = nil,
        isOptional: Bool = false,
        createdBy: DependencyAuthor,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.blockerId = blocker.rawValue
        self.blockedId = blocked.rawValue
        self.kind = kind
        self.groupKey = groupKey
        self.isOptional = isOptional
        self.createdBy = createdBy
        self.createdAt = createdAt
    }
}

public struct DependencySubgraph: Equatable, Sendable {
    public var items: [WorkItem]
    public var edges: [DependencyEdge]

    public init(items: [WorkItem], edges: [DependencyEdge]) {
        self.items = items
        self.edges = edges
    }
}
