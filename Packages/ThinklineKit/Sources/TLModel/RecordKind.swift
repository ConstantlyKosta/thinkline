/// The records in the shared database. Fields are filled in by a later ticket.
public enum RecordKind: String, Sendable, CaseIterable, Codable {
    case entry
    case embedding
    case task
    case timeLog
    case project
    case person
    case link
    case metric
    case suggestion
    case aiJob
}
