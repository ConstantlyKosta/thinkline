import Foundation

/// Whisper ggml files live in the shared folder and are downloaded on first use. They are not in git.
public enum SpeechModels {
    public static let folderName = "models"
    public static let turboFileName = "ggml-large-v3-turbo.bin"
    public static let hebrewFileName = "ggml-ivrit-large-v3-turbo.bin"
    /// A partial download is smaller than this and is not treated as installed.
    public static let minimumByteCount = 1_000_000

    public static let turboDownload = URL(
        string: "https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo.bin"
    )!
    public static let hebrewDownload = URL(
        string: "https://huggingface.co/ivrit-ai/whisper-large-v3-turbo-ggml/resolve/main/ggml-model.bin"
    )!

    public static func directory(in dataDirectory: URL) -> URL {
        dataDirectory.appendingPathComponent(folderName, isDirectory: true)
    }

    public static func fileName(for modelID: String) -> String {
        modelID == SpeechRouting.hebrewModelID ? hebrewFileName : turboFileName
    }

    public static func downloadURL(for modelID: String) -> URL {
        modelID == SpeechRouting.hebrewModelID ? hebrewDownload : turboDownload
    }

    public static func fileURL(for modelID: String, in dataDirectory: URL) -> URL {
        directory(in: dataDirectory).appendingPathComponent(fileName(for: modelID))
    }

    public static func installedModelIDs(in dataDirectory: URL) -> Set<String> {
        let ids = [SpeechRouting.whisperTurboID, SpeechRouting.hebrewModelID]
        return Set(ids.filter { isInstalled($0, in: dataDirectory) })
    }

    public static func isInstalled(_ modelID: String, in dataDirectory: URL) -> Bool {
        let url = fileURL(for: modelID, in: dataDirectory)
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return size >= minimumByteCount
    }

    /// The folder from `THINKLINE_MODELS`, when both fixture models are present.
    public static func modelsDirectoryForFixtures(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        guard let raw = environment["THINKLINE_MODELS"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty
        else {
            return nil
        }
        let directory = URL(fileURLWithPath: raw, isDirectory: true)
        let turbo = directory.appendingPathComponent(turboFileName)
        let hebrew = directory.appendingPathComponent(hebrewFileName)
        guard FileManager.default.fileExists(atPath: turbo.path),
              FileManager.default.fileExists(atPath: hebrew.path)
        else {
            return nil
        }
        return directory
    }
}
