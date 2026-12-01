import TLModel

public enum SpeechRouting {
    /// Whisper large-v3-turbo, used for English and Russian.
    public static let whisperTurboID = "whisper-large-v3-turbo"

    /// ivrit.ai's Hebrew fine-tune. The caller forces the language to Hebrew.
    public static let hebrewModelID = "ivrit-ai/whisper-large-v3-turbo"

    public static func modelID(for language: Language) -> String {
        switch language {
        case .hebrew:
            return hebrewModelID
        case .english, .russian:
            return whisperTurboID
        }
    }
}
