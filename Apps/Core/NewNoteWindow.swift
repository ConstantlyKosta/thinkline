import SwiftUI

struct NewNoteView: View {
    @State private var text = ""
    @FocusState private var fieldFocused: Bool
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
        .onAppear {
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
