import SwiftUI
import TLDesign
import TLIPC
import TLStore

@main
struct LineApp: App {
    var body: some Scene {
        WindowGroup {
            LineRoot()
        }
        .defaultSize(width: 720, height: 480)
    }
}

private struct LineRoot: View {
    @State private var message = String(localized: "sample.waiting")

    var body: some View {
        PlaceholderScreen(
            title: String(localized: "app.name"),
            message: message
        )
        .task {
            let directory = ThinklinePaths.dataDirectory()
            let text = await Task.detached {
                try? CoreSocketClient.readSample(in: directory).text
            }.value
            message = text ?? String(localized: "sample.unavailable")
        }
    }
}
