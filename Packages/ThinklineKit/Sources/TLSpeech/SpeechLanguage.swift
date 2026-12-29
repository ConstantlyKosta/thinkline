import Foundation
import TLModel

/// The language the owner pinned, or automatic detection.
public enum SpeechLanguageChoice: String, Codable, Sendable, CaseIterable {
    case automatic
    case english
    case russian
    case hebrew

    public var language: Language? {
        switch self {
        case .automatic:
            return nil
        case .english:
            return .english
        case .russian:
            return .russian
        case .hebrew:
            return .hebrew
        }
    }

    public static func from(language: Language) -> SpeechLanguageChoice {
        switch language {
        case .english:
            return .english
        case .russian:
            return .russian
        case .hebrew:
            return .hebrew
        }
    }
}

/// Remembers the speech language in the shared folder.
public enum SpeechLanguageSetting {
    public static let fileName = "speech-language.json"

    public static func load(from directory: URL) -> SpeechLanguageChoice {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url),
              let choice = try? JSONDecoder().decode(SpeechLanguageChoice.self, from: data)
        else {
            return .automatic
        }
        return choice
    }

    public static func save(_ choice: SpeechLanguageChoice, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(choice)
        try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
    }
}
