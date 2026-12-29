import Foundation
import TLModel

/// Writes a voice note through the shared store. Core is the only caller that writes.
public enum VoiceNoteWriter {
    public static func begin(
        store: ThinklineStore,
        audioRelativePath: String,
        language: Language,
        placeholder: String,
        now: Date = Date(),
        id: String = UUID().uuidString
    ) throws -> StoredEntry {
        let entry = StoredEntry(
            id: id,
            occurredAt: now,
            kind: .voice,
            language: language,
            audioPath: audioRelativePath,
            transcript: placeholder,
            summary: placeholder,
            createdAt: now,
            updatedAt: now
        )
        try store.writeEntry(entry)
        return entry
    }

    public static func finish(
        store: ThinklineStore,
        id: String,
        transcript: String,
        language: Language,
        now: Date = Date()
    ) throws -> StoredEntry {
        guard var entry = try store.entry(id: RecordID(id)) else {
            throw VoiceNoteWriterError.unknownEntry
        }
        entry.transcript = transcript
        entry.summary = transcript
        entry.language = language
        entry.updatedAt = now
        try store.writeEntry(entry)
        return entry
    }
}

public enum VoiceNoteWriterError: Error, Equatable {
    case unknownEntry
}
