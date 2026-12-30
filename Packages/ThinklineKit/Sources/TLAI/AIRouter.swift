import Foundation

public struct LocalEndpointStatus: Equatable, Sendable {
    public var isReachable: Bool
    public var location: ProviderLocation

    public init(isReachable: Bool, location: ProviderLocation) {
        self.isReachable = isReachable
        self.location = location
    }

    /// A server on this Mac that answered.
    public var isLocalAndReady: Bool {
        isReachable && location == .local
    }
}

public enum AIQueueReason: String, Codable, Equatable, Sendable {
    /// Private, health, or People data, and LM Studio is not available on this Mac.
    case staysOnThisMac
    /// Ordinary data, LM Studio is down, and the owner has not allowed the cloud.
    case localDownCloudOff

    public var explanation: String {
        switch self {
        case .staysOnThisMac:
            return "This stays on this Mac, and LM Studio is not running."
        case .localDownCloudOff:
            return "LM Studio is not running, and cloud AI is turned off."
        }
    }
}

public enum AIRoute: Equatable, Sendable {
    case send(provider: AIProviderKind, modelID: String)
    case queue(AIQueueReason)
}

public enum AIRouter {
    /// Picks a provider and a model for this task and language.
    ///
    /// Private, health, and People data never take the cloud branch. If LM Studio
    /// is down they wait on this Mac. Ordinary data uses the cloud only when the
    /// owner chose it, or allowed it as a fallback.
    public static func route(
        job: AIJob,
        settings: AISettings,
        local: LocalEndpointStatus
    ) -> AIRoute {
        let selection = settings.selection(for: job.task, language: job.language)
        if blocksCloud(job) {
            if local.isLocalAndReady {
                return .send(provider: .lmStudio, modelID: selection.localModelID)
            }
            return .queue(.staysOnThisMac)
        }

        switch selection.provider {
        case .lmStudio:
            if local.isLocalAndReady {
                return .send(provider: .lmStudio, modelID: selection.localModelID)
            }
            if settings.allowCloudWhenLocalIsDown {
                return .send(provider: .cloud, modelID: selection.cloudModelID)
            }
            return .queue(.localDownCloudOff)
        case .cloud:
            return .send(provider: .cloud, modelID: selection.cloudModelID)
        }
    }

    /// True when the privacy guard would refuse a cloud send even if the job allows one.
    static func blocksCloud(_ job: AIJob) -> Bool {
        if case .refused = PrivacyGuard.decideCloudSend(sensitivity: job.sensitivity, jobAllowsCloud: true) {
            return true
        }
        return false
    }
}
