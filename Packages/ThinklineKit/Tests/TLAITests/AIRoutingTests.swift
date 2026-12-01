import XCTest
import TLModel
@testable import TLAI

final class AIRoutingTests: XCTestCase {
    func testEachLanguageKeepsItsOwnModel() {
        var settings = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        settings.setSelection(
            ModelSelection(provider: .lmStudio, localModelID: "english-model", cloudModelID: "cloud-en"),
            for: .chat,
            language: .english
        )
        settings.setSelection(
            ModelSelection(provider: .lmStudio, localModelID: "russian-model", cloudModelID: "cloud-ru"),
            for: .chat,
            language: .russian
        )
        settings.setSelection(
            ModelSelection(provider: .cloud, localModelID: "hebrew-local", cloudModelID: "hebrew-cloud"),
            for: .chat,
            language: .hebrew
        )
        let ready = LocalEndpointStatus(isReachable: true, location: .local)

        XCTAssertEqual(
            AIRouter.route(job: job(language: .english), settings: settings, local: ready),
            .send(provider: .lmStudio, modelID: "english-model")
        )
        XCTAssertEqual(
            AIRouter.route(job: job(task: .chat, language: .russian), settings: settings, local: ready),
            .send(provider: .lmStudio, modelID: "russian-model")
        )
        XCTAssertEqual(
            AIRouter.route(job: job(language: .hebrew), settings: settings, local: ready),
            .send(provider: .cloud, modelID: "hebrew-cloud")
        )
    }

    func testExtractionAndEmbeddingAreChosenSeparately() {
        var settings = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        settings.setSelection(
            ModelSelection(provider: .lmStudio, localModelID: "extract-en", cloudModelID: "cloud-extract"),
            for: .extraction,
            language: .english
        )
        let ready = LocalEndpointStatus(isReachable: true, location: .local)
        XCTAssertEqual(
            AIRouter.route(job: job(task: .extraction), settings: settings, local: ready),
            .send(provider: .lmStudio, modelID: "extract-en")
        )
        XCTAssertEqual(
            AIRouter.route(job: job(task: .embedding), settings: settings, local: ready),
            .send(provider: .lmStudio, modelID: AIDefaults.embeddingModelID)
        )
    }

    func testLocalDownUsesTheCloudOnlyWhenTheOwnerAllowsIt() {
        var allowed = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        allowed.allowCloudWhenLocalIsDown = true
        var blocked = allowed
        blocked.allowCloudWhenLocalIsDown = false
        let down = LocalEndpointStatus(isReachable: false, location: .local)
        let ordinary = job(sensitivity: .ordinary)

        XCTAssertEqual(
            AIRouter.route(job: ordinary, settings: allowed, local: down),
            .send(provider: .cloud, modelID: AIDefaults.cloudTextModelID)
        )
        XCTAssertEqual(
            AIRouter.route(job: ordinary, settings: blocked, local: down),
            .queue(.localDownCloudOff)
        )
    }

    func testPrivateNotesStayQueuedWhenLMStudioIsDownEvenIfCloudIsAllowed() {
        var settings = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        settings.allowCloudWhenLocalIsDown = true
        settings.setSelection(
            ModelSelection(provider: .cloud, localModelID: "local-model", cloudModelID: "cloud-model"),
            for: .chat,
            language: .english
        )
        let down = LocalEndpointStatus(isReachable: false, location: .local)
        for sensitivity in [DataSensitivity.private, .health, .people] {
            let route = AIRouter.route(
                job: job(sensitivity: sensitivity),
                settings: settings,
                local: down
            )
            XCTAssertEqual(route, .queue(.staysOnThisMac), "\(sensitivity) must not go to the cloud")
        }
    }

    func testAPublicLMStudioAddressIsNotTreatedAsLocal() {
        let settings = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        let publicServer = LocalEndpointStatus(isReachable: true, location: .cloud)
        XCTAssertEqual(
            AIRouter.route(job: job(sensitivity: .private), settings: settings, local: publicServer),
            .queue(.staysOnThisMac)
        )
    }

    func testEightGigabyteMacsStartOnTheSmallModelAndQwenEmbeddings() throws {
        let eight = AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024)
        let sixteen = AISettings.recommended(physicalBytes: 16 * 1024 * 1024 * 1024)
        XCTAssertEqual(MacMemoryClass.classify(physicalBytes: 8 * 1024 * 1024 * 1024), .eightGB)
        XCTAssertEqual(MacMemoryClass.classify(physicalBytes: (12 * 1024 * 1024 * 1024) - 1), .eightGB)
        XCTAssertEqual(MacMemoryClass.classify(physicalBytes: 12 * 1024 * 1024 * 1024), .sixteenGB)

        for language in Language.allCases {
            let embedding = eight.selection(for: .embedding, language: language)
            XCTAssertEqual(embedding.localModelID, "Qwen/Qwen3-Embedding-0.6B")
            XCTAssertEqual(embedding.provider, .lmStudio)
            XCTAssertEqual(eight.selection(for: .chat, language: language).localModelID, AIDefaults.textModelIDFor8GB)
            XCTAssertEqual(eight.selection(for: .extraction, language: language).localModelID, "Qwen/Qwen3-4B")
            XCTAssertEqual(sixteen.selection(for: .chat, language: language).localModelID, AIDefaults.textModelIDFor16GB)
            XCTAssertEqual(sixteen.selection(for: .embedding, language: language).localModelID, AIDefaults.embeddingModelID)
        }
        XCTAssertFalse(eight.allowCloudWhenLocalIsDown)
        XCTAssertEqual(eight.lmStudioBaseURL, ProviderID.lmStudioDefaultBaseURL)
        XCTAssertEqual(ProviderLocator.locate(baseURL: eight.lmStudioBaseURL), .local)

        let suite = "thinkline.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var edited = eight
        edited.allowCloudWhenLocalIsDown = true
        edited.setSelection(
            ModelSelection(provider: .cloud, localModelID: "local-he", cloudModelID: "cloud-he"),
            for: .chat,
            language: .hebrew
        )
        try AISettingsDisk.save(edited, to: defaults)
        let loaded = AISettingsDisk.load(from: defaults, physicalBytes: 8 * 1024 * 1024 * 1024)
        XCTAssertEqual(loaded, edited)
        XCTAssertEqual(loaded.selection(for: .chat, language: .hebrew).cloudModelID, "cloud-he")
    }

    func testABrokenSettingsBlobFallsBackToTheRecommendation() throws {
        let suite = "thinkline.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data("not json".utf8), forKey: AISettingsDisk.defaultsKey)
        let loaded = AISettingsDisk.load(from: defaults, physicalBytes: 8 * 1024 * 1024 * 1024)
        XCTAssertEqual(loaded, AISettings.recommended(physicalBytes: 8 * 1024 * 1024 * 1024))
    }

    func testMemoryKeyStoreReplacesAndDeletesTheCloudKey() throws {
        let store = MemoryAPIKeyStore()
        XCTAssertNil(try store.load(account: APIKeyAccount.cloud))
        try store.save("one", account: APIKeyAccount.cloud)
        try store.save("two", account: APIKeyAccount.cloud)
        XCTAssertEqual(try store.load(account: APIKeyAccount.cloud), "two")
        try store.delete(account: APIKeyAccount.cloud)
        XCTAssertNil(try store.load(account: APIKeyAccount.cloud))
    }

    private func job(
        task: AITaskKind = .chat,
        language: Language = .english,
        sensitivity: DataSensitivity = .ordinary
    ) -> AIJob {
        AIJob(task: task, language: language, sensitivity: sensitivity, input: "note")
    }
}
