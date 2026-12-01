/// How carefully a record has to be treated when a cloud AI is available.
///
/// Private entries, health data, and People data never leave the Mac.
public enum DataSensitivity: String, Sendable, CaseIterable, Codable {
    case ordinary
    case `private`
    case health
    case people

    public var staysOnThisMac: Bool {
        switch self {
        case .ordinary:
            return false
        case .private, .health, .people:
            return true
        }
    }
}
