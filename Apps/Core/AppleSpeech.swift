import Foundation
import Speech
import TLModel

enum AppleSpeechError: Error {
    case unavailable
    case notOnDevice
}

/// On-device Apple Speech. A voice note is not sent to Apple's speech servers.
enum AppleSpeech {
    static func transcribe(audio: URL, language: Language) async throws -> String {
        let locale = Locale(identifier: localeIdentifier(language))
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            throw AppleSpeechError.unavailable
        }
        guard recognizer.supportsOnDeviceRecognition else {
            throw AppleSpeechError.notOnDevice
        }
        guard await VoicePermissions.onDeviceSpeech() else {
            throw AppleSpeechError.unavailable
        }
        let request = SFSpeechURLRecognitionRequest(url: audio)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        return try await recognize(recognizer, request: request)
    }

    private static func localeIdentifier(_ language: Language) -> String {
        switch language {
        case .english:
            return "en-US"
        case .russian:
            return "ru-RU"
        case .hebrew:
            return "he-IL"
        }
    }

    private static func recognize(
        _ recognizer: SFSpeechRecognizer,
        request: SFSpeechURLRecognitionRequest
    ) async throws -> String {
        let gate = ResumeOnce()
        return try await withCheckedThrowingContinuation { continuation in
            recognizer.recognitionTask(with: request) { result, error in
                if let error, result == nil {
                    gate.run { continuation.resume(throwing: error) }
                    return
                }
                if let result, result.isFinal {
                    let text = result.bestTranscription.formattedString
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    gate.run { continuation.resume(returning: text) }
                }
            }
        }
    }
}

private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func run(_ body: () -> Void) {
        lock.lock()
        if done {
            lock.unlock()
            return
        }
        done = true
        lock.unlock()
        body()
    }
}
