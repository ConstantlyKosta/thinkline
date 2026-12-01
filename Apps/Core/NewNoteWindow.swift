import SwiftUI

struct NewNoteView: View {
    @State private var text = ""
    var onSave: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(localized: "note.title"))
                .font(.headline)
            TextField(String(localized: "note.placeholder"), text: $text)
                .onSubmit(save)
            HStack {
                Spacer()
                Button(String(localized: "note.save"), action: save)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return
        }
        onSave(trimmed)
    }
}
