import TLModel

public enum LayoutPolicy {
    /// Every screen uses leading and trailing, so Hebrew mirrors without a special case in each view.
    public static let usesLeadingAndTrailing = true

    public static func isMirrored(_ language: Language) -> Bool {
        language.isRightToLeft
    }
}
