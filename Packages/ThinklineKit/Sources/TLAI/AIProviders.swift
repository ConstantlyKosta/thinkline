import Foundation

/// A text and embedding backend. Features call this, not a vendor SDK.
public protocol AIProvider: Sendable {
    var id: String { get }
    var baseURL: URL { get }
    var location: ProviderLocation { get }

    func listModels() async throws -> [RemoteModel]
    func complete(model: String, prompt: String) async throws -> AITextResult
    func embed(model: String, input: String) async throws -> AIEmbeddingResult
}

/// LM Studio's local OpenAI-compatible server.
public struct LMStudioProvider: AIProvider {
    public let id = ProviderID.lmStudio
    public let baseURL: URL
    public var location: ProviderLocation { ProviderLocator.locate(baseURL: baseURL) }

    private let http: any AIHTTPSending

    public init(
        baseURL: URL = ProviderID.lmStudioDefaultBaseURL,
        http: any AIHTTPSending = URLSessionHTTPSender()
    ) {
        self.baseURL = baseURL
        self.http = http
    }

    public func listModels() async throws -> [RemoteModel] {
        try await client.listModels()
    }

    public func complete(model: String, prompt: String) async throws -> AITextResult {
        try await client.complete(model: model, prompt: prompt)
    }

    public func embed(model: String, input: String) async throws -> AIEmbeddingResult {
        try await client.embed(model: model, input: input)
    }

    private var client: OpenAICompatibleClient {
        OpenAICompatibleClient(baseURL: baseURL, http: http, authorizationHeader: nil)
    }
}

/// A cloud OpenAI-compatible API. The key is read from the store on every call.
public struct CloudProvider: AIProvider {
    public let id = ProviderID.openAICompatible
    public let baseURL: URL
    public var location: ProviderLocation { ProviderLocator.locate(baseURL: baseURL) }

    private let http: any AIHTTPSending
    private let keyStore: any APIKeyStore
    private let keyAccount: String

    public init(
        baseURL: URL = AIDefaults.cloudBaseURL,
        keyStore: any APIKeyStore,
        keyAccount: String = APIKeyAccount.cloud,
        http: any AIHTTPSending = URLSessionHTTPSender()
    ) {
        self.baseURL = baseURL
        self.keyStore = keyStore
        self.keyAccount = keyAccount
        self.http = http
    }

    public func listModels() async throws -> [RemoteModel] {
        try await makeClient().listModels()
    }

    public func complete(model: String, prompt: String) async throws -> AITextResult {
        try await makeClient().complete(model: model, prompt: prompt)
    }

    public func embed(model: String, input: String) async throws -> AIEmbeddingResult {
        try await makeClient().embed(model: model, input: input)
    }

    private func makeClient() throws -> OpenAICompatibleClient {
        guard let raw = try keyStore.load(account: keyAccount) else {
            throw AIProviderError.missingAPIKey
        }
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw AIProviderError.missingAPIKey
        }
        return OpenAICompatibleClient(
            baseURL: baseURL,
            http: http,
            authorizationHeader: "Bearer \(key)"
        )
    }
}
