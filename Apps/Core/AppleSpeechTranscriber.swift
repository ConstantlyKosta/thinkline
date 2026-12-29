import Foundation
import TLModel
import TLSpeech

/// Adapts on-device Apple Speech to the shared speech protocol.
struct AppleSpeechTranscriber: SpeechTranscribing {
    func detectLanguage(audio: URL, modelID: String) async throws -> Language? {
        nil
    }

    func transcribe(audio: URL, language: Language?, modelID: String?) async throws -> String {
        try await AppleSpeechEngine().transcribe(audio: audio, language: language ?? .english)
    }
}
