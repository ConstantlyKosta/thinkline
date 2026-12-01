import XCTest
import TLModel
@testable import TLExtract

final class ExtractionPlannerTests: XCTestCase {
    func testAPrivateNoteIsNotPlannedForTheCloud() {
        let request = ExtractionRequest(entryID: RecordID("note-1"), language: .hebrew, text: "שלום")
        XCTAssertEqual(request.schemaName, ExtractionRequest.schemaName)
        let job = ExtractionPlanner.plan(request: request, sensitivity: .private, jobAllowsCloud: true)
        XCTAssertEqual(job.request.language, .hebrew)
        guard case .refused = job.cloudDecision else {
            return XCTFail("A private note must not be sent to the cloud")
        }
    }
}
