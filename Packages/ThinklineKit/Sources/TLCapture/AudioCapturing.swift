import Foundation

/// Microphone capture. Tests use a fake that returns canned PCM.
public protocol AudioCapturing: AnyObject {
    var isRecording: Bool { get }
    func start() throws
    /// Stops and returns 16 kHz mono 16-bit PCM.
    func stop() -> Data
}

/// In-memory recorder for tests. `start` does not touch a microphone.
public final class FakeAudioCapture: AudioCapturing, @unchecked Sendable {
    public private(set) var isRecording = false
    public var pcm: Data
    public var startError: Error?

    public init(pcm: Data = Data()) {
        self.pcm = pcm
    }

    public func start() throws {
        if let startError {
            throw startError
        }
        isRecording = true
    }

    public func stop() -> Data {
        isRecording = false
        return pcm
    }
}
