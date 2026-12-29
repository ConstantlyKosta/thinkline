import TLModel

/// What Core should use for one recording.
public struct SpeechPlan: Equatable, Sendable {
    public enum Backend: String, Equatable, Sendable {
        case whisper
        case apple
        case unavailable
    }

    public var backend: Backend
    public var modelID: String?
    /// Nil asks Whisper to detect the language.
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

public struct SpeechAvailability: Equatable, Sendable {
    public var whisperCLI: Bool
    public var installedModels: Set<String>
    public var appleSpeech: Bool

    public init(whisperCLI: Bool, installedModels: Set<String>, appleSpeech: Bool) {
        self.whisperCLI = whisperCLI
        self.installedModels = installedModels
        self.appleSpeech = appleSpeech
    }
}

public enum SpeechPlanner {
    /// Hebrew uses the ivrit.ai model. English and Russian use large-v3-turbo.
    /// A missing whisper tool or model falls back to Apple Speech. The other
    /// Whisper model is not substituted.
    public static func plan(
        choice: SpeechLanguageChoice,
        detected: Language?,
        detectionFinished: Bool,
        availability: SpeechAvailability
    ) -> SpeechPlan {
        if choice == .automatic, !detectionFinished {
            return whisperOrFallback(
                modelID: SpeechRouting.whisperTurboID,
                language: nil,
                detectsLanguage: true,
                availability: availability
            )
        }
        if let language = choice.language ?? (detectionFinished ? detected : nil) {
            return whisperOrFallback(
                modelID: SpeechRouting.modelID(for: language),
                language: language,
                detectsLanguage: false,
                availability: availability
            )
        }
        return whisperOrFallback(
            modelID: SpeechRouting.whisperTurboID,
            language: nil,
            detectsLanguage: false,
            availability: availability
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

    private static func whisperOrFallback(
        modelID: String,
        language: Language?,
        detectsLanguage: Bool,
        availability: SpeechAvailability
    ) -> SpeechPlan {
        if availability.whisperCLI, availability.installedModels.contains(modelID) {
            return SpeechPlan(
                backend: .whisper,
                modelID: modelID,
                forcedLanguage: language,
                detectsLanguage: detectsLanguage
            )
        }
        if availability.appleSpeech {
            return SpeechPlan(
                backend: .apple,
                modelID: nil,
                forcedLanguage: language,
                detectsLanguage: false
            )
        }
        return SpeechPlan(
            backend: .unavailable,
            modelID: nil,
            forcedLanguage: language,
            detectsLanguage: false
        )
    }
}
