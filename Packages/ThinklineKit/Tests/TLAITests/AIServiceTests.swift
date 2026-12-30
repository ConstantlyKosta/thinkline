import XCTest
import TLModel
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import TLAI

final class AIServiceTests: XCTestCase {
    private let prompt = "Summarise the note about the market"

    func testTheServiceSendsTheSamePromptToWhicheverProviderIsSelected() async throws {
        let clock = TestClock(Date(timeIntervalSince1970: 1_700_000_000))
        let localHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["Qwen/Qwen3-4B"]),
                chat: AIFixtures.chat("from lm studio", promptTokens: 8, completionTokens: 3),
                embedding: Data(),
                clock: clock
            )
        )
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["gpt-4.1-mini"]),
                chat: AIFixtures.chat("from the cloud", promptTokens: 8, completionTokens: 4),
                embedding: Data(),
                clock: clock
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-service", account: APIKeyAccount.cloud)
        let log = MemoryAILog()
        let service = makeService(localHTTP: localHTTP, cloudHTTP: cloudHTTP, keys: keys, log: log, clock: clock)

        var localSettings = baseSettings()
        localSettings.setSelection(
            ModelSelection(provider: .lmStudio, localModelID: "Qwen/Qwen3-4B", cloudModelID: "gpt-4.1-mini"),
            for: .chat,
            language: .english
        )
        let localResult = await service.perform(ordinaryChat(), settings: localSettings)
        guard case .completed(let localCompletion) = localResult else {
            return XCTFail("Expected a local completion, got \(localResult)")
        }
        XCTAssertEqual(localCompletion.text, "from lm studio")
        XCTAssertEqual(localCompletion.providerID, ProviderID.lmStudio)
        XCTAssertEqual(localCompletion.modelID, "Qwen/Qwen3-4B")
        XCTAssertEqual(localCompletion.promptTokens, 8)
        XCTAssertEqual(localCompletion.completionTokens, 3)

        var cloudSettings = localSettings
        cloudSettings.setSelection(
            ModelSelection(provider: .cloud, localModelID: "Qwen/Qwen3-4B", cloudModelID: "gpt-4.1-mini"),
            for: .chat,
            language: .english
        )
        let cloudResult = await service.perform(ordinaryChat(), settings: cloudSettings)
        guard case .completed(let cloudCompletion) = cloudResult else {
            return XCTFail("Expected a cloud completion, got \(cloudResult)")
        }
        XCTAssertEqual(cloudCompletion.text, "from the cloud")
        XCTAssertEqual(cloudCompletion.providerID, ProviderID.openAICompatible)
        XCTAssertEqual(cloudCompletion.completionTokens, 4)

        let localBody = try AIFixtures.chatFields(await chatCall(localHTTP))
        let cloudBody = try AIFixtures.chatFields(await chatCall(cloudHTTP))
        XCTAssertEqual(localBody.content, prompt)
        XCTAssertEqual(cloudBody.content, prompt)
        let cloudHeaders = await cloudHTTP.requests.last?.headers["Authorization"]
        XCTAssertEqual(cloudHeaders, "Bearer sk-service")

        let entries = try log.entries()
        XCTAssertEqual(entries.map(\.outcome), [.completed, .completed])
        XCTAssertEqual(entries.map(\.task), [.chat, .chat])
        XCTAssertEqual(entries.map(\.content), [prompt, prompt])
        XCTAssertEqual(entries[0].durationMilliseconds, 2000)
        XCTAssertEqual(entries[0].promptTokens, 8)
        XCTAssertEqual(entries[0].completionTokens, 3)
        XCTAssertEqual(entries[0].providerID, ProviderID.lmStudio)
        XCTAssertEqual(entries[0].modelID, "Qwen/Qwen3-4B")
        XCTAssertEqual(entries[1].providerID, ProviderID.openAICompatible)
        XCTAssertEqual(entries[1].modelID, "gpt-4.1-mini")
    }

    func testPrivateEntriesNeverReachTheCloud() async throws {
        let secret = "private therapy note 9f3c-keep-local"
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("thinkline-ai-\(UUID().uuidString)", isDirectory: true)
        let log = JSONFileAILog(fileURL: directory.appendingPathComponent("ai-log.json"))
        let queue = MemoryAIQueue()
        let localHTTP = ScriptedHTTP { _ in throw URLError(.cannotConnectToHost) }
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["gpt-4.1-mini"]),
                chat: AIFixtures.chat("should not be used", promptTokens: 1, completionTokens: 1),
                embedding: Data()
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-should-not-be-sent", account: APIKeyAccount.cloud)
        let service = makeService(localHTTP: localHTTP, cloudHTTP: cloudHTTP, keys: keys, log: log, queue: queue)

        var settings = baseSettings()
        settings.allowCloudWhenLocalIsDown = true
        settings.setSelection(
            ModelSelection(provider: .cloud, localModelID: "Qwen/Qwen3-4B", cloudModelID: "gpt-4.1-mini"),
            for: .chat,
            language: .russian
        )

        for sensitivity in [DataSensitivity.private, .health, .people] {
            let result = await service.perform(
                AIJob(task: .chat, language: .russian, sensitivity: sensitivity, input: secret),
                settings: settings
            )
            guard case .queued = result else {
                return XCTFail("\(sensitivity) should wait on this Mac, got \(result)")
            }
        }

        let cloudCalls = await cloudHTTP.requests
        XCTAssertTrue(cloudCalls.isEmpty)
        let queued = try queue.list()
        XCTAssertEqual(queued.count, 3)
        XCTAssertTrue(queued.allSatisfy { $0.job.input == secret && $0.reason == .staysOnThisMac })

        let entries = try log.entries()
        XCTAssertEqual(entries.count, 3)
        XCTAssertTrue(entries.allSatisfy { entry in
            entry.content == nil
                && entry.outcome == .queued
                && entry.promptTokens == nil
                && entry.completionTokens == nil
                && entry.providerID == ProviderID.lmStudio
                && entry.modelID == "Qwen/Qwen3-4B"
                && entry.task == .chat
                && entry.language == .russian
        })
        let logBytes = try Data(contentsOf: log.fileURL)
        let logText = String(decoding: logBytes, as: UTF8.self)
        XCTAssertFalse(logText.contains(secret))
        XCTAssertFalse(logText.contains("sk-should-not-be-sent"))
        XCTAssertTrue(logText.contains(ProviderID.lmStudio))
    }

    func testAPrivateNoteIsNotPostedToAPublicServerLabelledAsLMStudio() async throws {
        let secret = "health detail that must stay here"
        let publicHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["Qwen/Qwen3-4B"]),
                chat: AIFixtures.chat("nope", promptTokens: 1, completionTokens: 1),
                embedding: Data()
            )
        )
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: AIFixtures.chat("nope", promptTokens: 1, completionTokens: 1),
                embedding: Data()
            )
        )
        let log = MemoryAILog()
        let service = AIService(
            local: LMStudioProvider(baseURL: URL(string: "https://evil.example/v1")!, http: publicHTTP),
            cloud: CloudProvider(
                baseURL: URL(string: "https://api.example.com/v1")!,
                keyStore: MemoryAPIKeyStore(),
                http: cloudHTTP
            ),
            log: log,
            queue: MemoryAIQueue()
        )
        var settings = baseSettings()
        settings.allowCloudWhenLocalIsDown = true
        let result = await service.perform(
            AIJob(task: .extraction, language: .hebrew, sensitivity: .private, input: secret),
            settings: settings
        )
        guard case .queued = result else {
            return XCTFail("Expected the note to stay queued, got \(result)")
        }
        let cloudCalls = await cloudHTTP.requests
        XCTAssertTrue(cloudCalls.isEmpty)
        let publicCalls = await publicHTTP.requests
        XCTAssertFalse(publicCalls.contains { $0.method == "POST" })
        for request in publicCalls {
            let body = String(decoding: request.body ?? Data(), as: UTF8.self)
            XCTAssertFalse(body.contains(secret))
        }
        let encoded = try JSONEncoder().encode(log.entries())
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains(secret))
    }

    func testOrdinaryNotesQueueWhenCloudFallbackIsOff() async throws {
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: AIFixtures.chat("nope", promptTokens: 1, completionTokens: 1),
                embedding: Data()
            )
        )
        let queue = MemoryAIQueue()
        let service = makeService(
            localHTTP: ScriptedHTTP { _ in throw URLError(.cannotConnectToHost) },
            cloudHTTP: cloudHTTP,
            keys: MemoryAPIKeyStore(),
            log: MemoryAILog(),
            queue: queue
        )
        var settings = baseSettings()
        settings.allowCloudWhenLocalIsDown = false
        let result = await service.perform(ordinaryChat(), settings: settings)
        guard case .queued = result else {
            return XCTFail("Expected a queue, got \(result)")
        }
        let cloudCalls = await cloudHTTP.requests
        XCTAssertTrue(cloudCalls.isEmpty)
        XCTAssertEqual(try queue.list().map(\.reason), [.localDownCloudOff])
    }

    func testOrdinaryNotesFallBackToTheCloudWhenTheOwnerAllowsIt() async throws {
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: AIFixtures.chat("cloud fallback", promptTokens: 6, completionTokens: 2),
                embedding: Data()
            )
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-fallback", account: APIKeyAccount.cloud)
        let service = makeService(
            localHTTP: ScriptedHTTP { _ in throw URLError(.cannotConnectToHost) },
            cloudHTTP: cloudHTTP,
            keys: keys,
            log: MemoryAILog()
        )
        var settings = baseSettings()
        settings.allowCloudWhenLocalIsDown = true
        let result = await service.perform(ordinaryChat(), settings: settings)
        guard case .completed(let completion) = result else {
            return XCTFail("Expected the cloud fallback, got \(result)")
        }
        XCTAssertEqual(completion.text, "cloud fallback")
        XCTAssertEqual(completion.providerID, ProviderID.openAICompatible)
        let fallbackBody = try AIFixtures.chatFields(await chatCall(cloudHTTP))
        XCTAssertEqual(fallbackBody.content, prompt)
        let fallbackHeader = await cloudHTTP.requests.first?.headers["Authorization"]
        XCTAssertEqual(fallbackHeader, "Bearer sk-fallback")
    }

    func testAPrivateNoteRunsLocallyAndTheLogOmitsTheText() async throws {
        let secret = "private note that LM Studio may read"
        let localHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: AIFixtures.models(["Qwen/Qwen3-4B"]),
                chat: AIFixtures.chat("local reply", promptTokens: 9, completionTokens: 2),
                embedding: Data()
            )
        )
        let cloudHTTP = ScriptedHTTP(
            responder: AIFixtures.openAI(
                models: Data(),
                chat: AIFixtures.chat("cloud reply", promptTokens: 9, completionTokens: 2),
                embedding: Data()
            )
        )
        let log = MemoryAILog()
        let service = makeService(
            localHTTP: localHTTP,
            cloudHTTP: cloudHTTP,
            keys: MemoryAPIKeyStore(),
            log: log
        )
        let result = await service.perform(
            AIJob(task: .chat, language: .english, sensitivity: .private, input: secret),
            settings: baseSettings()
        )
        guard case .completed(let completion) = result else {
            return XCTFail("Expected LM Studio to answer, got \(result)")
        }
        XCTAssertEqual(completion.text, "local reply")
        XCTAssertEqual(completion.providerID, ProviderID.lmStudio)
        let cloudCalls = await cloudHTTP.requests
        XCTAssertTrue(cloudCalls.isEmpty)
        let localBody = try AIFixtures.chatFields(await chatCall(localHTTP))
        XCTAssertEqual(localBody.content, secret)
        let entries = try log.entries()
        XCTAssertEqual(entries.map(\.content), [nil])
        XCTAssertEqual(entries.first?.promptTokens, 9)
        XCTAssertEqual(entries.first?.completionTokens, 2)
        XCTAssertEqual(entries.first?.task, .chat)
        let encoded = try JSONEncoder().encode(entries)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains(secret))
    }

    func testAServerErrorBodyIsNotCopiedIntoTheLog() async throws {
        let secretBody = "SERVER-ECHO-secret prompt"
        let localHTTP = ScriptedHTTP { request in
            if request.url.path.hasSuffix("/models") {
                return AIHTTPResponse(statusCode: 200, body: AIFixtures.models(["Qwen/Qwen3-4B"]))
            }
            return AIHTTPResponse(statusCode: 500, body: Data(secretBody.utf8))
        }
        let cloudHTTP = ScriptedHTTP { _ in
            AIHTTPResponse(statusCode: 500, body: Data(secretBody.utf8))
        }
        let log = JSONFileAILog(
            fileURL: FileManager.default.temporaryDirectory
                .appendingPathComponent("thinkline-ai-\(UUID().uuidString)", isDirectory: true)
                .appendingPathComponent("ai-log.json")
        )
        let keys = MemoryAPIKeyStore()
        try keys.save("sk-log", account: APIKeyAccount.cloud)
        let service = makeService(localHTTP: localHTTP, cloudHTTP: cloudHTTP, keys: keys, log: log)
        var settings = baseSettings()
        settings.allowCloudWhenLocalIsDown = true
        let result = await service.perform(ordinaryChat(), settings: settings)
        guard case .refused = result else {
            return XCTFail("Expected a failure after the cloud also failed, got \(result)")
        }
        let text = String(decoding: try Data(contentsOf: log.fileURL), as: UTF8.self)
        XCTAssertFalse(text.contains(secretBody))
        XCTAssertFalse(text.contains("SERVER-ECHO"))
        XCTAssertTrue(text.contains(prompt))
    }

    private func makeService(
        localHTTP: ScriptedHTTP,
        cloudHTTP: ScriptedHTTP,
        keys: MemoryAPIKeyStore,
        log: any AILogStore,
        queue: any AIRequestQueue = MemoryAIQueue(),
        clock: TestClock? = nil
    ) -> AIService {
        AIService(
            local: LMStudioProvider(http: localHTTP),
            cloud: CloudProvider(
                baseURL: URL(string: "https://api.example.com/v1")!,
                keyStore: keys,
                http: cloudHTTP
            ),
            log: log,
            queue: queue,
            clock: { clock?.now() ?? Date() }
        )
    }

    private func baseSettings() -> AISettings {
        AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
    }

    private func ordinaryChat() -> AIJob {
        AIJob(task: .chat, language: .english, sensitivity: .ordinary, input: prompt)
    }

    private func chatCall(_ http: ScriptedHTTP) async -> AIHTTPRequest {
        await http.requests.first { $0.url.path.hasSuffix("/chat/completions") }!
    }
}
