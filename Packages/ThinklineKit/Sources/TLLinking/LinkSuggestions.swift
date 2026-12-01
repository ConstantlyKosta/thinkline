import TLEmbed
import TLModel

public enum LinkSuggestionState: String, Sendable, Codable {
    case suggested
    case accepted
    case rejected
}

public struct SuggestedLink: Equatable, Sendable {
    public var from: RecordID
    public var to: RecordID
    public var confidence: Double
    public var state: LinkSuggestionState
}

public enum LinkSuggestions {
    /// Cosine similarity at or above this value can become a suggestion. You still accept it.
    public static let minimumSimilarity = 0.72

    public static func suggest(
        from: RecordID,
        to: RecordID,
        vectors: (EmbeddingVector, EmbeddingVector),
        similarity: Double
    ) -> SuggestedLink? {
        guard from != to else {
            return nil
        }
        guard EmbeddingRules.canCompare(vectors.0, vectors.1) else {
            return nil
        }
        guard similarity >= minimumSimilarity else {
            return nil
        }
        return SuggestedLink(
            from: from,
            to: to,
            confidence: similarity,
            state: .suggested
        )
    }
}
