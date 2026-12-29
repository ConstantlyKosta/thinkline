import Foundation

public enum RecordingStoreError: Error, Equatable {
    case empty
}

/// Saves a WAV recording under `recordings/` in the shared Thinkline folder.
public enum RecordingStore {
    public static let folderName = "recordings"
    /// Ignore taps shorter than a quarter of a second.
    public static let minimumPCMBytes = WavAudio.sampleRate / 2

    public static func directory(in dataDirectory: URL) -> URL {
        dataDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    /// Writes the WAV and returns a path relative to the shared folder, such as `recordings/<hash>.wav`.
    public static func save(_ wav: Data, in dataDirectory: URL) throws -> String {
        let pcm = try WavAudio.pcm(from: wav)
        guard pcm.count >= minimumPCMBytes else {
            throw RecordingStoreError.empty
        }
        let folder = directory(in: dataDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = try MediaName.fileName(sha256: SHA256.hexDigest(of: wav), fileExtension: "wav")
        let url = folder.appendingPathComponent(name)
        if !FileManager.default.fileExists(atPath: url.path) {
            try wav.write(to: url, options: .atomic)
        }
        return "\(folderName)/\(name)"
    }

    public static func fileURL(relativePath: String, in dataDirectory: URL) -> URL {
        dataDirectory.appendingPathComponent(relativePath)
    }
}
