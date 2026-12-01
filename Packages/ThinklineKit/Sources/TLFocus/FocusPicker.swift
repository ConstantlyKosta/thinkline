import TLModel

public struct TaskSnapshot: Equatable, Sendable {
    public var id: RecordID
    public var title: String
    public var isOpen: Bool
    /// Higher numbers are more important.
    public var priority: Int

    public init(id: RecordID, title: String, isOpen: Bool, priority: Int) {
        self.id = id
        self.title = title
        self.isOpen = isOpen
        self.priority = priority
    }
}

public enum FocusPicker {
    /// The single task to focus on: the open task with the highest priority.
    /// If two share that priority, the one earlier in `tasks` wins.
    public static func currentTask(in tasks: [TaskSnapshot]) -> TaskSnapshot? {
        var chosen: TaskSnapshot?
        for task in tasks where task.isOpen {
            guard let current = chosen else {
                chosen = task
                continue
            }
            if task.priority > current.priority {
                chosen = task
            }
        }
        return chosen
    }
}
