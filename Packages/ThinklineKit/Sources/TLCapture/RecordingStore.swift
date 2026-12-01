import Foundation

/// Voice notes are files in the shared folder, named by the hash of the WAV bytes.
public enum RecordingStore {
    public static let folderName = "recordings"

    /// Writes the WAV if that hash is not already stored. Returns `recordings/<hash>.wav`.
    public static func save(_ wav: Data, in directory: URL) throws -> String {
        let hex = SHA256Hash.hex(wav)
        let name = try MediaName.fileName(sha256: hex, fileExtension: "wav")
        let folder = directory.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            try wav.write(to: url, options: .atomic)
        }
        return "\(folderName)/\(name)"
    }
}
