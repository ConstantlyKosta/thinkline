public enum DatabaseRole: Sendable, Equatable {
    /// Thinkline Core. The only role allowed to write.
    case writer
    /// Line, Focus, Map, and People.
    case reader
}

public enum StoreError: Error, Equatable {
    case readersCannotWrite
}

public enum StorePolicy {
    public static let appGroupIdentifier = "group.app.thinkline"
    public static let databaseFileName = "thinkline.sqlite"

    public static func authorizeWrite(_ role: DatabaseRole) throws {
        guard role == .writer else {
            throw StoreError.readersCannotWrite
        }
    }

    /// `groupDirectory` is the App Group folder. This does not open a database yet.
    public static func databasePath(in groupDirectory: String) -> String {
        let trimmed = groupDirectory.hasSuffix("/")
            ? String(groupDirectory.dropLast())
            : groupDirectory
        return trimmed + "/" + databaseFileName
    }
}
