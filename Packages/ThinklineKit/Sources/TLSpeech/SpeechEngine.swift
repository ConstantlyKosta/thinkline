import Foundation
import TLModel

public struct SpeechHeard: Equatable, Sendable {
    public var text: String
    public var language: Language
    public var backend: SpeechPlan.Backend

    public init(text: String, language: Language, backend: SpeechPlan.Backend) {
        self.text = text
        self.language = language
        self.backend = backend
    }
}

public enum SpeechEngineError: Error, Equatable {
    case unavailable
    case empty
    case failed
}

/// One speech engine. Tests substitute a fake.
public protocol SpeechTranscribing: Sendable {
    func detectLanguage(audio: URL, modelID: String) async throws -> Language?
    func transcribe(audio: URL, language: Language?, modelID: String?) async throws -> String
}

/// Records which engine ran, and returns canned text.
public final class FakeSpeechEngine: SpeechTranscribing, @unchecked Sendable {
    public var detected: Language?
    public var transcript: String
    public var detectError: Error?
    public var transcribeError: Error?
    public private(set) var detectCalls = 0
    public private(set) var transcribeCalls: [(Language?, String?)] = []

    public init(detected: Language? = .english, transcript: String = "hello") {
        self.detected = detected
        self.transcript = transcript
    }

    public func detectLanguage(audio: URL, modelID: String) async throws -> Language? {
        detectCalls += 1
        if let detectError {
            throw detectError
        }
        return detected
    }

    public func transcribe(audio: URL, language: Language?, modelID: String?) async throws -> String {
        transcribeCalls.append((language, modelID))
        if let transcribeError {
            throw transcribeError
        }
        let text = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            throw SpeechEngineError.empty
        }
        return text
    }
}
