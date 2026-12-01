import XCTest
import GRDB
import TLExport
import TLModel
@testable import TLStore

final class ThinklineStoreTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = URL(fileURLWithPath: "/tmp/tl-db-\(String(UUID().uuidString.prefix(8)))", isDirectory: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testAWriterSavesAnEntryAndAnotherConnectionReadsIt() throws {
        let writer = try ThinklineStore.open(at: directory, role: .writer)
        let entry = StoredEntry(
            id: "note-1",
            occurredAt: Date(timeIntervalSince1970: 1_700_000_000),
            kind: .voice,
            language: .english,
            transcript: "Renew the passport",
            summary: "Passport errand"
        )
        try writer.writeEntry(entry)

        let reader = try ThinklineStore.open(at: directory, role: .reader)
        let loaded = try reader.entry(id: RecordID("note-1"))
        XCTAssertEqual(loaded?.transcript, "Renew the passport")
        XCTAssertEqual(loaded?.summary, "Passport errand")
        XCTAssertEqual(loaded?.language, .english)
        XCTAssertThrowsError(try reader.writeEntry(entry)) { error in
            XCTAssertEqual(error as? StoreError, .readersCannotWrite)
        }

        let markdown = MarkdownExporter.entry(
            id: RecordID("note-1"),
            language: .english,
            title: "Passport",
            body: loaded?.transcript ?? ""
        )
        XCTAssertTrue(markdown.contains("id: note-1"))
        XCTAssertTrue(markdown.contains("language: en"))
        XCTAssertTrue(markdown.contains("# Passport"))
        XCTAssertTrue(markdown.contains("Renew the passport"))
    }

    func testRecentEntriesComeBackNewestFirst() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        let older = StoredEntry(
            id: "older",
            occurredAt: Date(timeIntervalSince1970: 1_700_000_000),
            kind: .text,
            language: .english,
            transcript: "Older note"
        )
        let newer = StoredEntry(
            id: "newer",
            occurredAt: Date(timeIntervalSince1970: 1_700_000_100),
            kind: .text,
            language: .english,
            transcript: "Newer note"
        )
        try store.writeEntry(older)
        try store.writeEntry(newer)
        XCTAssertEqual(try store.recentEntries().map(\.id), ["newer", "older"])
    }

    func testFullTextSearchFindsOneNote() throws {
        let store = try ThinklineStore.open(at: directory, role: .writer)
        let when = Date(timeIntervalSince1970: 1_700_000_000)
        try store.writeEntry(
            StoredEntry(
                id: "en",
                occurredAt: when,
                kind: .text,
                language: .english,
                transcript: "Renew the passport"
            )
        )
        try store.writeEntry(
            StoredEntry(
                id: "ru",
                occurredAt: when,
                kind: .text,
                language: .russian,
                transcript: "Помыть посуду"
            )
        )
        XCTAssertEqual(try store.searchEntries(matching: "passport").map(\.id), ["en"])
        XCTAssertEqual(try store.searchEntries(matching: "посуду").map(\.id), ["ru"])
        XCTAssertTrue(try store.searchEntries(matching: "").isEmpty)
    }

    func testMigratingFromTheFirstSchemaKeepsTheEntry() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var configuration = Configuration()
        configuration.journalMode = .wal
        let queue = try DatabaseQueue(
            path: ThinklinePaths.databaseURL(in: directory).path,
            configuration: configuration
        )
        var first = DatabaseMigrator()
        StoreSchema.register(&first, includingDependencies: false)
        try first.migrate(queue)
        let entry = StoredEntry(
            id: "kept",
            occurredAt: Date(timeIntervalSince1970: 1_700_000_000),
            kind: .text,
            language: .hebrew,
            transcript: "שלום"
        )
        try queue.write { db in
            try entry.insert(db)
            try db.execute(
                sql: """
                    INSERT INTO task (id, title, status, priority)
                    VALUES ('old-task', 'Old', 'open', 1)
                    """
            )
        }

        try StoreSchema.migrator().migrate(queue)
        let loaded = try queue.read { db in
            try StoredEntry.fetchOne(db, key: "kept")
        }
        XCTAssertEqual(loaded?.transcript, "שלום")
        let oldTask = try queue.read { db in
            try StoredTask.fetchOne(db, key: "old-task")
        }
        XCTAssertEqual(oldTask?.title, "Old")
        XCTAssertEqual(oldTask?.urgency, 0)
        XCTAssertEqual(oldTask?.importance, 0)
        XCTAssertEqual(oldTask?.progress, 0)
        XCTAssertEqual(oldTask?.actualTimeSpent, 0)
        XCTAssertNil(oldTask?.dueAt)
        let names = try queue.read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT name FROM sqlite_master
                    WHERE name IN (
                        'entry', 'entry_fts', 'embedding', 'task', 'time_log', 'project',
                        'person', 'link', 'metric', 'suggestion', 'ai_job',
                        'work_item', 'item_dependency', 'hall_of_shame'
                    )
                    ORDER BY name
                    """
            )
        }
        XCTAssertEqual(
            names,
            [
                "ai_job", "embedding", "entry", "entry_fts", "hall_of_shame", "item_dependency",
                "link", "metric", "person", "project", "suggestion", "task", "time_log",
                "work_item",
            ]
        )
    }
}
