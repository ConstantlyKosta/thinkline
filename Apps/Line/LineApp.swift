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
    @State private var connection = CoreConnection(directory: ThinklinePaths.dataDirectory())
    @State private var phase = CoreConnection.Phase.connecting
    @State private var entries: [IPCEntrySummary] = []

    var body: some View {
        Group {
            if phase == .live, !entries.isEmpty {
                List(entries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(entry.occurredAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(entry.text)
                    .accessibilityValue(
                        entry.occurredAt.formatted(date: .abbreviated, time: .shortened)
                    )
                    .accessibilityIdentifier("line.note")
                }
                .accessibilityLabel(String(localized: "line.notes"))
                .accessibilityIdentifier("line.notes")
            } else if phase == .live {
                PlaceholderScreen(
                    title: String(localized: "app.name"),
                    message: String(localized: "line.empty"),
                    statusIdentifier: "line.status"
                )
            } else {
                PlaceholderScreen(
                    title: String(localized: "app.name"),
                    message: String(localized: "sample.unavailable"),
                    statusIdentifier: "line.status"
                )
            }
        }
        .frame(minWidth: 480, minHeight: 320)
        .task {
            connection.start { next in
                Task { @MainActor in
                    phase = next
                }
            } onEntries: { next in
                Task { @MainActor in
                    entries = next
                }
            }
        }
    }
}
