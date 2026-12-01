import Foundation
import TLModel

public enum WhisperCLIError: Error, Equatable {
    case failed(Int32)
    case empty
}

/// Finds the whisper.cpp command-line tool. Core builds it with `Tools/build-whisper.sh`.
public enum WhisperExecutable {
    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        extraPaths: [URL] = []
    ) -> URL? {
        var candidates: [URL] = extraPaths
        if let raw = environment["THINKLINE_WHISPER_CLI"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty
        {
            candidates.insert(URL(fileURLWithPath: raw), at: 0)
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }
}

/// Runs whisper.cpp. The test parses its text without launching it when the tool or the models are absent.
public struct WhisperCLI: Sendable {
    public var executable: URL

    public init(executable: URL) {
        self.executable = executable
    }

    public func transcribe(audio: URL, model: URL, language: Language?) throws -> String {
        let run = try launch(audio: audio, model: model, language: language, detectOnly: false)
        let text = WhisperTranscript.text(fileText: run.fileText, log: run.stdout + "\n" + run.stderr)
        guard !text.isEmpty else {
            throw WhisperCLIError.empty
        }
        return text
    }

    public func detectLanguage(audio: URL, model: URL) throws -> Language? {
        let run = try launch(audio: audio, model: model, language: nil, detectOnly: true)
        return WhisperTranscript.detectedLanguage(in: run.stdout + "\n" + run.stderr)
    }

    private func launch(audio: URL, model: URL, language: Language?, detectOnly: Bool) throws -> Run {
        let stem = FileManager.default.temporaryDirectory
            .appendingPathComponent("tl-whisper-\(UUID().uuidString)")
        var arguments = [
            "-m", model.path,
            "-f", audio.path,
            "-of", stem.path,
            "-otxt",
            "-nt",
            "-np",
            "-l", language?.rawValue ?? "auto",
        ]
        if detectOnly {
            arguments.append("-dl")
        }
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
        let stdout = pipes.stdout
        let stderr = pipes.stderr
        let fileText = (try? String(contentsOf: stem.appendingPathExtension("txt"), encoding: .utf8)) ?? ""
        try? FileManager.default.removeItem(at: stem.appendingPathExtension("txt"))
        guard process.terminationStatus == 0 else {
            throw WhisperCLIError.failed(process.terminationStatus)
        }
        return Run(
            stdout: String(data: stdout, encoding: .utf8) ?? "",
            stderr: String(data: stderr, encoding: .utf8) ?? "",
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

public enum WhisperTranscript {
    public static func text(fileText: String, log: String) -> String {
        let raw = fileText.trimmingCharacters(in: .whitespacesAndNewlines)
        let source = raw.isEmpty ? log : raw
        return source
            .components(separatedBy: .newlines)
            .map(cleanLine)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public static func detectedLanguage(in log: String) -> Language? {
        let pattern = "auto-detected language:\\s*([A-Za-z]{2})"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let range = NSRange(log.startIndex..., in: log)
        guard let match = regex.firstMatch(in: log, range: range),
              let codeRange = Range(match.range(at: 1), in: log)
        else {
            return nil
        }
        return Language(rawValue: String(log[codeRange]).lowercased())
    }

    private static func cleanLine(_ line: String) -> String {
        var value = line.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("whisper_") || value.contains("system_info:") || value.contains("processing '") {
            return ""
        }
        if let bracket = value.range(of: #"^\[[^\]]*\]\s*"#, options: .regularExpression) {
            value.removeSubrange(bracket)
        }
        return value.trimmingCharacters(in: .whitespaces)
    }
}
