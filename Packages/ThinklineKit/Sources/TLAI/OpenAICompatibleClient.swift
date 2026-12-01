import Foundation

/// Chat, embeddings, and the model list for an OpenAI-compatible `/v1` server.
///
/// LM Studio and the cloud provider both use this. The cloud provider passes
/// an Authorization header. LM Studio does not.
struct OpenAICompatibleClient: Sendable {
    var baseURL: URL
    var http: any AIHTTPSending
    var authorizationHeader: String?

    func listModels() async throws -> [RemoteModel] {
        let data = try await get(path: "models")
        let decoded = try decode(ModelsPayload.self, from: data)
        return decoded.data
            .map { RemoteModel(id: $0.id, owner: $0.owned_by) }
            .sorted { $0.id < $1.id }
    }

    func complete(model: String, prompt: String) async throws -> AITextResult {
        let body = ChatPayload(
            model: model,
            messages: [ChatMessage(role: "user", content: prompt)]
        )
        let data = try await post(path: "chat/completions", body: body)
        let decoded = try decode(ChatResponsePayload.self, from: data)
        guard let text = decoded.choices.first?.message.content, !text.isEmpty else {
            throw AIProviderError.emptyChoice
        }
        return AITextResult(
            text: text,
            promptTokens: decoded.usage?.prompt_tokens,
            completionTokens: decoded.usage?.completion_tokens
        )
    }

    func embed(model: String, input: String) async throws -> AIEmbeddingResult {
        let data = try await post(path: "embeddings", body: EmbedPayload(model: model, input: input))
        let decoded = try decode(EmbedResponsePayload.self, from: data)
        guard let values = decoded.data.first?.embedding, !values.isEmpty else {
            throw AIProviderError.emptyChoice
        }
        return AIEmbeddingResult(values: values, promptTokens: decoded.usage?.prompt_tokens)
    }

    private func get(path: String) async throws -> Data {
        try await send(method: "GET", path: path, payload: nil)
    }

    private func post(path: String, body: some Encodable) async throws -> Data {
        try await send(method: "POST", path: path, payload: try JSONEncoder().encode(body))
    }

    private func send(method: String, path: String, payload: Data?) async throws -> Data {
        guard let url = OpenAIPaths.url(base: baseURL, suffix: path) else {
            throw AIProviderError.badURL
        }
        var headers = ["Accept": "application/json"]
        if payload != nil {
            headers["Content-Type"] = "application/json"
        }
        if let authorizationHeader {
            headers["Authorization"] = authorizationHeader
        }
        let response = try await http.send(
            AIHTTPRequest(url: url, method: method, headers: headers, body: payload)
        )
        guard (200..<300).contains(response.statusCode) else {
            throw AIProviderError.badStatus(code: response.statusCode)
        }
        return response.body
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AIProviderError.unreadableResponse
        }
    }
}

private struct ModelsPayload: Decodable {
    struct Item: Decodable {
        var id: String
        var owned_by: String?
    }

    var data: [Item]
}

private struct ChatMessage: Encodable {
    var role: String
    var content: String
}

private struct ChatPayload: Encodable {
    var model: String
    var messages: [ChatMessage]
}

private struct UsagePayload: Decodable {
    var prompt_tokens: Int?
    var completion_tokens: Int?
}

private struct ChatResponsePayload: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            var content: String?
        }

        var message: Message
    }

    var choices: [Choice]
    var usage: UsagePayload?
}

private struct EmbedPayload: Encodable {
    var model: String
    var input: String
}

private struct EmbedResponsePayload: Decodable {
    struct Item: Decodable {
        var embedding: [Double]
    }

    var data: [Item]
    var usage: UsagePayload?
}
