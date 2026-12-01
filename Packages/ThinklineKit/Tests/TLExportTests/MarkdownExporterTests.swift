import XCTest
import TLModel
@testable import TLExport

final class MarkdownExporterTests: XCTestCase {
    func testExportIncludesTheLanguage() {
        let markdown = MarkdownExporter.entry(
            id: RecordID("note-1"),
            language: .russian,
            title: "Утро",
            body: "Прогулка"
        )
        XCTAssertTrue(markdown.contains("language: ru"))
        XCTAssertTrue(markdown.contains("# Утро"))
        XCTAssertTrue(markdown.contains("Прогулка"))
    }
}
