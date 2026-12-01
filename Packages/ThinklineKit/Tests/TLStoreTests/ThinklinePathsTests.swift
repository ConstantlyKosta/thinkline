import XCTest
@testable import TLStore

final class ThinklinePathsTests: XCTestCase {
    func testTheEnvironmentVariableOverridesTheSharedFolder() {
        let directory = ThinklinePaths.dataDirectory(
            environment: [ThinklinePaths.environmentVariable: "/tmp/thinkline-test"],
            homeDirectory: URL(fileURLWithPath: "/home/someone", isDirectory: true)
        )
        XCTAssertEqual(directory.path, "/tmp/thinkline-test")
        XCTAssertEqual(
            ThinklinePaths.databaseURL(in: directory).path,
            "/tmp/thinkline-test/thinkline.sqlite"
        )
    }

    func testTheDefaultFolderIsApplicationSupportThinkline() {
        let home = URL(fileURLWithPath: "/Users/konsta", isDirectory: true)
        let directory = ThinklinePaths.dataDirectory(environment: [:], homeDirectory: home)
        XCTAssertEqual(directory.path, "/Users/konsta/Library/Application Support/Thinkline")
    }

    func testABlankOverrideDoesNotReplaceTheDefault() {
        let home = URL(fileURLWithPath: "/Users/konsta", isDirectory: true)
        let directory = ThinklinePaths.dataDirectory(
            environment: [ThinklinePaths.environmentVariable: "   "],
            homeDirectory: home
        )
        XCTAssertEqual(directory.path, "/Users/konsta/Library/Application Support/Thinkline")
    }
}
