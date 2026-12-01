import Foundation
import GRDB
import TLModel

public enum TaskStatus: String, Codable, Sendable {
    case open
    case done
}

/// A task on the shared timeline. The zone is computed from the due date and
/// the expected duration; it is not a column.
public struct StoredTask: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "task"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var title: String
    public var status: TaskStatus
    public var dueAt: Date?
    public var priority: Int
    public var projectId: String?
    public var sourceEntryId: String?
    /// Slider from 0 to 1.
    public var urgency: Double
    /// Slider from 0 to 1.
    public var importance: Double
    /// Seconds of work expected before the due date. The start-by time is `dueAt` minus this.
    public var expectedDuration: TimeInterval?
    /// Seconds already spent. Timing sessions add to this, and it can also be edited.
    public var actualTimeSpent: TimeInterval
    /// Partial completion, from 0 to 1. It does not clear an expired zone.
    public var progress: Double
    public var completedAt: Date?

    public init(
        id: RecordID,
        title: String,
        status: TaskStatus = .open,
        dueAt: Date? = nil,
        priority: Int = 0,
        projectId: String? = nil,
        sourceEntryId: RecordID? = nil,
        urgency: Double = 0,
        importance: Double = 0,
        expectedDuration: TimeInterval? = nil,
        actualTimeSpent: TimeInterval = 0,
        progress: Double = 0,
        completedAt: Date? = nil
    ) {
        self.id = id.rawValue
        self.title = title
        self.status = status
        self.dueAt = dueAt
        self.priority = priority
        self.projectId = projectId
        self.sourceEntryId = sourceEntryId?.rawValue
        self.urgency = urgency
        self.importance = importance
        self.expectedDuration = expectedDuration
        self.actualTimeSpent = actualTimeSpent
        self.progress = progress
        self.completedAt = completedAt
    }

    public var recordID: RecordID {
        RecordID(id)
    }

    public func timelineZone(
        at now: Date,
        thresholds: TimelineThresholds = .standard
    ) -> TimelineZone? {
        TimelineZone.classify(
            dueAt: dueAt,
            expectedDuration: expectedDuration,
            isComplete: status == .done,
            now: now,
            thresholds: thresholds
        )
    }
}

public struct TimeLog: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "time_log"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var taskId: String
    public var startedAt: Date
    public var endedAt: Date?

    public init(id: String, taskId: String, startedAt: Date, endedAt: Date?) {
        self.id = id
        self.taskId = taskId
        self.startedAt = startedAt
        self.endedAt = endedAt
    }

    public var duration: TimeInterval? {
        guard let endedAt else {
            return nil
        }
        return endedAt.timeIntervalSince(startedAt)
    }
}

/// Written when an expired task is completed. The task stays expired until that moment.
public struct HallOfShameEntry: Codable, FetchableRecord, PersistableRecord, Equatable, Sendable {
    public static let databaseTableName = "hall_of_shame"
    public static let databaseColumnEncodingStrategy = DatabaseColumnEncodingStrategy.convertToSnakeCase
    public static let databaseColumnDecodingStrategy = DatabaseColumnDecodingStrategy.convertFromSnakeCase
    public static let databaseDateEncodingStrategy = DatabaseDateEncodingStrategy.iso8601
    public static let databaseDateDecodingStrategy = DatabaseDateDecodingStrategy.iso8601

    public var id: String
    public var taskId: String
    public var dueAt: Date
    public var completedAt: Date
    public var overdueSeconds: TimeInterval

    public init(
        id: String,
        taskId: String,
        dueAt: Date,
        completedAt: Date,
        overdueSeconds: TimeInterval
    ) {
        self.id = id
        self.taskId = taskId
        self.dueAt = dueAt
        self.completedAt = completedAt
        self.overdueSeconds = overdueSeconds
    }
}

enum TaskRules {
    static func validate(_ task: StoredTask) throws {
        try unitInterval(task.urgency)
        try unitInterval(task.importance)
        try unitInterval(task.progress)
        if let expected = task.expectedDuration, expected < 0 || expected.isNaN {
            throw StoreError.invalidTask
        }
        if task.actualTimeSpent < 0 || task.actualTimeSpent.isNaN {
            throw StoreError.invalidTask
        }
    }

    private static func unitInterval(_ value: Double) throws {
        guard value.isFinite, value >= 0, value <= 1 else {
            throw StoreError.invalidTask
        }
    }
}
