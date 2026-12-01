import GRDB

enum StoreSchema {
    static func migrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        register(&migrator, includingDependencies: true)
        return migrator
    }

    static func register(_ migrator: inout DatabaseMigrator, includingDependencies: Bool) {
        migrator.registerMigration("v1-records") { db in
            try createRecords(db)
        }
        if includingDependencies {
            migrator.registerMigration("v2-dependencies") { db in
                try createDependencies(db)
            }
            migrator.registerMigration("v3-task-timeline") { db in
                try createTaskTimeline(db)
            }
        }
    }

    static func createRecords(_ db: Database) throws {
        try db.create(table: "entry") { table in
            table.column("id", .text).primaryKey()
            table.column("occurred_at", .datetime).notNull()
            table.column("kind", .text).notNull()
            table.column("language", .text).notNull()
            table.column("audio_path", .text)
            table.column("transcript", .text).notNull().defaults(to: "")
            table.column("summary", .text).notNull().defaults(to: "")
            table.column("is_private", .boolean).notNull().defaults(to: false)
            table.column("created_at", .datetime).notNull()
            table.column("updated_at", .datetime).notNull()
        }
        try db.create(virtualTable: "entry_fts", using: FTS5()) { table in
            table.synchronize(withTable: "entry")
            table.column("transcript")
            table.column("summary")
        }
        try db.create(table: "embedding") { table in
            table.column("id", .text).primaryKey()
            table.column("entry_id", .text).notNull().references("entry", onDelete: .cascade)
            table.column("model_id", .text).notNull()
            table.column("dims", .integer).notNull()
            table.column("vector", .blob).notNull()
        }
        try db.create(table: "project") { table in
            table.column("id", .text).primaryKey()
            table.column("title", .text).notNull()
            table.column("status", .text).notNull()
            table.column("goal", .text)
        }
        try db.create(table: "task") { table in
            table.column("id", .text).primaryKey()
            table.column("title", .text).notNull()
            table.column("status", .text).notNull()
            table.column("due_at", .datetime)
            table.column("priority", .integer).notNull().defaults(to: 0)
            table.column("project_id", .text).references("project")
            table.column("source_entry_id", .text).references("entry")
        }
        try db.create(table: "time_log") { table in
            table.column("id", .text).primaryKey()
            table.column("task_id", .text).notNull().references("task", onDelete: .cascade)
            table.column("started_at", .datetime).notNull()
            table.column("ended_at", .datetime)
        }
        try db.create(table: "person") { table in
            table.column("id", .text).primaryKey()
            table.column("name", .text).notNull()
            table.column("contact_ref", .text)
            table.column("relation", .text)
            table.column("last_contact_at", .datetime)
            table.column("cadence_days", .integer)
        }
        try db.create(table: "link") { table in
            table.column("id", .text).primaryKey()
            table.column("from_id", .text).notNull()
            table.column("to_id", .text).notNull()
            table.column("type", .text).notNull()
            table.column("confidence", .double)
            table.column("state", .text).notNull()
            table.column("made_by", .text).notNull()
        }
        try db.create(table: "metric") { table in
            table.column("id", .text).primaryKey()
            table.column("type", .text).notNull()
            table.column("value", .double).notNull()
            table.column("unit", .text).notNull()
            table.column("at", .datetime).notNull()
            table.column("source", .text).notNull()
        }
        try db.create(table: "suggestion") { table in
            table.column("id", .text).primaryKey()
            table.column("kind", .text).notNull()
            table.column("payload", .text).notNull()
            table.column("state", .text).notNull()
            table.column("source_entry_id", .text).references("entry")
        }
        try db.create(table: "ai_job") { table in
            table.column("id", .text).primaryKey()
            table.column("job", .text).notNull()
            table.column("provider", .text).notNull()
            table.column("model", .text).notNull()
            table.column("local_or_cloud", .text).notNull()
            table.column("status", .text).notNull()
            table.column("tokens", .integer)
            table.column("at", .datetime).notNull()
        }
    }

    static func createDependencies(_ db: Database) throws {
        try db.create(table: "work_item") { table in
            table.column("id", .text).primaryKey()
            table.column("kind", .text).notNull()
            table.column("title", .text).notNull()
            table.column("status", .text).notNull()
            table.column("priority", .integer).notNull().defaults(to: 0)
            table.column("created_at", .datetime).notNull()
            table.column("updated_at", .datetime).notNull()
        }
        try db.create(table: "item_dependency") { table in
            table.column("id", .text).primaryKey()
            table.column("blocker_id", .text).notNull().indexed().references("work_item", onDelete: .cascade)
            table.column("blocked_id", .text).notNull().indexed().references("work_item", onDelete: .cascade)
            table.column("kind", .text).notNull()
            table.column("group_key", .text)
            table.column("is_optional", .boolean).notNull().defaults(to: false)
            table.column("created_by", .text).notNull()
            table.column("created_at", .datetime).notNull()
            table.check(sql: "blocker_id <> blocked_id")
            table.check(sql: """
                (kind = 'requires' AND group_key IS NULL)
                OR (kind = 'alternative' AND group_key IS NOT NULL)
                """)
        }
    }

    static func createTaskTimeline(_ db: Database) throws {
        try db.alter(table: "task") { table in
            table.add(column: "urgency", .double).notNull().defaults(to: 0)
                .check(sql: "urgency >= 0 AND urgency <= 1")
            table.add(column: "importance", .double).notNull().defaults(to: 0)
                .check(sql: "importance >= 0 AND importance <= 1")
            table.add(column: "expected_duration", .double)
                .check(sql: "expected_duration IS NULL OR expected_duration >= 0")
            table.add(column: "actual_time_spent", .double).notNull().defaults(to: 0)
                .check(sql: "actual_time_spent >= 0")
            table.add(column: "progress", .double).notNull().defaults(to: 0)
                .check(sql: "progress >= 0 AND progress <= 1")
            table.add(column: "completed_at", .datetime)
        }
        try db.create(table: "hall_of_shame") { table in
            table.column("id", .text).primaryKey()
            table.column("task_id", .text).notNull().indexed().references("task", onDelete: .cascade)
            table.column("due_at", .datetime).notNull()
            table.column("completed_at", .datetime).notNull()
            table.column("overdue_seconds", .double).notNull()
            table.check(sql: "overdue_seconds > 0")
        }
    }
}
