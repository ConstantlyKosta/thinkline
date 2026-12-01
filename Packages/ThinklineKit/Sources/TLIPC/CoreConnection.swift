import Foundation

/// Keeps a subscription to Core, and opens it again after Core quits or starts.
public final class CoreConnection: @unchecked Sendable {
    public enum Phase: Equatable, Sendable {
        case connecting
        case live
        case coreNotRunning
    }

    private let directory: URL
    private let retryInterval: TimeInterval
    private let queue = DispatchQueue(label: "app.thinkline.core.connection")
    private let lock = NSLock()
    private var stopped = true
    private var session: IPCSession?
    private var phase: Phase = .connecting

    public init(directory: URL, retryInterval: TimeInterval = 0.4) {
        self.directory = directory
        self.retryInterval = retryInterval
    }

    public func start(
        onPhase: @escaping @Sendable (Phase) -> Void,
        onEntries: @escaping @Sendable ([IPCEntrySummary]) -> Void
    ) {
        lock.lock()
        let alreadyRunning = !stopped
        stopped = false
        lock.unlock()
        if alreadyRunning {
            return
        }
        queue.async { [weak self] in
            self?.run(onPhase: onPhase, onEntries: onEntries)
        }
    }

    public func stop() {
        lock.lock()
        stopped = true
        let current = session
        session = nil
        lock.unlock()
        current?.close()
    }

    private func run(
        onPhase: @escaping @Sendable (Phase) -> Void,
        onEntries: @escaping @Sendable ([IPCEntrySummary]) -> Void
    ) {
        setPhase(.connecting, onPhase: onPhase)
        while !isStopped {
            do {
                let opened = try CoreSocketClient.subscribe(in: directory)
                lock.lock()
                if stopped {
                    lock.unlock()
                    opened.close()
                    return
                }
                session = opened
                lock.unlock()
                var entries = opened.entries
                setPhase(.live, onPhase: onPhase)
                onEntries(entries)
                while !isStopped {
                    let event = try opened.receive()
                    guard let entry = event.change.entry else {
                        continue
                    }
                    entries.removeAll { $0.id == entry.id }
                    entries.append(entry)
                    entries.sort { $0.occurredAt > $1.occurredAt }
                    onEntries(entries)
                }
            } catch {
                lock.lock()
                let failed = session
                session = nil
                lock.unlock()
                failed?.close()
                if isStopped {
                    return
                }
                setPhase(.coreNotRunning, onPhase: onPhase)
                sleepUntilRetry()
            }
        }
    }

    private func setPhase(_ next: Phase, onPhase: (Phase) -> Void) {
        lock.lock()
        let changed = phase != next
        phase = next
        lock.unlock()
        if changed {
            onPhase(next)
        }
    }

    private var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    private func sleepUntilRetry() {
        let slice = 0.05
        var waited: TimeInterval = 0
        while waited < retryInterval, !isStopped {
            Thread.sleep(forTimeInterval: slice)
            waited += slice
        }
    }
}
