import XCTest
import TLModel
@testable import TLSpeech

final class SpeechPlannerTests: XCTestCase {
    private let both: Set<String> = [SpeechRouting.whisperTurboID, SpeechRouting.hebrewModelID]

    func testHebrewUsesIvritAndAMissingModelUsesApple() {
        let ready = SpeechPlanner.plan(
            choice: .hebrew,
            detected: nil,
            detectionFinished: false,
            availableModels: both
        )
        XCTAssertEqual(ready.backend, .whisper)
        XCTAssertEqual(ready.modelID, SpeechRouting.hebrewModelID)
        XCTAssertEqual(ready.forcedLanguage, .hebrew)
        XCTAssertFalse(ready.detectsLanguage)

        let missing = SpeechPlanner.plan(
            choice: .hebrew,
            detected: nil,
            detectionFinished: false,
            availableModels: [SpeechRouting.whisperTurboID]
        )
        XCTAssertEqual(missing.backend, .apple)
        XCTAssertEqual(missing.forcedLanguage, .hebrew)
        XCTAssertEqual(
            SpeechPlanner.requiredModel(choice: .hebrew, detected: nil, detectionFinished: false),
            SpeechRouting.hebrewModelID
        )
    }

    func testAPinnedLanguageAndAutomaticDetection() {
        let english = SpeechPlanner.plan(
            choice: .english,
            detected: .hebrew,
            detectionFinished: true,
            availableModels: both
        )
        XCTAssertEqual(english.modelID, SpeechRouting.whisperTurboID)
        XCTAssertEqual(english.forcedLanguage, .english)

        let detect = SpeechPlanner.plan(
            choice: .automatic,
            detected: nil,
            detectionFinished: false,
            availableModels: [SpeechRouting.whisperTurboID]
        )
        XCTAssertTrue(detect.detectsLanguage)
        XCTAssertNil(detect.forcedLanguage)

        let hebrew = SpeechPlanner.plan(
            choice: .automatic,
            detected: .hebrew,
            detectionFinished: true,
            availableModels: both
        )
        XCTAssertEqual(hebrew.modelID, SpeechRouting.hebrewModelID)
        XCTAssertEqual(hebrew.forcedLanguage, .hebrew)

        let russian = SpeechPlanner.plan(
            choice: .automatic,
            detected: .russian,
            detectionFinished: true,
            availableModels: []
        )
        XCTAssertEqual(russian.backend, .apple)
        XCTAssertEqual(russian.forcedLanguage, .russian)
    }

    func testTheLanguageSettingRoundTrips() throws {
        let directory = URL(fileURLWithPath: "/tmp/tl-lang-\(UUID().uuidString.prefix(8))", isDirectory: true)
        XCTAssertEqual(SpeechLanguageSetting.load(from: directory), .automatic)
        try SpeechLanguageSetting.save(.russian, to: directory)
        XCTAssertEqual(SpeechLanguageSetting.load(from: directory), .russian)
        try? FileManager.default.removeItem(at: directory)
    }

    func testModelFilesAndTheWhisperLog() {
        XCTAssertEqual(SpeechModels.fileName(for: SpeechRouting.whisperTurboID), SpeechModels.turboFileName)
        XCTAssertEqual(SpeechModels.fileName(for: SpeechRouting.hebrewModelID), SpeechModels.hebrewFileName)
        XCTAssertEqual(SpeechModels.downloadURL(for: SpeechRouting.hebrewModelID).host, "huggingface.co")
        let log = "whisper_full_with_state: auto-detected language: ru (p = 0.990)\n"
        XCTAssertEqual(WhisperTranscript.detectedLanguage(in: log), .russian)
        XCTAssertNil(WhisperTranscript.detectedLanguage(in: "auto-detected language: de (p = 0.8)"))
        let text = WhisperTranscript.text(fileText: "", log: "[00:00:00.000 --> 00:00:01.000]  Buy milk\n")
        XCTAssertEqual(text, "Buy milk")
        XCTAssertNil(WhisperExecutable.resolve(environment: [:], extraPaths: []))
    }
}
