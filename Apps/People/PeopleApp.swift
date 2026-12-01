import SwiftUI
import TLDesign

@main
struct PeopleApp: App {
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
