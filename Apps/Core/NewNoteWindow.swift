import SwiftUI

/// Bumped after the note window is key. `@FocusState` set in `onAppear` is too early.
final class NoteFocusSignal: ObservableObject {
    @Published var token = 0
}

struct NewNoteView: View {
    @State private var text = ""
    @FocusState private var fieldFocused: Bool
    @ObservedObject var focus: NoteFocusSignal
    var onSave: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "note.title"))
                .font(.headline)
            TextField(String(localized: "note.placeholder"), text: $text)
                .focused($fieldFocused)
                .accessibilityIdentifier("note.text")
                .onSubmit(save)
            HStack {
                Spacer()
                Button(String(localized: "note.save"), action: save)
                    .keyboardShortcut(.defaultAction)
                    .accessibilityLabel(String(localized: "note.save.accessibility"))
                    .accessibilityIdentifier("note.save")
            }
        }
        .padding(20)
        .frame(width: 420)
        .onChange(of: focus.token) { _, _ in
            fieldFocused = true
        }
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        onSave(trimmed)
    }
}
