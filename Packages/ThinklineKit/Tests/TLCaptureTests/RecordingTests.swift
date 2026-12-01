import XCTest
@testable import TLCapture

final class RecordingTests: XCTestCase {
    func testTheRecordingHashMatchesSHA256() {
        XCTAssertEqual(SHA256Hash.hex(Data("abc".utf8)), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        XCTAssertEqual(SHA256Hash.hex(Data()), "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
    }

    func testARecordingIsSixteenKilohertzMono() {
        let wav = WavAudio.encode(samples: [1, -2, 3])
        XCTAssertEqual(WavAudio.sampleRate(of: wav), 16_000)
        XCTAssertEqual(WavAudio.channelCount(of: wav), 1)
        XCTAssertEqual(wav.count, 44 + 6)
    }

    func testTheSameRecordingIsStoredOnce() throws {
        let directory = URL(fileURLWithPath: "/tmp/tl-rec-\(UUID().uuidString.prefix(8))", isDirectory: true)
        let wav = WavAudio.encode(samples: [8, 9])
        let first = try RecordingStore.save(wav, in: directory)
        let second = try RecordingStore.save(wav, in: directory)
        XCTAssertEqual(first, second)
        XCTAssertTrue(first.hasPrefix("recordings/"))
        XCTAssertTrue(first.hasSuffix(".wav"))
        let url = directory.appendingPathComponent(first)
        XCTAssertEqual(try Data(contentsOf: url), wav)
        try? FileManager.default.removeItem(at: directory)
    }

    func testTheStandardHotkeyIsControlOptionSpace() throws {
        let directory = URL(fileURLWithPath: "/tmp/tl-key-\(UUID().uuidString.prefix(8))", isDirectory: true)
        XCTAssertEqual(VoiceHotkey.load(from: directory), .standard)
        XCTAssertEqual(VoiceHotkey.standard.symbols, "⌃⌥Space")
        let custom = VoiceHotkey(keyCode: 0, command: true, option: false, control: false, shift: true)
        try custom.save(to: directory)
        XCTAssertEqual(VoiceHotkey.load(from: directory), custom)
        XCTAssertEqual(custom.symbols, "⇧⌘A")
        try? FileManager.default.removeItem(at: directory)
    }
}
