import Foundation

/// Routes a job, calls the chosen provider, and writes the AI log.
public struct AIService: Sendable {
    private let local: any AIProvider
    private let cloud: any AIProvider
    private let log: any AILogStore
    private let queue: any AIRequestQueue
    private let clock: @Sendable () -> Date

    public init(
        local: any AIProvider,
        cloud: any AIProvider,
        log: any AILogStore,
        queue: any AIRequestQueue,
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.local = local
        self.cloud = cloud
        self.log = log
        self.queue = queue
        self.clock = clock
    }

    public func perform(_ job: AIJob, settings: AISettings) async -> AIJobResult {
        let started = clock()
        let status = await probeLocal()
        switch AIRouter.route(job: job, settings: settings, local: status) {
        case .queue(let reason):
            return enqueue(job, reason: reason, settings: settings, started: started)
        case .send(let kind, let modelID):
            return await send(
                provider: provider(for: kind),
                modelID: modelID,
                job: job,
                settings: settings,
                started: started,
                canFallBack: kind == .lmStudio
            )
        }
    }

    private func probeLocal() async -> LocalEndpointStatus {
        do {
            _ = try await local.listModels()
            return LocalEndpointStatus(isReachable: true, location: local.location)
        } catch {
            return LocalEndpointStatus(isReachable: false, location: local.location)
        }
    }

    private func provider(for kind: AIProviderKind) -> any AIProvider {
        switch kind {
        case .lmStudio:
            return local
        case .cloud:
            return cloud
        }
    }

    private func send(
        provider: any AIProvider,
        modelID: String,
        job: AIJob,
        settings: AISettings,
        started: Date,
        canFallBack: Bool
    ) async -> AIJobResult {
        // Last line of defence. A cloud location never receives a private note,
        // even if a caller asked for the cloud provider.
        if provider.location == .cloud, AIRouter.blocksCloud(job) {
            return enqueue(job, reason: .staysOnThisMac, settings: settings, started: started)
        }

        do {
            let completion = try await run(provider: provider, modelID: modelID, job: job)
            writeLog(
                job: job,
                providerID: completion.providerID,
                modelID: completion.modelID,
                outcome: .completed,
                promptTokens: completion.promptTokens,
                completionTokens: completion.completionTokens,
                started: started
            )
            return .completed(completion)
        } catch let error as AIProviderError where error == .missingAPIKey {
            writeLog(
                job: job,
                providerID: provider.id,
                modelID: modelID,
                outcome: .failed,
                promptTokens: nil,
                completionTokens: nil,
                started: started
            )
            return .refused(error.localizedDescription)
        } catch {
            if canFallBack {
                return await recoverFromLocalFailure(job: job, settings: settings, started: started)
            }
            writeLog(
                job: job,
                providerID: provider.id,
                modelID: modelID,
                outcome: .failed,
                promptTokens: nil,
                completionTokens: nil,
                started: started
            )
            let message = (error as? LocalizedError)?.errorDescription ?? "The AI request failed."
            return .refused(message)
        }
    }

    private func recoverFromLocalFailure(
        job: AIJob,
        settings: AISettings,
        started: Date
    ) async -> AIJobResult {
        if AIRouter.blocksCloud(job) {
            return enqueue(job, reason: .staysOnThisMac, settings: settings, started: started)
        }
        guard settings.allowCloudWhenLocalIsDown else {
            return enqueue(job, reason: .localDownCloudOff, settings: settings, started: started)
        }
        let modelID = settings.selection(for: job.task, language: job.language).cloudModelID
        return await send(
            provider: cloud,
            modelID: modelID,
            job: job,
            settings: settings,
            started: started,
            canFallBack: false
        )
    }

    private func run(provider: any AIProvider, modelID: String, job: AIJob) async throws -> AICompletion {
        switch job.task {
        case .chat, .extraction:
            let result = try await provider.complete(model: modelID, prompt: job.input)
            return AICompletion(
                text: result.text,
                providerID: provider.id,
                modelID: modelID,
                promptTokens: result.promptTokens,
                completionTokens: result.completionTokens
            )
        case .embedding:
            let result = try await provider.embed(model: modelID, input: job.input)
            return AICompletion(
                text: "",
                embedding: result.values,
                providerID: provider.id,
                modelID: modelID,
                promptTokens: result.promptTokens,
                completionTokens: nil
            )
        }
    }

    private func enqueue(
        _ job: AIJob,
        reason: AIQueueReason,
        settings: AISettings,
        started: Date
    ) -> AIJobResult {
        let item = QueuedAIJob(job: job, reason: reason, queuedAt: clock())
        let modelID = settings.selection(for: job.task, language: job.language).localModelID
        do {
            try queue.enqueue(item)
        } catch {
            writeLog(
                job: job,
                providerID: ProviderID.lmStudio,
                modelID: modelID,
                outcome: .failed,
                promptTokens: nil,
                completionTokens: nil,
                started: started
            )
            return .refused("Could not save this request on this Mac.")
        }
        writeLog(
            job: job,
            providerID: ProviderID.lmStudio,
            modelID: modelID,
            outcome: .queued,
            promptTokens: nil,
            completionTokens: nil,
            started: started
        )
        return .queued(item.id)
    }

    /// Writes one log row. Content is kept only for ordinary notes.
    private func writeLog(
        job: AIJob,
        providerID: String,
        modelID: String,
        outcome: AILogOutcome,
        promptTokens: Int?,
        completionTokens: Int?,
        started: Date
    ) {
        let content = job.sensitivity.staysOnThisMac ? nil : job.input
        let entry = AILogEntry(
            createdAt: clock(),
            providerID: providerID,
            modelID: modelID,
            task: job.task,
            language: job.language,
            durationMilliseconds: milliseconds(since: started),
            promptTokens: promptTokens,
            completionTokens: completionTokens,
            outcome: outcome,
            content: content
        )
        try? log.append(entry)
    }

    private func milliseconds(since start: Date) -> Int {
        let raw = clock().timeIntervalSince(start) * 1000
        guard raw.isFinite, raw > 0 else {
            return 0
        }
        if raw >= Double(Int.max) {
            return Int.max
        }
        return Int(raw)
    }
}
