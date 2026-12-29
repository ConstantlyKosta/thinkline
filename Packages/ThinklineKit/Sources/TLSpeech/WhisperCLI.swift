import Foundation
import TLModel

public enum WhisperCLIError: Error, Equatable {
    case failed(Int32)
    case empty
}

/// Runs whisper.cpp. Tests parse its text without launching it when the tool is absent.
public struct WhisperCLI: SpeechTranscribing, Sendable {
    public var executable: URL
    public var modelFile: @Sendable (String) -> URL?

    public init(executable: URL, modelFile: @escaping @Sendable (String) -> URL?) {
        self.executable = executable
        self.modelFile = modelFile
    }

    public func detectLanguage(audio: URL, modelID: String) async throws -> Language? {
        guard let model = modelFile(modelID) else {
            throw SpeechEngineError.unavailable
        }
        let run = try launch(audio: audio, model: model, language: nil, detectOnly: true)
        return WhisperTranscript.detectedLanguage(in: run.stdout + "\n" + run.stderr)
    }

    public func transcribe(audio: URL, language: Language?, modelID: String?) async throws -> String {
        guard let modelID, let model = modelFile(modelID) else {
            throw SpeechEngineError.unavailable
        }
        let run = try launch(audio: audio, model: model, language: language, detectOnly: false)
        let text = WhisperTranscript.text(fileText: run.fileText, log: run.stdout + "\n" + run.stderr)
        guard !text.isEmpty else {
            throw WhisperCLIError.empty
        }
        return text
    }

    private func launch(audio: URL, model: URL, language: Language?, detectOnly: Bool) throws -> Run {
        let stem = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-whisper-\(UUID().uuidString)")
        let arguments = WhisperTranscript.arguments(
            audio: audio,
            model: model,
            outputStem: stem,
            language: language,
            detectOnly: detectOnly
        )
        let process = Process()
        process.executableURL = executable
        process.arguments = arguments
        let output = Pipe()
        let errors = Pipe()
        process.standardOutput = output
        process.standardError = errors
        let pipes = PipeCapture()
        pipes.collect(output: output, errors: errors)
        try process.run()
        process.waitUntilExit()
        pipes.wait()
        let fileText = (try? String(contentsOf: stem.appendingPathExtension("txt"), encoding: .utf8)) ?? ""
        try? FileManager.default.removeItem(at: stem.appendingPathExtension("txt"))
        guard process.terminationStatus == 0 else {
            throw WhisperCLIError.failed(process.terminationStatus)
        }
        return Run(
            stdout: String(data: pipes.stdout, encoding: .utf8) ?? "",
            stderr: String(data: pipes.stderr, encoding: .utf8) ?? "",
            fileText: fileText
        )
    }

    private struct Run {
        var stdout: String
        var stderr: String
        var fileText: String
    }
}

/// Reads both pipes at once so a long whisper.cpp log cannot fill one and stall the other.
private final class PipeCapture: @unchecked Sendable {
    private(set) var stdout = Data()
    private(set) var stderr = Data()
    private let group = DispatchGroup()

    func collect(output: Pipe, errors: Pipe) {
        group.enter()
        DispatchQueue.global().async {
            self.stdout = output.fileHandleForReading.readDataToEndOfFile()
            self.group.leave()
        }
        group.enter()
        DispatchQueue.global().async {
            self.stderr = errors.fileHandleForReading.readDataToEndOfFile()
            self.group.leave()
        }
    }

    func wait() {
        group.wait()
    }
}
