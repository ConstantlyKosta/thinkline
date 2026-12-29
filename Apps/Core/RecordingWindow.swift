import AppKit
import SwiftUI

/// Small window shown while a voice note is recording.
struct RecordingView: View {
    var onStop: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "voice.recording"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Text(String(localized: "voice.recording.detail"))
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button(String(localized: "voice.stop"), action: onStop)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityLabel(String(localized: "voice.stop.accessibility"))
                    .accessibilityIdentifier("voice.stop")
            }
        }
        .padding(20)
        .frame(width: 360)
    }
}

@MainActor
enum RecordingWindowFactory {
    static func make(onStop: @escaping () -> Void) -> NSWindow {
        let hosting = NSHostingView(rootView: RecordingView(onStop: onStop))
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 140),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = String(localized: "voice.recording")
        window.contentView = hosting
        window.setContentSize(NSSize(width: 400, height: 140))
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.moveToActiveSpace]
        window.center()
        return window
    }
}
