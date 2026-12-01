import XCTest
@testable import TLCapture

final class MediaNameTests: XCTestCase {
    func testRecordingNameIsTheContentHash() throws {
        let hash = String(repeating: "ab", count: 32)
        XCTAssertEqual(try MediaName.fileName(sha256: hash.uppercased(), fileExtension: ".M4A"), "\(hash).m4a")
        XCTAssertThrowsError(try MediaName.fileName(sha256: "nope", fileExtension: "m4a")) { error in
            XCTAssertEqual(error as? MediaNameError, .invalidHash)
        }
        XCTAssertThrowsError(try MediaName.fileName(sha256: hash, fileExtension: "../wav")) { error in
            XCTAssertEqual(error as? MediaNameError, .invalidExtension)
        }
    }
}
