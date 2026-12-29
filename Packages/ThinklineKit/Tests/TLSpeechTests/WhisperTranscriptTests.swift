import XCTest
import TLModel
@testable import TLSpeech

final class WhisperTranscriptTests: XCTestCase {
    func testTranscriptPrefersTheTextFileAndDropsLogLines() {
        let text = WhisperTranscript.text(
            fileText: "  Buy milk\n",
            log: "whisper_init_from_file: loading\n[00:00:00.000 --> 00:00:01.000] ignored"
        )
        XCTAssertEqual(text, "Buy milk")

        let fromLog = WhisperTranscript.text(
            fileText: "",
            log: """
            whisper_full: processing
            [00:00:00.000 --> 00:00:01.200]  Hello there
            system_info: n_threads = 4
            """
        )
        XCTAssertEqual(fromLog, "Hello there")
    }

    func testDetectedLanguageReadsTheWhisperLog() {
        XCTAssertEqual(
            WhisperTranscript.detectedLanguage(in: "whisper: auto-detected language: he (p = 0.98)"),
            .hebrew
        )
        XCTAssertEqual(
            WhisperTranscript.detectedLanguage(in: "auto-detected language: RU"),
            .russian
        )
        XCTAssertNil(WhisperTranscript.detectedLanguage(in: "no language here"))
        XCTAssertNil(WhisperTranscript.detectedLanguage(in: "auto-detected language: fr"))
    }

    func testCLIArgumentsForceHebrewAndCanDetectOnly() {
        let audio = URL(fileURLWithPath: "/tmp/a.wav")
        let model = URL(fileURLWithPath: "/tmp/m.bin")
        let stem = URL(fileURLWithPath: "/tmp/out")
        let forced = WhisperTranscript.arguments(
            audio: audio,
            model: model,
            outputStem: stem,
            language: .hebrew,
            detectOnly: false
        )
        XCTAssertTrue(forced.contains("he"))
        XCTAssertFalse(forced.contains("-dl"))
        let detect = WhisperTranscript.arguments(
            audio: audio,
            model: model,
            outputStem: stem,
            language: nil,
            detectOnly: true
        )
        XCTAssertTrue(detect.contains("auto"))
        XCTAssertTrue(detect.contains("-dl"))
    }

    func testExecutablePrefersTheEnvironmentOverride() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let tool = directory.appendingPathComponent("whisper-cli")
        try Data("#!/bin/sh\n".utf8).write(to: tool)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tool.path)
        let found = WhisperExecutable.resolve(
            environment: ["THINKLINE_WHISPER_CLI": tool.path, "PATH": ""],
            extraPaths: []
        )
        XCTAssertEqual(found?.path, tool.path)
        XCTAssertNil(
            WhisperExecutable.resolve(
                environment: ["THINKLINE_WHISPER_CLI": directory.appendingPathComponent("missing").path, "PATH": ""],
                extraPaths: []
            )
        )
    }
}
