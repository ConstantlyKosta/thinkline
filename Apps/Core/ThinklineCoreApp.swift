import SwiftUI
import TLDesign

@main
struct ThinklineCoreApp: App {
    var body: some Scene {
        MenuBarExtra {
            CoreMenu()
        } label: {
            Label("app.name", systemImage: "brain.head.profile")
        }

        Window(String(localized: "app.name"), id: "main") {
            PlaceholderScreen(
                title: String(localized: "app.name"),
                message: String(localized: "placeholder.body")
            )
        }
        .defaultSize(width: 720, height: 480)
    }
}

private struct CoreMenu: View {
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button("menu.openWindow") {
            openWindow(id: "main")
        }
    }
}
