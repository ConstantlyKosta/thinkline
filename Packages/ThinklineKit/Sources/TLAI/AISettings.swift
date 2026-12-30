import Foundation
import TLModel

/// How much memory the Mac has, used only to pick a starting text model.
public enum MacMemoryClass: Equatable, Sendable {
    /// About 8 GB. A model near 4 billion parameters fits.
    case eightGB
    /// About 16 GB or more.
    case sixteenGB

    public static func classify(physicalBytes: UInt64) -> MacMemoryClass {
        // An 8 GB Mac reports a little under or just over 8 GiB. 12 GiB is the gap before 16.
        let twelveGB = UInt64(12) * 1024 * 1024 * 1024
        if physicalBytes < twelveGB {
            return .eightGB
        }
        return .sixteenGB
    }
}

public enum AIDefaults {
    /// Same id as TLEmbed. TLAI does not depend on TLEmbed, so the string lives here too.
    public static let embeddingModelID = "Qwen/Qwen3-Embedding-0.6B"

    /// About 4 billion parameters. The starting text model for an 8 GB Mac.
    public static let textModelIDFor8GB = "Qwen/Qwen3-4B"

    /// Qwen3's 8B model, the nearest shipped size to the larger local default.
    public static let textModelIDFor16GB = "Qwen/Qwen3-8B"

    public static let cloudTextModelID = "gpt-4.1-mini"
    public static let cloudEmbeddingModelID = "text-embedding-3-small"
    public static let cloudBaseURL = URL(string: "https://api.openai.com/v1")!

    public static func textModelID(for memory: MacMemoryClass) -> String {
        switch memory {
        case .eightGB:
            return textModelIDFor8GB
        case .sixteenGB:
            return textModelIDFor16GB
        }
    }
}

/// The provider and the model ids for one task in one language.
public struct ModelSelection: Codable, Equatable, Sendable {
    public var provider: AIProviderKind
    public var localModelID: String
    public var cloudModelID: String

    public init(provider: AIProviderKind, localModelID: String, cloudModelID: String) {
        self.provider = provider
        self.localModelID = localModelID
        self.cloudModelID = cloudModelID
    }

    public static func recommended(task: AITaskKind, memory: MacMemoryClass) -> ModelSelection {
        switch task {
        case .embedding:
            return ModelSelection(
                provider: .lmStudio,
                localModelID: AIDefaults.embeddingModelID,
                cloudModelID: AIDefaults.cloudEmbeddingModelID
            )
        case .extraction, .chat:
            return ModelSelection(
                provider: .lmStudio,
                localModelID: AIDefaults.textModelID(for: memory),
                cloudModelID: AIDefaults.cloudTextModelID
            )
        }
    }
}

/// Choices the owner makes in Thinkline Core. The API key is not in here.
public struct AISettings: Equatable, Sendable {
    public var lmStudioBaseURL: URL
    public var cloudBaseURL: URL
    public var allowCloudWhenLocalIsDown: Bool
    public var selections: [AITaskKind: [Language: ModelSelection]]

    public init(
        lmStudioBaseURL: URL,
        cloudBaseURL: URL,
        allowCloudWhenLocalIsDown: Bool,
        selections: [AITaskKind: [Language: ModelSelection]]
    ) {
        self.lmStudioBaseURL = lmStudioBaseURL
        self.cloudBaseURL = cloudBaseURL
        self.allowCloudWhenLocalIsDown = allowCloudWhenLocalIsDown
        self.selections = selections
    }

    public static func recommended(physicalBytes: UInt64) -> AISettings {
        let memory = MacMemoryClass.classify(physicalBytes: physicalBytes)
        var selections: [AITaskKind: [Language: ModelSelection]] = [:]
        for task in AITaskKind.allCases {
            var byLanguage: [Language: ModelSelection] = [:]
            for language in Language.allCases {
                byLanguage[language] = .recommended(task: task, memory: memory)
            }
            selections[task] = byLanguage
        }
        return AISettings(
            lmStudioBaseURL: ProviderID.lmStudioDefaultBaseURL,
            cloudBaseURL: AIDefaults.cloudBaseURL,
            allowCloudWhenLocalIsDown: false,
            selections: selections
        )
    }

    public func selection(for task: AITaskKind, language: Language) -> ModelSelection {
        if let found = selections[task]?[language] {
            return found
        }
        return .recommended(task: task, memory: .eightGB)
    }

    public mutating func setSelection(
        _ selection: ModelSelection,
        for task: AITaskKind,
        language: Language
    ) {
        var byLanguage = selections[task] ?? [:]
        byLanguage[language] = selection
        selections[task] = byLanguage
    }
}

extension AISettings: Codable {
    private enum CodingKeys: String, CodingKey {
        case lmStudioBaseURL
        case cloudBaseURL
        case allowCloudWhenLocalIsDown
        case selections
    }

    private struct StoredSelection: Codable {
        var task: AITaskKind
        var language: Language
        var selection: ModelSelection
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lmStudio = try container.decode(String.self, forKey: .lmStudioBaseURL)
        let cloud = try container.decode(String.self, forKey: .cloudBaseURL)
        guard let lmStudioBaseURL = URL(string: lmStudio), let cloudBaseURL = URL(string: cloud) else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "AI server address was not a URL")
            )
        }
        self.lmStudioBaseURL = lmStudioBaseURL
        self.cloudBaseURL = cloudBaseURL
        self.allowCloudWhenLocalIsDown = try container.decode(Bool.self, forKey: .allowCloudWhenLocalIsDown)
        let stored = try container.decode([StoredSelection].self, forKey: .selections)
        var selections: [AITaskKind: [Language: ModelSelection]] = [:]
        for item in stored {
            var byLanguage = selections[item.task] ?? [:]
            byLanguage[item.language] = item.selection
            selections[item.task] = byLanguage
        }
        self.selections = selections
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(lmStudioBaseURL.absoluteString, forKey: .lmStudioBaseURL)
        try container.encode(cloudBaseURL.absoluteString, forKey: .cloudBaseURL)
        try container.encode(allowCloudWhenLocalIsDown, forKey: .allowCloudWhenLocalIsDown)
        let stored: [StoredSelection] = selections.flatMap { task, byLanguage in
            byLanguage.map { language, selection in
                StoredSelection(task: task, language: language, selection: selection)
            }
        }
        try container.encode(stored, forKey: .selections)
    }
}

public enum AISettingsDisk {
    public static let defaultsKey = "thinkline.ai.settings"

    public static func load(
        from defaults: UserDefaults,
        physicalBytes: UInt64,
        key: String = defaultsKey
    ) -> AISettings {
        guard let data = defaults.data(forKey: key) else {
            return .recommended(physicalBytes: physicalBytes)
        }
        guard let settings = try? JSONDecoder().decode(AISettings.self, from: data) else {
            return .recommended(physicalBytes: physicalBytes)
        }
        return settings
    }

    public static func save(
        _ settings: AISettings,
        to defaults: UserDefaults,
        key: String = defaultsKey
    ) throws {
        let data = try JSONEncoder().encode(settings)
        defaults.set(data, forKey: key)
    }
}
