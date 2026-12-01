import TLModel

public enum LayoutPolicy {
    // TODO: Hebrew is still left-aligned on screen. The words switch to Hebrew,
    // but the window does not mirror. Deferred 2026-12-01. See docs/DECISIONS.md.
    /// Screens use leading and trailing edges so a later right-to-left pass can mirror them.
    public static let usesLeadingAndTrailing = true

    public static func isMirrored(_ language: Language) -> Bool {
        language.isRightToLeft
    }
}
