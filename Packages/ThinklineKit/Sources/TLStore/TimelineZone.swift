import Foundation

/// Where a task sits against its due date. Computed, not stored.
/// An expired task stays expired until it is completed. Completion clears the zone.
public enum TimelineZone: String, Codable, Sendable, Equatable {
    case expired
    case fire
    case current
    case later

    /// `nil` when the task is already complete. A task with no due date is `later`.
    /// Fire and current are measured from the start-by time, which is the due date
    /// minus the expected duration, so a longer task enters them earlier.
    public static func classify(
        dueAt: Date?,
        expectedDuration: TimeInterval?,
        isComplete: Bool,
        now: Date,
        thresholds: TimelineThresholds = .standard
    ) -> TimelineZone? {
        guard !isComplete else {
            return nil
        }
        guard let dueAt else {
            return .later
        }
        if now > dueAt {
            return .expired
        }
        let duration = max(expectedDuration ?? 0, 0)
        let startBy = dueAt.addingTimeInterval(-duration)
        let currentFactor = max(thresholds.currentLeadFactor, 0)
        let fireFactor = max(thresholds.fireLeadFactor, 0)
        let fireLead = max(max(thresholds.minimumFireLead, 0), duration * fireFactor)
        var currentLead = max(max(thresholds.minimumCurrentLead, 0), duration * currentFactor)
        if currentLead < fireLead {
            currentLead = fireLead
        }
        if now >= startBy.addingTimeInterval(-fireLead) {
            return .fire
        }
        if now >= startBy.addingTimeInterval(-currentLead) {
            return .current
        }
        return .later
    }
}

/// How early a task becomes current or fire, relative to its start-by time.
public struct TimelineThresholds: Equatable, Sendable {
    /// Expected durations before the start-by time when the task becomes current.
    public var currentLeadFactor: Double
    /// Expected durations before the start-by time when the task becomes fire.
    /// Zero means fire begins at the start-by time.
    public var fireLeadFactor: Double
    /// The current window is at least this long, even for a short task.
    public var minimumCurrentLead: TimeInterval
    /// The fire window starts at least this long before the start-by time.
    public var minimumFireLead: TimeInterval

    public init(
        currentLeadFactor: Double,
        fireLeadFactor: Double,
        minimumCurrentLead: TimeInterval,
        minimumFireLead: TimeInterval
    ) {
        self.currentLeadFactor = currentLeadFactor
        self.fireLeadFactor = fireLeadFactor
        self.minimumCurrentLead = minimumCurrentLead
        self.minimumFireLead = minimumFireLead
    }

    /// Current begins one expected duration before start-by, and at least one hour before.
    /// Fire begins at start-by (`due - expected duration`).
    public static let standard = TimelineThresholds(
        currentLeadFactor: 1,
        fireLeadFactor: 0,
        minimumCurrentLead: 3_600,
        minimumFireLead: 0
    )
}
