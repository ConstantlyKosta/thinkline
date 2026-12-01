import SwiftUI
import TLDesign

@main
struct FocusApp: App {
    var body: some Scene {
        WindowGroup {
            PlaceholderScreen(
                title: String(localized: "app.name"),
                message: String(localized: "placeholder.body")
            )
        }
        .defaultSize(width: 720, height: 480)
    }
}
