import Foundation

/// 16 kHz mono 16-bit PCM, the format Core records a voice note in.
public enum WavAudio {
    public static let sampleRate = 16_000
    public static let channelCount = 1

    public static func encode(samples: [Int16]) -> Data {
        var pcm = Data(capacity: samples.count * 2)
        for sample in samples {
            var little = sample.littleEndian
            withUnsafeBytes(of: &little) { pcm.append(contentsOf: $0) }
        }
        return encode(pcm: pcm)
    }

    public static func encode(pcm: Data) -> Data {
        header(dataByteCount: pcm.count) + pcm
    }

    public static func sampleRate(of wav: Data) -> Int? {
        guard wav.count >= 28, isWav(wav) else { return nil }
        return Int(integer(wav, at: 24, bytes: 4))
    }

    public static func channelCount(of wav: Data) -> Int? {
        guard wav.count >= 24, isWav(wav) else { return nil }
        return Int(integer(wav, at: 22, bytes: 2))
    }

    private static func isWav(_ wav: Data) -> Bool {
        wav.prefix(4) == Data("RIFF".utf8) && wav.dropFirst(8).prefix(4) == Data("WAVE".utf8)
    }

    private static func header(dataByteCount: Int) -> Data {
        var data = Data()
        data.append(contentsOf: "RIFF".utf8)
        append(&data, UInt32(36 + dataByteCount))
        data.append(contentsOf: "WAVE".utf8)
        data.append(contentsOf: "fmt ".utf8)
        append(&data, UInt32(16))
        append(&data, UInt16(1))
        append(&data, UInt16(channelCount))
        append(&data, UInt32(sampleRate))
        append(&data, UInt32(sampleRate * channelCount * 2))
        append(&data, UInt16(channelCount * 2))
        append(&data, UInt16(16))
        data.append(contentsOf: "data".utf8)
        append(&data, UInt32(dataByteCount))
        return data
    }

    private static func append(_ data: inout Data, _ value: UInt32) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func append(_ data: inout Data, _ value: UInt16) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func integer(_ data: Data, at offset: Int, bytes: Int) -> UInt32 {
        var value: UInt32 = 0
        for index in 0..<bytes {
            value |= UInt32(data[offset + index]) << (8 * index)
        }
        return value
    }
}
