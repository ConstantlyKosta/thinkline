import Foundation

/// The global shortcut that starts and stops a voice note. Stored as JSON in the shared folder.
public struct VoiceHotkey: Codable, Equatable, Sendable {
    public var keyCode: UInt16
    public var command: Bool
    public var option: Bool
    public var control: Bool
    public var shift: Bool

    /// Control-Option-Space. The key code is the macOS virtual key for Space.
    public static let standard = VoiceHotkey(
        keyCode: 49,
        command: false,
        option: true,
        control: true,
        shift: false
    )

    public static let fileName = "voice-hotkey.json"

    public init(keyCode: UInt16, command: Bool, option: Bool, control: Bool, shift: Bool) {
        self.keyCode = keyCode
        self.command = command
        self.option = option
        self.control = control
        self.shift = shift
    }

    public static func load(from directory: URL) -> VoiceHotkey {
        let url = directory.appendingPathComponent(fileName)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(VoiceHotkey.self, from: data),
              decoded.command || decoded.option || decoded.control || decoded.shift
        else {
            return standard
        }
        return decoded
    }

    public func save(to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(self)
        try data.write(to: directory.appendingPathComponent(Self.fileName), options: .atomic)
    }

    /// Menu text such as ⌃⌥Space. A shortcut with no modifier is not shown as a hotkey.
    public var symbols: String {
        var text = ""
        if control { text += "⌃" }
        if option { text += "⌥" }
        if shift { text += "⇧" }
        if command { text += "⌘" }
        text += Self.keyName(keyCode)
        return text
    }

    public static func keyName(_ keyCode: UInt16) -> String {
        names[keyCode] ?? "#\(keyCode)"
    }

    private static let names: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T",
        18: "1", 19: "2", 20: "3", 21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7",
        27: "-", 28: "8", 29: "0", 30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
        37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\", 43: ",", 44: "/", 45: "N",
        46: "M", 47: ".", 49: "Space", 36: "Return", 48: "Tab",
    ]
}
