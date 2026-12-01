public enum Language: String, Sendable, CaseIterable, Codable {
    case english = "en"
    case russian = "ru"
    case hebrew = "he"

    /// Hebrew lays out right to left. English and Russian do not.
    public var isRightToLeft: Bool {
        self == .hebrew
    }
}
