import Foundation
import XCTest
@testable import TLAI

actor ScriptedHTTP: AIHTTPSending {
    private(set) var requests: [AIHTTPRequest] = []
    private let responder: @Sendable (AIHTTPRequest) throws -> AIHTTPResponse

    init(responder: @escaping @Sendable (AIHTTPRequest) throws -> AIHTTPResponse) {
        self.responder = responder
    }

    func send(_ request: AIHTTPRequest) async throws -> AIHTTPResponse {
        requests.append(request)
        return try responder(request)
    }
}

final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date: Date

    init(_ date: Date) {
        self.date = date
    }

    func now() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return date
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        date = date.addingTimeInterval(seconds)
        lock.unlock()
    }
}

enum AIFixtures {
    static func models(_ ids: [String]) -> Data {
        let items = ids.map { #"{"id":"\#($0)","object":"model","owned_by":"lmstudio"}"# }.joined(separator: ",")
        return Data(#"{"object":"list","data":[\#(items)]}"#.utf8)
    }

    static func chat(_ text: String, promptTokens: Int, completionTokens: Int) -> Data {
        let json = """
        {"choices":[{"message":{"role":"assistant","content":"\(text)"}}],"usage":{"prompt_tokens":\(promptTokens),"completion_tokens":\(completionTokens)}}
        """
        return Data(json.utf8)
    }

    static func embedding(_ values: [Double], promptTokens: Int) -> Data {
        let numbers = values.map { String($0) }.joined(separator: ",")
        let json = """
        {"data":[{"embedding":[\(numbers)],"index":0}],"usage":{"prompt_tokens":\(promptTokens)}}
        """
        return Data(json.utf8)
    }

    static func openAI(
        models: Data,
        chat: Data,
        embedding: Data,
        clock: TestClock? = nil
    ) -> @Sendable (AIHTTPRequest) throws -> AIHTTPResponse {
        { request in
            let path = request.url.path
            if path.hasSuffix("/models") {
                return AIHTTPResponse(statusCode: 200, body: models)
            }
            if path.hasSuffix("/chat/completions") {
                clock?.advance(by: 2)
                return AIHTTPResponse(statusCode: 200, body: chat)
            }
            if path.hasSuffix("/embeddings") {
                clock?.advance(by: 2)
                return AIHTTPResponse(statusCode: 200, body: embedding)
            }
            return AIHTTPResponse(statusCode: 404, body: Data())
        }
    }

    static func chatFields(_ request: AIHTTPRequest) throws -> (model: String, content: String) {
        struct Body: Decodable {
            struct Message: Decodable {
                var content: String
            }

            var model: String
            var messages: [Message]
        }
        let body = try JSONDecoder().decode(Body.self, from: request.body ?? Data())
        return (body.model, body.messages[0].content)
    }

    static func embedFields(_ request: AIHTTPRequest) throws -> (model: String, input: String) {
        struct Body: Decodable {
            var model: String
            var input: String
        }
        let body = try JSONDecoder().decode(Body.self, from: request.body ?? Data())
        return (body.model, body.input)
    }
}
