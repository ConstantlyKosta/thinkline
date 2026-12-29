import Foundation
import TLModel

/// Picks a model, runs the engine, and falls back to Apple Speech.
public struct SpeechPipeline: Sendable {
    public var whisper: (any SpeechTranscribing)?
    public var apple: (any SpeechTranscribing)?
    public var availability: SpeechAvailability

    public init(
        whisper: (any SpeechTranscribing)?,
        apple: (any SpeechTranscribing)?,
        availability: SpeechAvailability
    ) {
        self.whisper = whisper
        self.apple = apple
        self.availability = availability
    }

    public func transcribe(
        audio: URL,
        choice: SpeechLanguageChoice,
        interfaceLanguage: Language
    ) async throws -> SpeechHeard {
        var detected: Language?
        var detectionFinished = choice != .automatic
        if choice == .automatic {
            let detectPlan = SpeechPlanner.plan(
                choice: choice,
                detected: nil,
                detectionFinished: false,
                availability: availability
            )
            if detectPlan.backend == .whisper, let whisper, let modelID = detectPlan.modelID {
                detected = try? await whisper.detectLanguage(audio: audio, modelID: modelID)
            }
            detectionFinished = true
        }
        let plan = SpeechPlanner.plan(
            choice: choice,
            detected: detected,
            detectionFinished: detectionFinished,
            availability: availability
        )
        let language = plan.forcedLanguage ?? detected ?? choice.language ?? interfaceLanguage
        switch plan.backend {
        case .whisper:
            if let whisper {
                do {
                    let text = try await whisper.transcribe(
                        audio: audio,
                        language: plan.forcedLanguage,
                        modelID: plan.modelID
                    )
                    return SpeechHeard(text: text, language: language, backend: .whisper)
                } catch {
                    return try await appleHeard(audio: audio, language: language)
                }
            }
            return try await appleHeard(audio: audio, language: language)
        case .apple:
            return try await appleHeard(audio: audio, language: language)
        case .unavailable:
            throw SpeechEngineError.unavailable
        }
    }

    private func appleHeard(audio: URL, language: Language) async throws -> SpeechHeard {
        guard availability.appleSpeech, let apple else {
            throw SpeechEngineError.unavailable
        }
        let text = try await apple.transcribe(audio: audio, language: language, modelID: nil)
        return SpeechHeard(text: text, language: language, backend: .apple)
    }
}
