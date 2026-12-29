import Foundation

/// A global shortcut that starts and stops a voice note.
public struct VoiceHotkey: Codable, Equatable, Sendable {
    public var keyCode: UInt32
    public var control: Bool
    public var option: Bool
    public var shift: Bool
    public var command: Bool

    public init(keyCode: UInt32, control: Bool, option: Bool, shift: Bool, command: Bool) {
        self.keyCode = keyCode
        self.control = control
        self.option = option
        self.shift = shift
        self.command = command
    }

    /// Control-Option-Space. Space is key code 49 on a Mac keyboard.
    public static let standard = VoiceHotkey(
        keyCode: 49,
        control: true,
        option: true,
        shift: false,
        command: false
    )

    public var hasModifier: Bool {
        control || option || shift || command
    }

    public var displayName: String {
        var parts: [String] = []
        if control { parts.append("Control") }
        if option { parts.append("Option") }
        if shift { parts.append("Shift") }
        if command { parts.append("Command") }
        parts.append(keyName)
        return parts.joined(separator: "-")
    }

    public static let fileName = "voice-hotkey.json"

    public static func load(from directory: URL) -> VoiceHotkey {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url),
              let hotkey = try? JSONDecoder().decode(VoiceHotkey.self, from: data),
              hotkey.hasModifier
        else {
            return .standard
        }
        return hotkey
    }

    public func save(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: directory.appendingPathComponent(Self.fileName), options: .atomic)
    }

    private var keyName: String {
        switch keyCode {
        case 49:
            return "Space"
        case 36:
            return "Return"
        default:
            return "Key \(keyCode)"
        }
    }
}
