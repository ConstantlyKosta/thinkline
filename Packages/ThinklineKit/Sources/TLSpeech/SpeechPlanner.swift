import Foundation
import TLModel

/// Which engine transcribes one recording.
public struct SpeechPlan: Equatable, Sendable {
    public enum Backend: String, Equatable, Sendable {
        case whisper
        case apple
    }

    public var backend: Backend
    /// A Whisper model id when `backend` is whisper.
    public var modelID: String?
    /// Nil asks Whisper to detect the language, or asks Apple Speech to use the interface language.
    public var forcedLanguage: Language?
    /// True for the first pass: detect the language and do not keep that text.
    public var detectsLanguage: Bool

    public init(
        backend: Backend,
        modelID: String?,
        forcedLanguage: Language?,
        detectsLanguage: Bool
    ) {
        self.backend = backend
        self.modelID = modelID
        self.forcedLanguage = forcedLanguage
        self.detectsLanguage = detectsLanguage
    }
}

public enum SpeechPlanner {
    /// `availableModels` holds model ids whose files are already on disk.
    /// Hebrew uses the ivrit.ai model. English and Russian use large-v3-turbo.
    /// A missing file selects Apple Speech instead of the other Whisper model.
    public static func plan(
        choice: SpeechLanguageChoice,
        detected: Language?,
        detectionFinished: Bool,
        availableModels: Set<String>
    ) -> SpeechPlan {
        if choice == .automatic, !detectionFinished {
            return whisperOrApple(
                modelID: SpeechRouting.whisperTurboID,
                language: nil,
                detectsLanguage: true,
                availableModels: availableModels
            )
        }
        if let language = choice.language ?? (detectionFinished ? detected : nil) {
            return whisperOrApple(
                modelID: SpeechRouting.modelID(for: language),
                language: language,
                detectsLanguage: false,
                availableModels: availableModels
            )
        }
        return whisperOrApple(
            modelID: SpeechRouting.whisperTurboID,
            language: nil,
            detectsLanguage: false,
            availableModels: availableModels
        )
    }

    /// The model a download should fetch before falling back to Apple Speech.
    public static func requiredModel(
        choice: SpeechLanguageChoice,
        detected: Language?,
        detectionFinished: Bool
    ) -> String {
        if choice == .automatic, !detectionFinished {
            return SpeechRouting.whisperTurboID
        }
        if let language = choice.language ?? detected {
            return SpeechRouting.modelID(for: language)
        }
        return SpeechRouting.whisperTurboID
    }

    private static func whisperOrApple(
        modelID: String,
        language: Language?,
        detectsLanguage: Bool,
        availableModels: Set<String>
    ) -> SpeechPlan {
        if availableModels.contains(modelID) {
            return SpeechPlan(
                backend: .whisper,
                modelID: modelID,
                forcedLanguage: language,
                detectsLanguage: detectsLanguage
            )
        }
        return SpeechPlan(
            backend: .apple,
            modelID: nil,
            forcedLanguage: language,
            detectsLanguage: false
        )
    }
}
