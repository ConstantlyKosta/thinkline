import XCTest
import TLModel
@testable import TLAI

final class PrivacyGuardTests: XCTestCase {
    func testPrivateHealthAndPeopleDataNeverGoToTheCloud() {
        for sensitivity in [DataSensitivity.private, .health, .people] {
            let decision = PrivacyGuard.decideCloudSend(sensitivity: sensitivity, jobAllowsCloud: true)
            guard case .refused = decision else {
                return XCTFail("Expected \(sensitivity) to stay on this Mac")
            }
        }

        XCTAssertEqual(
            PrivacyGuard.decideCloudSend(sensitivity: .ordinary, jobAllowsCloud: true),
            .allowed
        )
        guard case .refused = PrivacyGuard.decideCloudSend(sensitivity: .ordinary, jobAllowsCloud: false) else {
            return XCTFail("Cloud stays off until the job allows it")
        }

        XCTAssertEqual(ProviderLocator.locate(baseURL: ProviderID.lmStudioDefaultBaseURL), .local)
        XCTAssertEqual(ProviderLocator.locate(baseURL: URL(string: "http://localhost:1234/v1")!), .local)
        XCTAssertEqual(ProviderLocator.locate(baseURL: URL(string: "https://api.openai.com/v1")!), .cloud)
    }
}
