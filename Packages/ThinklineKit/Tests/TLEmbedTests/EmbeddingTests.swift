import XCTest
@testable import TLEmbed

final class EmbeddingTests: XCTestCase {
    func testVectorsFromDifferentModelsCannotBeCompared() {
        XCTAssertEqual(EmbeddingDefaults.modelID, "Qwen/Qwen3-Embedding-0.6B")
        let qwen = EmbeddingVector(modelID: EmbeddingDefaults.modelID, values: [1, 0])
        let other = EmbeddingVector(modelID: "other-model", values: [1, 0])
        let empty = EmbeddingVector(modelID: EmbeddingDefaults.modelID, values: [])
        XCTAssertTrue(EmbeddingRules.canCompare(qwen, qwen))
        XCTAssertFalse(EmbeddingRules.canCompare(qwen, other))
        XCTAssertFalse(EmbeddingRules.canCompare(qwen, empty))
    }
}
