import XCTest
import TLModel
@testable import TLSpeech

final class SpeechPlannerTests: XCTestCase {
    private let turbo = SpeechRouting.whisperTurboID
    private let hebrew = SpeechRouting.hebrewModelID

    func testPinnedHebrewUsesTheIvritModel() {
        let plan = SpeechPlanner.plan(
            choice: .hebrew,
            detected: nil,
            detectionFinished: true,
            availability: ready(models: [turbo, hebrew])
        )
        XCTAssertEqual(plan.backend, .whisper)
        XCTAssertEqual(plan.modelID, hebrew)
        XCTAssertEqual(plan.forcedLanguage, .hebrew)
        XCTAssertFalse(plan.detectsLanguage)
    }

    func testEnglishAndRussianUseLargeV3Turbo() {
        for choice in [SpeechLanguageChoice.english, .russian] {
            let plan = SpeechPlanner.plan(
                choice: choice,
                detected: nil,
                detectionFinished: true,
                availability: ready(models: [turbo, hebrew])
            )
            XCTAssertEqual(plan.backend, .whisper)
            XCTAssertEqual(plan.modelID, turbo)
            XCTAssertEqual(plan.forcedLanguage, choice.language)
        }
    }

    func testAutomaticStartsWithLanguageDetectionOnTurbo() {
        let plan = SpeechPlanner.plan(
            choice: .automatic,
            detected: nil,
            detectionFinished: false,
            availability: ready(models: [turbo])
        )
        XCTAssertEqual(plan.backend, .whisper)
        XCTAssertEqual(plan.modelID, turbo)
        XCTAssertNil(plan.forcedLanguage)
        XCTAssertTrue(plan.detectsLanguage)
        XCTAssertEqual(
            SpeechPlanner.requiredModel(choice: .automatic, detected: nil, detectionFinished: false),
            turbo
        )
    }

    func testDetectedHebrewSwitchesToTheIvritModel() {
        let plan = SpeechPlanner.plan(
            choice: .automatic,
            detected: .hebrew,
            detectionFinished: true,
            availability: ready(models: [turbo, hebrew])
        )
        XCTAssertEqual(plan.modelID, hebrew)
        XCTAssertEqual(plan.forcedLanguage, .hebrew)
        XCTAssertEqual(
            SpeechPlanner.requiredModel(choice: .automatic, detected: .hebrew, detectionFinished: true),
            hebrew
        )
    }

    func testMissingWhisperOrModelFallsBackToAppleSpeech() {
        let noCLI = SpeechPlanner.plan(
            choice: .english,
            detected: nil,
            detectionFinished: true,
            availability: SpeechAvailability(whisperCLI: false, installedModels: [turbo], appleSpeech: true)
        )
        XCTAssertEqual(noCLI.backend, .apple)
        XCTAssertNil(noCLI.modelID)

        let missingHebrew = SpeechPlanner.plan(
            choice: .hebrew,
            detected: nil,
            detectionFinished: true,
            availability: ready(models: [turbo])
        )
        XCTAssertEqual(missingHebrew.backend, .apple)
        XCTAssertEqual(missingHebrew.forcedLanguage, .hebrew)
        XCTAssertNotEqual(missingHebrew.modelID, turbo)
    }

    func testNoEngineIsUnavailable() {
        let plan = SpeechPlanner.plan(
            choice: .russian,
            detected: nil,
            detectionFinished: true,
            availability: SpeechAvailability(whisperCLI: false, installedModels: [], appleSpeech: false)
        )
        XCTAssertEqual(plan.backend, .unavailable)
    }

    private func ready(models: Set<String>) -> SpeechAvailability {
        SpeechAvailability(whisperCLI: true, installedModels: models, appleSpeech: true)
    }
}
