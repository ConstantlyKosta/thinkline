import XCTest
@testable import TLCapture

final class RecordingTests: XCTestCase {
    func testSHA256MatchesTheEmptyAndAbcVectors() {
        XCTAssertEqual(
            SHA256.hexDigest(of: Data()),
            "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
        )
        XCTAssertEqual(
            SHA256.hexDigest(of: Data("abc".utf8)),
            "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
        )
    }

    func testWAVRoundTripKeepsThePCM() throws {
        let pcm = Data(repeating: 7, count: WavAudio.sampleRate) // half a second
        let wav = WavAudio.encode(pcm: pcm)
        XCTAssertEqual(try WavAudio.pcm(from: wav), pcm)
        XCTAssertEqual(WavAudio.durationSeconds(pcmByteCount: pcm.count), 0.5, accuracy: 0.001)
        XCTAssertThrowsError(try WavAudio.pcm(from: Data("nope".utf8)))
    }

    func testRecordingIsSavedOnceUnderTheContentHash() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-rec-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let pcm = Data(repeating: 1, count: WavAudio.sampleRate)
        let wav = WavAudio.encode(pcm: pcm)
        let relative = try RecordingStore.save(wav, in: directory)
        XCTAssertTrue(relative.hasPrefix("recordings/"))
        XCTAssertTrue(relative.hasSuffix(".wav"))
        let again = try RecordingStore.save(wav, in: directory)
        XCTAssertEqual(relative, again)
        let url = RecordingStore.fileURL(relativePath: relative, in: directory)
        XCTAssertEqual(try Data(contentsOf: url), wav)
        XCTAssertThrowsError(try RecordingStore.save(WavAudio.encode(pcm: Data([0, 1])), in: directory)) { error in
            XCTAssertEqual(error as? RecordingStoreError, .empty)
        }
    }

    func testFakeRecorderReturnsTheCannedPCM() throws {
        let pcm = Data(repeating: 3, count: 100)
        let recorder = FakeAudioCapture(pcm: pcm)
        XCTAssertFalse(recorder.isRecording)
        try recorder.start()
        XCTAssertTrue(recorder.isRecording)
        XCTAssertEqual(recorder.stop(), pcm)
        XCTAssertFalse(recorder.isRecording)
    }

    func testHotkeyNeedsAModifierAndRoundTrips() throws {
        XCTAssertTrue(VoiceHotkey.standard.hasModifier)
        XCTAssertEqual(VoiceHotkey.standard.displayName, "Control-Option-Space")
        let bare = VoiceHotkey(keyCode: 49, control: false, option: false, shift: false, command: false)
        XCTAssertFalse(bare.hasModifier)

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-hotkey-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        XCTAssertEqual(VoiceHotkey.load(from: directory), .standard)
        let custom = VoiceHotkey(keyCode: 49, control: true, option: false, shift: true, command: false)
        try custom.save(to: directory)
        XCTAssertEqual(VoiceHotkey.load(from: directory), custom)
    }
}
