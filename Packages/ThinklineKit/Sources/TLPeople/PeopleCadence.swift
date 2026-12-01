import Foundation
import TLModel

public struct PersonContact: Equatable, Sendable {
    public var id: RecordID
    public var lastContactAt: Date
    public var cadenceDays: Int

    public init(id: RecordID, lastContactAt: Date, cadenceDays: Int) {
        self.id = id
        self.lastContactAt = lastContactAt
        self.cadenceDays = cadenceDays
    }
}

public enum PeopleCadence {
    /// True when more than `cadenceDays` have passed since the last contact.
    /// A cadence of zero or less means "do not nudge."
    public static func isOverdue(_ person: PersonContact, now: Date) -> Bool {
        guard person.cadenceDays > 0 else {
            return false
        }
        let limit = TimeInterval(person.cadenceDays) * 24 * 60 * 60
        return now.timeIntervalSince(person.lastContactAt) > limit
    }
}
