import Foundation

/// Where the five apps keep the shared database and Core's socket.
///
/// The folder is `~/Library/Application Support/Thinkline` until an Apple
/// Developer account exists. Tests pass `THINKLINE_DATA_DIRECTORY` so they
/// never touch that folder. The App Group `group.app.thinkline` comes back
/// with signing.
public enum ThinklinePaths {
    public static let environmentVariable = "THINKLINE_DATA_DIRECTORY"

    public static func dataDirectory(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        if let override = environment[environmentVariable]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !override.isEmpty
        {
            return URL(fileURLWithPath: override, isDirectory: true).standardizedFileURL
        }
        return homeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("Thinkline", isDirectory: true)
    }

    public static func databaseURL(in dataDirectory: URL) -> URL {
        dataDirectory.appendingPathComponent(StorePolicy.databaseFileName)
    }
}
