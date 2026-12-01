import Foundation
import TLModel

/// Automatic, or a language the owner pinned for every voice note.
public enum SpeechLanguageChoice: String, Codable, Equatable, Sendable, CaseIterable {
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
}

public enum SpeechLanguageSetting {
    public static let fileName = "speech-language.json"

    public static func load(from directory: URL) -> SpeechLanguageChoice {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Stored.self, from: data)
        else {
            return .automatic
        }
        return decoded.choice
    }

    public static func save(_ choice: SpeechLanguageChoice, to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(Stored(choice: choice))
        try data.write(to: directory.appendingPathComponent(fileName), options: .atomic)
    }

    private struct Stored: Codable {
        var choice: SpeechLanguageChoice
    }
}
