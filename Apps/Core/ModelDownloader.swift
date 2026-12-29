import Foundation
import TLSpeech

enum ModelDownloaderError: Error {
    case badResponse
}

/// Downloads a Whisper ggml file into the shared folder. The files are not in git.
enum ModelDownloader {
    static func fetch(modelID: String, into dataDirectory: URL) async throws {
        if SpeechModels.isInstalled(modelID, in: dataDirectory) {
            return
        }
        let folder = SpeechModels.directory(in: dataDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = SpeechModels.fileURL(for: modelID, in: dataDirectory)
        let (temporary, response) = try await URLSession.shared.download(from: SpeechModels.downloadURL(for: modelID))
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ModelDownloaderError.badResponse
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: temporary, to: destination)
        guard SpeechModels.isInstalled(modelID, in: dataDirectory) else {
            throw ModelDownloaderError.badResponse
        }
    }
}
