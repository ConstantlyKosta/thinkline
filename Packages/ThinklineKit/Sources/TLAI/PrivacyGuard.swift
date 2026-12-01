import TLModel

public enum CloudSendDecision: Equatable, Sendable {
    case allowed
    case refused(String)
}

public enum PrivacyGuard {
    /// Decides whether this record may be sent to a cloud model.
    /// A local model is a separate path and does not call this.
    public static func decideCloudSend(
        sensitivity: DataSensitivity,
        jobAllowsCloud: Bool
    ) -> CloudSendDecision {
        switch sensitivity {
        case .private:
            return .refused("Private entries stay on this Mac.")
        case .health:
            return .refused("Health data stays on this Mac.")
        case .people:
            return .refused("People data stays on this Mac.")
        case .ordinary:
            if jobAllowsCloud {
                return .allowed
            }
            return .refused("Cloud AI is turned off for this job.")
        }
    }
}
