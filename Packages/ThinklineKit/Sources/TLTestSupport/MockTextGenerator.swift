import TLAI

public struct MockTextGenerator: TextGenerator {
    public var reply: String

    public init(reply: String) {
        self.reply = reply
    }

    public func generate(prompt: String) -> String {
        reply
    }
}
