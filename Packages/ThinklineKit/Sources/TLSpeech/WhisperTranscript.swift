import Foundation
import TLModel

/// Reads whisper.cpp text output. Tests cover this without launching the tool.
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

    public static func arguments(
        audio: URL,
        model: URL,
        outputStem: URL,
        language: Language?,
        detectOnly: Bool
    ) -> [String] {
        var arguments = [
            "-m", model.path,
            "-f", audio.path,
            "-of", outputStem.path,
            "-otxt",
            "-nt",
            "-np",
            "-l", language?.rawValue ?? "auto",
        ]
        if detectOnly {
            arguments.append("-dl")
        }
        return arguments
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

/// Finds the whisper.cpp command-line tool.
public enum WhisperExecutable {
    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        extraPaths: [URL] = [],
        fileManager: FileManager = .default
    ) -> URL? {
        var candidates: [URL] = extraPaths
        if let raw = environment["THINKLINE_WHISPER_CLI"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
            !raw.isEmpty
        {
            let override = URL(fileURLWithPath: raw)
            return fileManager.isExecutableFile(atPath: override.path) ? override : nil
        }
        if let path = environment["PATH"] {
            for folder in path.split(separator: ":") {
                candidates.append(URL(fileURLWithPath: String(folder)).appendingPathComponent("whisper-cli"))
            }
        }
        candidates.append(URL(fileURLWithPath: "/opt/homebrew/bin/whisper-cli"))
        candidates.append(URL(fileURLWithPath: "/usr/local/bin/whisper-cli"))
        return candidates.first { fileManager.isExecutableFile(atPath: $0.path) }
    }
}
