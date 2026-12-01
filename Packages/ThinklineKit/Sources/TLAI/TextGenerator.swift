/// A text model. Features call this, not a vendor SDK.
public protocol TextGenerator: Sendable {
    func generate(prompt: String) -> String
}
