import Foundation
import TLIPC
import TLModel
import TLStore

/// Turns socket requests into database writes. Core is the only caller.
struct CoreCommands: Sendable {
    let store: ThinklineStore
    let directory: URL

    func handle(_ request: IPCRequest) -> IPCResponse {
        do {
            switch request.operation {
            case .readSample:
                let record = try SampleRecordStore.load(from: directory)
                return IPCResponse(id: request.id, ok: true, record: record)
            case .writeSample:
                return IPCResponse(id: request.id, ok: false, error: "readersCannotWrite")
            case .subscribe, .listEntries:
                let entries = try store.recentEntries().map(summary)
                return IPCResponse(id: request.id, ok: true, entries: entries)
            case .createEntry:
                guard let text = trimmed(request.text) else {
                    return invalid(request)
                }
                let change = try createNote(text, language: language(from: request.language))
                return IPCResponse(id: request.id, ok: true, change: change)
            case .updateEntry:
                return try updateEntry(request)
            case .createTask:
                return try createTask(request)
            case .updateTask:
                return try updateTask(request)
            case .completeTask:
                return try completeTask(request)
            }
        } catch let error as StoreError {
            return IPCResponse(id: request.id, ok: false, error: String(describing: error))
        } catch {
            return IPCResponse(id: request.id, ok: false, error: "failed")
        }
    }

    func createNote(_ text: String, language: Language) throws -> IPCChange {
        let now = Date()
        let id = UUID().uuidString
        let entry = StoredEntry(
            id: id,
            occurredAt: now,
            kind: .text,
            language: language,
            transcript: text,
            summary: text,
            createdAt: now,
            updatedAt: now
        )
        try store.writeEntry(entry)
        return IPCChange(
            kind: "entry",
            action: "created",
            id: id,
            entry: IPCEntrySummary(id: id, text: text, occurredAt: now)
        )
    }

    func createVoiceNote(transcript: String, language: Language, audioRelativePath: String) throws -> IPCChange {
        let now = Date()
        let id = UUID().uuidString
        let entry = StoredEntry(
            id: id,
            occurredAt: now,
            kind: .voice,
            language: language,
            audioPath: audioRelativePath,
            transcript: transcript,
            summary: transcript,
            createdAt: now,
            updatedAt: now
        )
        try store.writeEntry(entry)
        return IPCChange(
            kind: "entry",
            action: "created",
            id: id,
            entry: IPCEntrySummary(id: id, text: transcript, occurredAt: now)
        )
    }

    func updateTranscript(id: String, text: String, language: Language) throws -> IPCChange {
        guard var entry = try store.entry(id: RecordID(id)) else {
            throw StoreError.invalidTask
        }
        entry.transcript = text
        entry.summary = text
        entry.language = language
        entry.updatedAt = Date()
        try store.writeEntry(entry)
        return IPCChange(
            kind: "entry",
            action: "updated",
            id: id,
            entry: IPCEntrySummary(id: entry.id, text: text, occurredAt: entry.occurredAt)
        )
    }

    private func updateEntry(_ request: IPCRequest) throws -> IPCResponse {
        guard let id = request.recordID, let text = trimmed(request.text) else {
            return invalid(request)
        }
        guard var entry = try store.entry(id: RecordID(id)) else {
            return unknown(request)
        }
        entry.transcript = text
        entry.summary = text
        entry.updatedAt = Date()
        try store.writeEntry(entry)
        let summary = IPCEntrySummary(id: entry.id, text: text, occurredAt: entry.occurredAt)
        return IPCResponse(
            id: request.id,
            ok: true,
            change: IPCChange(kind: "entry", action: "updated", id: id, entry: summary)
        )
    }

    private func createTask(_ request: IPCRequest) throws -> IPCResponse {
        guard let title = trimmed(request.text) else {
            return invalid(request)
        }
        let id = UUID().uuidString
        try store.saveTask(StoredTask(id: RecordID(id), title: title))
        let task = IPCTaskSummary(id: id, title: title, status: TaskStatus.open.rawValue)
        return IPCResponse(
            id: request.id,
            ok: true,
            change: IPCChange(kind: "task", action: "created", id: id, task: task)
        )
    }

    private func updateTask(_ request: IPCRequest) throws -> IPCResponse {
        guard let id = request.recordID, let title = trimmed(request.text) else {
            return invalid(request)
        }
        guard var task = try store.task(id: RecordID(id)) else {
            return unknown(request)
        }
        task.title = title
        try store.saveTask(task)
        let summary = IPCTaskSummary(id: id, title: title, status: task.status.rawValue)
        return IPCResponse(
            id: request.id,
            ok: true,
            change: IPCChange(kind: "task", action: "updated", id: id, task: summary)
        )
    }

    private func completeTask(_ request: IPCRequest) throws -> IPCResponse {
        guard let id = request.recordID else {
            return invalid(request)
        }
        _ = try store.completeTask(id: RecordID(id))
        guard let task = try store.task(id: RecordID(id)) else {
            return unknown(request)
        }
        let summary = IPCTaskSummary(id: id, title: task.title, status: task.status.rawValue)
        return IPCResponse(
            id: request.id,
            ok: true,
            change: IPCChange(kind: "task", action: "completed", id: id, task: summary)
        )
    }

    private func summary(_ entry: StoredEntry) -> IPCEntrySummary {
        IPCEntrySummary(id: entry.id, text: entry.transcript, occurredAt: entry.occurredAt)
    }

    func interfaceLanguage() -> Language {
        language(from: nil)
    }

    private func language(from code: String?) -> Language {
        switch code ?? Locale.current.language.languageCode?.identifier {
        case "ru":
            return .russian
        case "he":
            return .hebrew
        default:
            return .english
        }
    }

    private func trimmed(_ text: String?) -> String? {
        let value = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }

    private func invalid(_ request: IPCRequest) -> IPCResponse {
        IPCResponse(id: request.id, ok: false, error: "invalid")
    }

    private func unknown(_ request: IPCRequest) -> IPCResponse {
        IPCResponse(id: request.id, ok: false, error: "unknown")
    }
}
