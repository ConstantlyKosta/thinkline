import Foundation
import GRDB
import TLModel

/// Opens the shared SQLite file. Only a writer may change it.
/// Database access goes through GRDB's queue, so the store can be used from the socket threads.
public final class ThinklineStore: @unchecked Sendable {
    public let role: DatabaseRole
    private let queue: DatabaseQueue

    public static func open(at directory: URL, role: DatabaseRole) throws -> ThinklineStore {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var configuration = Configuration()
        configuration.journalMode = .wal
        configuration.readonly = role == .reader
        let queue = try DatabaseQueue(
            path: ThinklinePaths.databaseURL(in: directory).path,
            configuration: configuration
        )
        if role == .writer {
            try StoreSchema.migrator().migrate(queue)
        }
        return ThinklineStore(role: role, queue: queue)
    }

    private init(role: DatabaseRole, queue: DatabaseQueue) {
        self.role = role
        self.queue = queue
    }

    public func writeEntry(_ entry: StoredEntry) throws {
        try StorePolicy.authorizeWrite(role)
        try queue.write { db in
            try entry.save(db)
        }
    }

    public func recentEntries(limit: Int = 50) throws -> [StoredEntry] {
        try queue.read { db in
            try StoredEntry
                .order(Column("occurred_at").desc)
                .limit(limit)
                .fetchAll(db)
        }
    }

    public func entry(id: RecordID) throws -> StoredEntry? {
        try queue.read { db in
            try StoredEntry.fetchOne(db, key: id.rawValue)
        }
    }

    public func searchEntries(matching query: String) throws -> [StoredEntry] {
        guard let pattern = FTS5Pattern(matchingAllTokensIn: query) else {
            return []
        }
        return try queue.read { db in
            try StoredEntry.fetchAll(db, sql: """
                SELECT entry.*
                FROM entry
                JOIN entry_fts ON entry.rowid = entry_fts.rowid
                WHERE entry_fts MATCH ?
                ORDER BY rank
                """, arguments: [pattern.rawPattern])
        }
    }

    public func insertWorkItem(_ item: WorkItem) throws {
        try StorePolicy.authorizeWrite(role)
        try queue.write { db in
            try item.insert(db)
        }
    }

    public func workItem(id: RecordID) throws -> WorkItem? {
        try queue.read { db in
            try WorkItem.fetchOne(db, key: id.rawValue)
        }
    }

    public func addDependency(_ edge: DependencyEdge) throws {
        try StorePolicy.authorizeWrite(role)
        switch edge.kind {
        case .requires where edge.groupKey != nil:
            throw StoreError.invalidDependency
        case .alternative where edge.groupKey?.isEmpty != false:
            throw StoreError.invalidDependency
        default:
            break
        }
        try queue.write { db in
            let blocker = try WorkItem.fetchOne(db, key: edge.blockerId)
            let blocked = try WorkItem.fetchOne(db, key: edge.blockedId)
            guard blocker != nil, blocked != nil else {
                throw StoreError.unknownWorkItem
            }
            let existing = try DependencyEdge.fetchAll(db)
            if DependencyRules.wouldCycle(adding: edge, existing: existing) {
                throw StoreError.dependencyCycle
            }
            try edge.insert(db)
        }
    }

    public func completeWorkItem(id: RecordID) throws {
        try setStatus(id, .done)
    }

    public func chooseWorkItem(id: RecordID) throws {
        try setStatus(id, .chosen)
    }

    public func isStartable(id: RecordID) throws -> Bool {
        try queue.read { db in
            guard let item = try WorkItem.fetchOne(db, key: id.rawValue) else {
                throw StoreError.unknownWorkItem
            }
            let snapshot = try Self.snapshot(db)
            return DependencyRules.isStartable(item, items: snapshot.items, edges: snapshot.edges)
        }
    }

    /// Startable items in this item's dependency tree, including itself when
    /// nothing blocks it. Unrelated work is left out.
    public func nextDoableSteps(for id: RecordID) throws -> [WorkItem] {
        try startableLeaves(of: id).sorted { $0.title < $1.title }
    }

    /// The daily list for the user's current highest-priority item: only the
    /// startable leaves of that item's tree, highest priority first.
    public func dailyFocus(for highestPriorityItem: RecordID) throws -> [WorkItem] {
        try startableLeaves(of: highestPriorityItem).sorted { lhs, rhs in
            if lhs.priority != rhs.priority {
                return lhs.priority > rhs.priority
            }
            return lhs.title < rhs.title
        }
    }

    private func startableLeaves(of id: RecordID) throws -> [WorkItem] {
        try queue.read { db in
            guard try WorkItem.fetchOne(db, key: id.rawValue) != nil else {
                throw StoreError.unknownWorkItem
            }
            let snapshot = try Self.snapshot(db)
            let graph = DependencyRules.subgraph(
                from: id.rawValue,
                items: Array(snapshot.items.values),
                edges: snapshot.edges
            )
            let ids = Set(graph.items.map(\.id))
            return snapshot.items.values.filter { item in
                ids.contains(item.id)
                    && DependencyRules.isStartable(item, items: snapshot.items, edges: snapshot.edges)
            }
        }
    }

    public func dependencySubgraph(for id: RecordID) throws -> DependencySubgraph {
        try queue.read { db in
            guard try WorkItem.fetchOne(db, key: id.rawValue) != nil else {
                throw StoreError.unknownWorkItem
            }
            let snapshot = try Self.snapshot(db)
            return DependencyRules.subgraph(
                from: id.rawValue,
                items: Array(snapshot.items.values),
                edges: snapshot.edges
            )
        }
    }

    private func setStatus(_ id: RecordID, _ status: WorkItemStatus) throws {
        try StorePolicy.authorizeWrite(role)
        try queue.write { db in
            guard var item = try WorkItem.fetchOne(db, key: id.rawValue) else {
                throw StoreError.unknownWorkItem
            }
            item.status = status
            item.updatedAt = Date()
            try item.update(db)
            let edges = try DependencyEdge.fetchAll(db)
            for siblingId in DependencyRules.siblingIdsToDismiss(of: item.id, edges: edges) {
                guard var sibling = try WorkItem.fetchOne(db, key: siblingId) else {
                    continue
                }
                guard sibling.status == .open || sibling.status == .chosen else {
                    continue
                }
                sibling.status = .dismissed
                sibling.updatedAt = Date()
                try sibling.update(db)
            }
        }
    }

    private static func snapshot(_ db: Database) throws -> (items: [String: WorkItem], edges: [DependencyEdge]) {
        let items = try WorkItem.fetchAll(db)
        let edges = try DependencyEdge.fetchAll(db)
        return (Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) }), edges)
    }

    /// Inserts a new task, or updates one. Completion is `completeTask`: saving
    /// keeps the stored status so an expired task cannot leave that zone quietly.
    public func saveTask(_ task: StoredTask) throws {
        try StorePolicy.authorizeWrite(role)
        try TaskRules.validate(task)
        try queue.write { db in
            if let existing = try StoredTask.fetchOne(db, key: task.id) {
                var updated = task
                updated.status = existing.status
                updated.completedAt = existing.completedAt
                try updated.update(db)
            } else {
                var inserted = task
                inserted.status = .open
                inserted.completedAt = nil
                try inserted.insert(db)
            }
        }
    }

    public func task(id: RecordID) throws -> StoredTask? {
        try queue.read { db in
            try StoredTask.fetchOne(db, key: id.rawValue)
        }
    }

    /// Adds a finished timing session and its length onto `actualTimeSpent`.
    public func logTime(taskID: RecordID, startedAt: Date, endedAt: Date) throws -> TimeLog {
        try StorePolicy.authorizeWrite(role)
        guard endedAt >= startedAt else {
            throw StoreError.invalidTask
        }
        return try queue.write { db in
            guard var task = try StoredTask.fetchOne(db, key: taskID.rawValue) else {
                throw StoreError.unknownTask
            }
            let entry = TimeLog(
                id: UUID().uuidString,
                taskId: task.id,
                startedAt: startedAt,
                endedAt: endedAt
            )
            try entry.insert(db)
            task.actualTimeSpent += endedAt.timeIntervalSince(startedAt)
            try task.update(db)
            return entry
        }
    }

    /// Completes the task. An expired task is recorded in the Hall of Shame.
    /// Completing it again does not add a second record.
    @discardableResult
    public func completeTask(id: RecordID, at completedAt: Date = Date()) throws -> HallOfShameEntry? {
        try StorePolicy.authorizeWrite(role)
        return try queue.write { db in
            guard var task = try StoredTask.fetchOne(db, key: id.rawValue) else {
                throw StoreError.unknownTask
            }
            if task.status == .done {
                return try HallOfShameEntry
                    .filter(Column("task_id") == task.id)
                    .fetchOne(db)
            }
            task.status = .done
            task.completedAt = completedAt
            try task.update(db)
            guard let dueAt = task.dueAt, completedAt > dueAt else {
                return nil
            }
            let entry = HallOfShameEntry(
                id: UUID().uuidString,
                taskId: task.id,
                dueAt: dueAt,
                completedAt: completedAt,
                overdueSeconds: completedAt.timeIntervalSince(dueAt)
            )
            try entry.insert(db)
            return entry
        }
    }

    public func hallOfShame() throws -> [HallOfShameEntry] {
        try queue.read { db in
            try HallOfShameEntry
                .order(Column("completed_at").asc)
                .fetchAll(db)
        }
    }
}
