import Foundation
import TLModel

/// What the model is being asked to do.
public enum AITaskKind: String, Codable, Sendable, CaseIterable, Equatable {
    case extraction
    case embedding
    case chat
}

/// The two providers a task can be sent to.
public enum AIProviderKind: String, Codable, Sendable, CaseIterable, Equatable {
    case lmStudio
    case cloud
}

/// One piece of work for the router.
public struct AIJob: Codable, Equatable, Sendable {
    public var task: AITaskKind
    public var language: Language
    public var sensitivity: DataSensitivity
    public var input: String

    public init(
        task: AITaskKind,
        language: Language,
        sensitivity: DataSensitivity,
        input: String
    ) {
        self.task = task
        self.language = language
        self.sensitivity = sensitivity
        self.input = input
    }
}

/// A model id returned by an OpenAI-compatible `/v1/models` list.
public struct RemoteModel: Equatable, Sendable, Identifiable {
    public var id: String
    public var owner: String?

    public init(id: String, owner: String? = nil) {
        self.id = id
        self.owner = owner
    }
}

public struct AITextResult: Equatable, Sendable {
    public var text: String
    public var promptTokens: Int?
    public var completionTokens: Int?

    public init(text: String, promptTokens: Int? = nil, completionTokens: Int? = nil) {
        self.text = text
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
    }
}

public struct AIEmbeddingResult: Equatable, Sendable {
    public var values: [Double]
    public var promptTokens: Int?

    public init(values: [Double], promptTokens: Int? = nil) {
        self.values = values
        self.promptTokens = promptTokens
    }
}

/// Text or an embedding vector, plus the provider that produced it.
public struct AICompletion: Equatable, Sendable {
    public var text: String
    public var embedding: [Double]?
    public var providerID: String
    public var modelID: String
    public var promptTokens: Int?
    public var completionTokens: Int?

    public init(
        text: String,
        embedding: [Double]? = nil,
        providerID: String,
        modelID: String,
        promptTokens: Int? = nil,
        completionTokens: Int? = nil
    ) {
        self.text = text
        self.embedding = embedding
        self.providerID = providerID
        self.modelID = modelID
        self.promptTokens = promptTokens
        self.completionTokens = completionTokens
    }
}

public enum AIJobResult: Equatable, Sendable {
    case completed(AICompletion)
    case queued(UUID)
    case refused(String)
}
