import Foundation
import TLSpeech

enum ModelDownloadError: Error {
    case badResponse
}

/// Downloads a ggml model into the shared folder. The file is not committed.
enum ModelDownloader {
    static func fetch(
        modelID: String,
        into dataDirectory: URL,
        onProgress: @escaping @Sendable (Double) -> Void
    ) async throws {
        if SpeechModels.isInstalled(modelID, in: dataDirectory) {
            return
        }
        let folder = SpeechModels.directory(in: dataDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let destination = SpeechModels.fileURL(for: modelID, in: dataDirectory)
        let partial = destination.appendingPathExtension("partial")
        if FileManager.default.fileExists(atPath: partial.path) {
            try FileManager.default.removeItem(at: partial)
        }
        let box = DownloadBox(partial: partial, onProgress: onProgress)
        try await box.run(SpeechModels.downloadURL(for: modelID))
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: partial, to: destination)
    }
}

private final class DownloadBox: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    private let partial: URL
    private let onProgress: @Sendable (Double) -> Void
    private var continuation: CheckedContinuation<Void, Error>?
    private let lock = NSLock()
    private var resumed = false
    private var session: URLSession?

    init(partial: URL, onProgress: @escaping @Sendable (Double) -> Void) {
        self.partial = partial
        self.onProgress = onProgress
    }

    func run(_ remote: URL) async throws {
        let session = URLSession(configuration: .default, delegate: self, delegateQueue: nil)
        self.session = session
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            session.downloadTask(with: remote).resume()
        }
        session.finishTasksAndInvalidate()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        onProgress(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite))
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 200
        guard (200..<300).contains(status) else {
            finish(.failure(ModelDownloadError.badResponse))
            return
        }
        do {
            try FileManager.default.moveItem(at: location, to: partial)
            finish(.success(()))
        } catch {
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            finish(.failure(error))
        }
    }

    private func finish(_ result: Result<Void, Error>) {
        lock.lock()
        if resumed {
            lock.unlock()
            return
        }
        resumed = true
        let continuation = continuation
        lock.unlock()
        continuation?.resume(with: result)
    }
}
