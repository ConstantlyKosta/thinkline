import XCTest
@testable import TLAI

final class AIProviderTests: XCTestCase {
    private let prompt = "Summarise the note about the market"

    func testTheSameChatWorksOnLMStudioAndOnTheCloud() async throws {
        let localHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["Qwen/Qwen3-4B"]),
                chat: AIFixtures.chat("local answer", promptTokens: 11, completionTokens: 4),
                embedding: AIFixtures.embedding([0.1], promptTokens: 1)
            )
        )
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["gpt-4.1-mini"]),
                chat: AIFixtures.chat("cloud answer", promptTokens: 11, completionTokens: 5),
                embedding: AIFixtures.embedding([0.2], promptTokens: 1)
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-test-key", account: APIKeyAccount.cloud)

        let local = LMStudioProvider(baseURL: URL(string: "http://localhost:1234/v1")!, http: localHTTP)
        let cloud = CloudProvider(
            baseURL: URL(string: "https://api.example.com/v1")!,
            keyStore: keys,
            http: cloudHTTP
        )

        let localResult = try await local.complete(model: "Qwen/Qwen3-4B", prompt: prompt)
        let cloudResult = try await cloud.complete(model: "gpt-4.1-mini", prompt: prompt)

        XCTAssertEqual(localResult.text, "local answer")
        XCTAssertEqual(localResult.promptTokens, 11)
        XCTAssertEqual(localResult.completionTokens, 4)
        XCTAssertEqual(cloudResult.text, "cloud answer")
        XCTAssertEqual(cloudResult.promptTokens, 11)
        XCTAssertEqual(cloudResult.completionTokens, 5)

        let localRequests = await localHTTP.requests
        let cloudRequests = await cloudHTTP.requests
        let localCall = try XCTUnwrap(localRequests.first { $0.url.path.hasSuffix("/chat/completions") })
        let cloudCall = try XCTUnwrap(cloudRequests.first { $0.url.path.hasSuffix("/chat/completions") })
        XCTAssertEqual(localCall.url.absoluteString, "http://localhost:1234/v1/chat/completions")
        XCTAssertEqual(cloudCall.url.absoluteString, "https://api.example.com/v1/chat/completions")
        XCTAssertNil(localCall.headers["Authorization"])
        XCTAssertEqual(cloudCall.headers["Authorization"], "Bearer sk-test-key")

        let localBody = try AIFixtures.chatFields(localCall)
        let cloudBody = try AIFixtures.chatFields(cloudCall)
        XCTAssertEqual(localBody.content, prompt)
        XCTAssertEqual(cloudBody.content, prompt)
        XCTAssertEqual(localBody.model, "Qwen/Qwen3-4B")
        XCTAssertEqual(cloudBody.model, "gpt-4.1-mini")
    }

    func testTheSameEmbeddingWorksOnLMStudioAndOnTheCloud() async throws {
        let input = "buy oat milk"
        let localHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: Data(),
                embedding: AIFixtures.embedding([0.25, 0.5], promptTokens: 3)
            )
        )
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: Data(),
                embedding: AIFixtures.embedding([0.25, 0.5], promptTokens: 3)
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-embed", account: APIKeyAccount.cloud)
        let local = LMStudioProvider(http: localHTTP)
        let cloud = CloudProvider(baseURL: URL(string: "https://api.example.com/v1")!, keyStore: keys, http: cloudHTTP)

        let localVector = try await local.embed(model: AIDefaults.embeddingModelID, input: input)
        let cloudVector = try await cloud.embed(model: "text-embedding-3-small", input: input)

        XCTAssertEqual(localVector.values, [0.25, 0.5])
        XCTAssertEqual(cloudVector.values, [0.25, 0.5])
        XCTAssertEqual(localVector.promptTokens, 3)
        let localRequests = await localHTTP.requests
        let cloudRequests = await cloudHTTP.requests
        let localCall = try XCTUnwrap(localRequests.first)
        let cloudCall = try XCTUnwrap(cloudRequests.first)
        XCTAssertEqual(localCall.url.absoluteString, "http://127.0.0.1:1234/v1/embeddings")
        XCTAssertEqual(try AIFixtures.embedFields(localCall).input, input)
        XCTAssertEqual(try AIFixtures.embedFields(cloudCall).input, input)
        XCTAssertEqual(try AIFixtures.embedFields(localCall).model, AIDefaults.embeddingModelID)
        XCTAssertEqual(cloudCall.headers["Authorization"], "Bearer sk-embed")
    }

    func testLMStudioModelListIsReadFromTheModelsEndpoint() async throws {
        let http = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["zeta", "Qwen/Qwen3-4B", "Qwen/Qwen3-Embedding-0.6B"]),
                chat: Data(),
                embedding: Data()
            )
        )
        let provider = LMStudioProvider(baseURL: URL(string: "http://localhost:1234/v1")!, http: http)
        let models = try await provider.listModels()
        XCTAssertEqual(models.map(\.id), ["Qwen/Qwen3-4B", "Qwen/Qwen3-Embedding-0.6B", "zeta"])
        XCTAssertEqual(models.first?.owner, "lmstudio")
        let recorded = await http.requests
        let call = try XCTUnwrap(recorded.first)
        XCTAssertEqual(call.method, "GET")
        XCTAssertEqual(call.url.absoluteString, "http://localhost:1234/v1/models")
        XCTAssertNil(call.body)
    }

    func testCloudReadsTheKeyOnEachCall() async throws {
        let http = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: AIFixtures.chat("ok", promptTokens: 1, completionTokens: 1),
                embedding: Data()
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("first-key", account: APIKeyAccount.cloud)
        let provider = CloudProvider(baseURL: URL(string: "https://api.example.com/v1")!, keyStore: keys, http: http)

        _ = try await provider.complete(model: "gpt-4.1-mini", prompt: "hello")
        try keys.save("second-key", account: APIKeyAccount.cloud)
        _ = try await provider.complete(model: "gpt-4.1-mini", prompt: "hello")

        let headers = await http.requests.map { $0.headers["Authorization"] }
        XCTAssertEqual(headers, ["Bearer first-key", "Bearer second-key"])
    }

    func testCloudWithoutAKeyDoesNotCallTheServer() async throws {
        let http = ScriptedHTTP(
            responder: AIFixtures.openAI(models: Data(), chat: Data(), embedding: Data())
        )
        let provider = CloudProvider(
            baseURL: URL(string: "https://api.example.com/v1")!,
            keyStore: MemoryAPIKeyStore(),
            http: http
        )
        do {
            _ = try await provider.complete(model: "gpt-4.1-mini", prompt: "hello")
            XCTFail("Expected a missing key")
        } catch AIProviderError.missingAPIKey {
            let calls = await http.requests
            XCTAssertTrue(calls.isEmpty)
        }
    }

    func testAFailedStatusDoesNotBecomeAnAnswer() async throws {
        let http = ScriptedHTTP { request in
            AIHTTPResponse(statusCode: 500, body: Data("{\"error\":\"\(request.url.absoluteString)\"}".utf8))
        }
        let provider = LMStudioProvider(http: http)
        do {
            _ = try await provider.complete(model: "Qwen/Qwen3-4B", prompt: "secret prompt")
            XCTFail("Expected a status error")
        } catch AIProviderError.badStatus(let code) {
            XCTAssertEqual(code, 500)
        }
    }
}
