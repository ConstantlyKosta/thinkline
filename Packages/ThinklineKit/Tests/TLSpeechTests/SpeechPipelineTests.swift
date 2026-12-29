import XCTest
import TLCapture
import TLModel
import TLStore
@testable import TLSpeech

final class SpeechPipelineTests: XCTestCase {
    func testWhisperIsUsedWhenTheModelIsPresent() async throws {
        let whisper = FakeSpeechEngine(detected: .english, transcript: "Buy milk")
        let apple = FakeSpeechEngine(transcript: "apple")
        let pipeline = SpeechPipeline(
            whisper: whisper,
            apple: apple,
            availability: SpeechAvailability(
                whisperCLI: true,
                installedModels: [SpeechRouting.whisperTurboID],
                appleSpeech: true
            )
        )
        let heard = try await pipeline.transcribe(
            audio: URL(fileURLWithPath: "/tmp/note.wav"),
            choice: .english,
            interfaceLanguage: .english
        )
        XCTAssertEqual(heard.text, "Buy milk")
        XCTAssertEqual(heard.backend, .whisper)
        XCTAssertEqual(whisper.transcribeCalls.count, 1)
        XCTAssertEqual(apple.transcribeCalls.count, 0)
    }

    func testAutomaticHebrewUsesTheIvritModelAfterDetection() async throws {
        let whisper = FakeSpeechEngine(detected: .hebrew, transcript: "שלום")
        let pipeline = SpeechPipeline(
            whisper: whisper,
            apple: FakeSpeechEngine(transcript: "apple"),
            availability: SpeechAvailability(
                whisperCLI: true,
                installedModels: [SpeechRouting.whisperTurboID, SpeechRouting.hebrewModelID],
                appleSpeech: true
            )
        )
        let heard = try await pipeline.transcribe(
            audio: URL(fileURLWithPath: "/tmp/note.wav"),
            choice: .automatic,
            interfaceLanguage: .english
        )
        XCTAssertEqual(heard.language, .hebrew)
        XCTAssertEqual(heard.text, "שלום")
        XCTAssertEqual(whisper.detectCalls, 1)
        XCTAssertEqual(whisper.transcribeCalls.last?.1, SpeechRouting.hebrewModelID)
    }

    func testMissingModelFallsBackToAppleSpeech() async throws {
        let whisper = FakeSpeechEngine(transcript: "whisper")
        let apple = FakeSpeechEngine(transcript: "from apple")
        let pipeline = SpeechPipeline(
            whisper: whisper,
            apple: apple,
            availability: SpeechAvailability(
                whisperCLI: true,
                installedModels: [],
                appleSpeech: true
            )
        )
        let heard = try await pipeline.transcribe(
            audio: URL(fileURLWithPath: "/tmp/note.wav"),
            choice: .russian,
            interfaceLanguage: .russian
        )
        XCTAssertEqual(heard.backend, .apple)
        XCTAssertEqual(heard.text, "from apple")
        XCTAssertEqual(heard.language, .russian)
        XCTAssertEqual(whisper.transcribeCalls.count, 0)
        XCTAssertEqual(apple.transcribeCalls.count, 1)
    }

    func testWhisperFailureFallsBackToAppleSpeech() async throws {
        let whisper = FakeSpeechEngine(transcript: "whisper")
        whisper.transcribeError = SpeechEngineError.failed
        let apple = FakeSpeechEngine(transcript: "recovered")
        let pipeline = SpeechPipeline(
            whisper: whisper,
            apple: apple,
            availability: SpeechAvailability(
                whisperCLI: true,
                installedModels: [SpeechRouting.whisperTurboID],
                appleSpeech: true
            )
        )
        let heard = try await pipeline.transcribe(
            audio: URL(fileURLWithPath: "/tmp/note.wav"),
            choice: .english,
            interfaceLanguage: .english
        )
        XCTAssertEqual(heard.backend, .apple)
        XCTAssertEqual(heard.text, "recovered")
    }

    func testTranscriptIsStoredAsAVoiceNoteTheReaderCanLoad() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-voice-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let writer = try ThinklineStore.open(at: directory, role: .writer)
        let pcm = Data(repeating: 2, count: WavAudio.sampleRate)
        let relative = try RecordingStore.save(WavAudio.encode(pcm: pcm), in: directory)
        let pending = try VoiceNoteWriter.begin(
            store: writer,
            audioRelativePath: relative,
            language: .english,
            placeholder: "Transcribing…",
            id: "voice-1"
        )
        XCTAssertEqual(pending.kind, .voice)
        XCTAssertEqual(pending.audioPath, relative)
        XCTAssertEqual(pending.transcript, "Transcribing…")

        let finished = try VoiceNoteWriter.finish(
            store: writer,
            id: "voice-1",
            transcript: "Помыть посуду",
            language: .russian
        )
        XCTAssertEqual(finished.transcript, "Помыть посуду")
        XCTAssertEqual(finished.language, .russian)
        XCTAssertEqual(finished.kind, .voice)

        let reader = try ThinklineStore.open(at: directory, role: .reader)
        let loaded = try reader.entry(id: RecordID("voice-1"))
        XCTAssertEqual(loaded?.transcript, "Помыть посуду")
        XCTAssertEqual(loaded?.audioPath, relative)
        XCTAssertThrowsError(
            try VoiceNoteWriter.finish(store: reader, id: "voice-1", transcript: "no", language: .english)
        )
    }

    func testLanguageSettingRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-lang-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertEqual(SpeechLanguageSetting.load(from: directory), .automatic)
        try SpeechLanguageSetting.save(.hebrew, to: directory)
        XCTAssertEqual(SpeechLanguageSetting.load(from: directory), .hebrew)
    }

    func testModelInstallIgnoresAPartialDownload() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-models-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let models = SpeechModels.directory(in: directory)
        try FileManager.default.createDirectory(at: models, withIntermediateDirectories: true)
        let turbo = SpeechModels.fileURL(for: SpeechRouting.whisperTurboID, in: directory)
        try Data(repeating: 1, count: 100).write(to: turbo)
        XCTAssertFalse(SpeechModels.isInstalled(SpeechRouting.whisperTurboID, in: directory, minimumByteCount: 1000))
        try Data(repeating: 1, count: 2000).write(to: turbo)
        XCTAssertTrue(SpeechModels.isInstalled(SpeechRouting.whisperTurboID, in: directory, minimumByteCount: 1000))
        XCTAssertEqual(
            SpeechModels.installedModelIDs(in: directory, minimumByteCount: 1000),
            [SpeechRouting.whisperTurboID]
        )
        XCTAssertEqual(SpeechModels.fileName(for: SpeechRouting.hebrewModelID), SpeechModels.hebrewFileName)
        XCTAssertEqual(SpeechModels.downloadURL(for: SpeechRouting.whisperTurboID), SpeechModels.turboDownload)
    }
}
