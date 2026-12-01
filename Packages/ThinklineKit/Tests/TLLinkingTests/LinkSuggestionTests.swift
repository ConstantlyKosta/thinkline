import XCTest
import TLEmbed
import TLModel
@testable import TLLinking

final class LinkSuggestionTests: XCTestCase {
    func testOnlySimilarNotesFromTheSameModelAreSuggested() {
        let from = RecordID("a")
        let to = RecordID("b")
        let qwen = EmbeddingVector(modelID: EmbeddingDefaults.modelID, values: [1, 0])
        let other = EmbeddingVector(modelID: "other-model", values: [1, 0])

        let suggested = LinkSuggestions.suggest(from: from, to: to, vectors: (qwen, qwen), similarity: 0.72)
        XCTAssertEqual(suggested?.state, .suggested)
        XCTAssertEqual(suggested?.confidence, 0.72)

        XCTAssertNil(LinkSuggestions.suggest(from: from, to: to, vectors: (qwen, qwen), similarity: 0.71))
        XCTAssertNil(LinkSuggestions.suggest(from: from, to: to, vectors: (qwen, other), similarity: 0.99))
        XCTAssertNil(LinkSuggestions.suggest(from: from, to: from, vectors: (qwen, qwen), similarity: 1))
    }
}
