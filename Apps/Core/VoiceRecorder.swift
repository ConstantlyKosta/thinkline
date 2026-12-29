import AVFoundation
import Foundation
import TLCapture

enum VoiceRecorderError: Error {
    case noInput
}

/// Records 16 kHz mono 16-bit PCM from the default microphone.
final class VoiceRecorder: AudioCapturing, @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let lock = NSLock()
    private var pcm = Data()
    private var converter: AVAudioConverter?
    private var targetFormat: AVAudioFormat?
    private(set) var isRecording = false

    func start() throws {
        let input = engine.inputNode
        let inputFormat = input.outputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw VoiceRecorderError.noInput
        }
        guard let target = AVAudioFormat(
            commonFormat: .pcmFormatInt16,
            sampleRate: Double(WavAudio.sampleRate),
            channels: AVAudioChannelCount(WavAudio.channelCount),
            interleaved: true
        ), let converter = AVAudioConverter(from: inputFormat, to: target) else {
            throw VoiceRecorderError.noInput
        }
        self.converter = converter
        targetFormat = target
        lock.lock()
        pcm.removeAll(keepingCapacity: true)
        lock.unlock()
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 4096, format: inputFormat) { [weak self] buffer, _ in
            self?.append(buffer)
        }
        engine.prepare()
        try engine.start()
        isRecording = true
    }

    func stop() -> Data {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        isRecording = false
        lock.lock()
        let recorded = pcm
        pcm.removeAll(keepingCapacity: false)
        lock.unlock()
        return recorded
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard let converter, let target = targetFormat else { return }
        let ratio = target.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 32
        guard let converted = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: max(capacity, 1)) else {
            return
        }
        var consumed = false
        var error: NSError?
        converter.convert(to: converted, error: &error) { _, status in
            if consumed {
                status.pointee = .noDataNow
                return nil
            }
            consumed = true
            status.pointee = .haveData
            return buffer
        }
        guard error == nil, let channel = converted.int16ChannelData else {
            return
        }
        let frames = Int(converted.frameLength)
        guard frames > 0 else {
            return
        }
        let bytes = Data(bytes: channel[0], count: frames * MemoryLayout<Int16>.size)
        lock.lock()
        pcm.append(bytes)
        lock.unlock()
    }
}
