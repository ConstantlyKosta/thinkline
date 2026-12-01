public struct EmbeddingVector: Equatable, Sendable {
    public var modelID: String
    public var dimensions: Int
    public var values: [Float]

    public init(modelID: String, values: [Float]) {
        self.modelID = modelID
        self.values = values
        self.dimensions = values.count
    }
}

public enum EmbeddingDefaults {
    /// Qwen3-Embedding-0.6B. Vectors from any other model are not comparable with these.
    public static let modelID = "Qwen/Qwen3-Embedding-0.6B"
}

public enum EmbeddingRules {
    public static func canCompare(_ lhs: EmbeddingVector, _ rhs: EmbeddingVector) -> Bool {
        lhs.modelID == rhs.modelID && lhs.dimensions == rhs.dimensions && lhs.dimensions > 0
    }
}
