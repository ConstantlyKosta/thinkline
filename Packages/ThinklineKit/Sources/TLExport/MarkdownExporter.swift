import TLModel

public enum MarkdownExporter {
    public static func entry(id: RecordID, language: Language, title: String, body: String) -> String {
        """
        ---
        id: \(id.rawValue)
        language: \(language.rawValue)
        ---

        # \(title)

        \(body)
        """
    }
}
