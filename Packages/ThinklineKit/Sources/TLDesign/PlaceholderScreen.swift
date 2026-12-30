#if canImport(SwiftUI)
import SwiftUI

public struct PlaceholderScreen: View {
    public var title: String
    public var message: String
    /// VoiceOver and UI tests use this to find the status sentence.
    public var statusIdentifier: String?

    public init(title: String, message: String, statusIdentifier: String? = nil) {
        self.title = title
        self.message = message
        self.statusIdentifier = statusIdentifier
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title)
                .font(.largeTitle)
            Text(message)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(24)
        .frame(minWidth: 480, minHeight: 320)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message)
        .modifier(StatusIdentifier(identifier: statusIdentifier))
    }
}

private struct StatusIdentifier: ViewModifier {
    var identifier: String?

    func body(content: Content) -> some View {
        if let identifier {
            content.accessibilityIdentifier(identifier)
        } else {
            content
        }
    }
}
#endif
