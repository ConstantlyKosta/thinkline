import Foundation

public enum WavAudioError: Error, Equatable {
    case truncated
    case unsupportedFormat
}

/// 16 kHz mono 16-bit PCM. whisper.cpp reads this WAV layout.
public enum WavAudio {
    public static let sampleRate = 16_000
    public static let channelCount = 1
    public static let bitsPerSample = 16

    public static func encode(pcm: Data) -> Data {
        var data = Data()
        data.reserveCapacity(44 + pcm.count)
        data.append(contentsOf: Array("RIFF".utf8))
        appendUInt32(&data, UInt32(36 + pcm.count))
        data.append(contentsOf: Array("WAVE".utf8))
        data.append(contentsOf: Array("fmt ".utf8))
        appendUInt32(&data, 16)
        appendUInt16(&data, 1)
        appendUInt16(&data, UInt16(channelCount))
        appendUInt32(&data, UInt32(sampleRate))
        let byteRate = sampleRate * channelCount * bitsPerSample / 8
        appendUInt32(&data, UInt32(byteRate))
        appendUInt16(&data, UInt16(channelCount * bitsPerSample / 8))
        appendUInt16(&data, UInt16(bitsPerSample))
        data.append(contentsOf: Array("data".utf8))
        appendUInt32(&data, UInt32(pcm.count))
        data.append(pcm)
        return data
    }

    public static func pcm(from wav: Data) throws -> Data {
        guard wav.count >= 44 else {
            throw WavAudioError.truncated
        }
        guard String(bytes: wav[0..<4], encoding: .ascii) == "RIFF",
              String(bytes: wav[8..<12], encoding: .ascii) == "WAVE"
        else {
            throw WavAudioError.unsupportedFormat
        }
        var offset = 12
        var formatOK = false
        while offset + 8 <= wav.count {
            let chunkID = String(bytes: wav[offset..<(offset + 4)], encoding: .ascii) ?? ""
            let size = Int(readUInt32(wav, offset + 4))
            let start = offset + 8
            let end = start + size
            guard end <= wav.count else {
                throw WavAudioError.truncated
            }
            if chunkID == "fmt " {
                guard size >= 16 else {
                    throw WavAudioError.truncated
                }
                let audioFormat = readUInt16(wav, start)
                let channels = readUInt16(wav, start + 2)
                let rate = readUInt32(wav, start + 4)
                let bits = readUInt16(wav, start + 14)
                guard audioFormat == 1,
                      channels == UInt16(channelCount),
                      rate == UInt32(sampleRate),
                      bits == UInt16(bitsPerSample)
                else {
                    throw WavAudioError.unsupportedFormat
                }
                formatOK = true
            } else if chunkID == "data" {
                guard formatOK else {
                    throw WavAudioError.unsupportedFormat
                }
                return wav.subdata(in: start..<end)
            }
            offset = end + (size % 2)
        }
        throw WavAudioError.truncated
    }

    public static func durationSeconds(pcmByteCount: Int) -> Double {
        Double(pcmByteCount) / Double(sampleRate * channelCount * bitsPerSample / 8)
    }

    private static func appendUInt16(_ data: inout Data, _ value: UInt16) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func appendUInt32(_ data: inout Data, _ value: UInt32) {
        var little = value.littleEndian
        withUnsafeBytes(of: &little) { data.append(contentsOf: $0) }
    }

    private static func readUInt16(_ data: Data, _ offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }

    private static func readUInt32(_ data: Data, _ offset: Int) -> UInt32 {
        UInt32(data[offset])
            | (UInt32(data[offset + 1]) << 8)
            | (UInt32(data[offset + 2]) << 16)
            | (UInt32(data[offset + 3]) << 24)
    }
}
