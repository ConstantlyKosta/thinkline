import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct AIHTTPRequest: Equatable, Sendable {
    public var url: URL
    public var method: String
    public var headers: [String: String]
    public var body: Data?

    public init(url: URL, method: String, headers: [String: String], body: Data?) {
        self.url = url
        self.method = method
        self.headers = headers
        self.body = body
    }
}

public struct AIHTTPResponse: Equatable, Sendable {
    public var statusCode: Int
    public var body: Data

    public init(statusCode: Int, body: Data) {
        self.statusCode = statusCode
        self.body = body
    }
}

/// The only way a provider talks to a server. Tests pass a fake.
public protocol AIHTTPSending: Sendable {
    func send(_ request: AIHTTPRequest) async throws -> AIHTTPResponse
}

public struct URLSessionHTTPSender: AIHTTPSending, @unchecked Sendable {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func send(_ request: AIHTTPRequest) async throws -> AIHTTPResponse {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.httpMethod = request.method
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        urlRequest.httpBody = request.body
        let (data, response) = try await session.data(for: urlRequest)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        return AIHTTPResponse(statusCode: status, body: data)
    }
}

public enum AIProviderError: Error, Equatable, Sendable, LocalizedError {
    case badStatus(code: Int)
    case emptyChoice
    case unreadableResponse
    case missingAPIKey
    case badURL

    public var errorDescription: String? {
        switch self {
        case .badStatus(let code):
            return "The AI server returned status \(code)."
        case .emptyChoice:
            return "The AI server returned no text."
        case .unreadableResponse:
            return "The AI server returned a response Thinkline could not read."
        case .missingAPIKey:
            return "Add a cloud API key in Thinkline Core settings."
        case .badURL:
            return "The AI server address is not a valid URL."
        }
    }
}

enum OpenAIPaths {
    /// Joins a base such as `http://localhost:1234/v1` with `chat/completions`.
    static func url(base: URL, suffix: String) -> URL? {
        guard var components = URLComponents(url: base, resolvingAgainstBaseURL: false) else {
            return nil
        }
        let basePath = components.path.hasSuffix("/") ? String(components.path.dropLast()) : components.path
        let extra = suffix.hasPrefix("/") ? String(suffix.dropFirst()) : suffix
        components.path = basePath + "/" + extra
        return components.url
    }
}
