import XCTest
import TLCapture
import TLModel
@testable import TLSpeech

final class SpeechFixtureTests: XCTestCase {
    func testFixtureClipsAreSixteenKilohertzMono() throws {
        let clips = try loadClips()
        XCTAssertEqual(clips.map(\.language), ["en", "ru", "he"])
        for clip in clips {
            let wav = try Data(contentsOf: audioDirectory().appendingPathComponent(clip.file))
            XCTAssertEqual(WavAudio.sampleRate(of: wav), 16_000, clip.file)
            XCTAssertEqual(WavAudio.channelCount(of: wav), 1, clip.file)
            XCTAssertGreaterThan(wav.count, 44)
        }
    }

    func testFixtureClipsStayWithinTheErrorRate() throws {
        guard let executable = WhisperExecutable.resolve(extraPaths: [whisperInstall()]) else {
            throw XCTSkip("whisper.cpp is not built. Run Tools/build-whisper.sh.")
        }
        guard let models = SpeechModels.modelsDirectoryForFixtures() else {
            throw XCTSkip(
                "Set THINKLINE_MODELS to a folder with \(SpeechModels.turboFileName) and \(SpeechModels.hebrewFileName)."
            )
        }
        let whisper = WhisperCLI(executable: executable)
        let turbo = models.appendingPathComponent(SpeechModels.turboFileName)
        let hebrew = models.appendingPathComponent(SpeechModels.hebrewFileName)
        for clip in try loadClips() {
            let audio = audioDirectory().appendingPathComponent(clip.file)
            let model = clip.language == "he" ? hebrew : turbo
            let language = Language(rawValue: clip.language)
            let heard = try whisper.transcribe(audio: audio, model: model, language: language)
            let rate = TranscriptScore.wordErrorRate(hypothesis: heard, reference: clip.text)
            XCTAssertLessThanOrEqual(
                rate,
                TranscriptScore.maximumWordErrorRate,
                "\(clip.file) heard “\(heard)” against “\(clip.text)”"
            )
        }
    }

    private func audioDirectory() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/audio", isDirectory: true)
    }

    private func whisperInstall() -> URL {
        audioDirectory()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("ThirdParty/whisper-install/whisper-cli")
    }

    private func loadClips() throws -> [Clip] {
        let data = try Data(contentsOf: audioDirectory().appendingPathComponent("expected.json"))
        return try JSONDecoder().decode([Clip].self, from: data)
    }

    private struct Clip: Decodable {
        var file: String
        var language: String
        var text: String
    }
}
