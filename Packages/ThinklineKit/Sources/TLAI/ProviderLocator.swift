import Foundation

public enum ProviderID {
    public static let lmStudio = "lmstudio"
    public static let openAICompatible = "openai-compatible"
    public static let lmStudioDefaultBaseURL = URL(string: "http://127.0.0.1:1234/v1")!
}

public enum ProviderLocation: Equatable, Sendable {
    case local
    case cloud
}

public enum ProviderLocator {
    /// Anything other than this Mac's loopback address counts as cloud.
    public static func locate(baseURL: URL) -> ProviderLocation {
        let host = baseURL.host?.lowercased() ?? ""
        if host == "localhost" || host == "127.0.0.1" || host == "::1" {
            return .local
        }
        return .cloud
    }
}
