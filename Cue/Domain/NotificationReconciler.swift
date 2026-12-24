import Foundation

/// A Cue notification the system currently holds. `notification` is nil when
/// the system request could not be read back as one of Cue's (it is then obsolete).
public struct ScheduledNotification: Equatable, Sendable {
    public var id: String
    public var notification: CueNotification?

    public init(id: String, notification: CueNotification?) {
        self.id = id
        self.notification = notification
    }
}

/// The phone's notification system, seen through the only operations reconciling needs.
/// Implementations list and change Cue's own notifications only.
@MainActor public protocol NotificationScheduler: AnyObject {
    func pending() async throws -> [ScheduledNotification]
    func cancel(id: String) async throws
    func schedule(_ notification: CueNotification) async throws
}

public enum NotificationReconciliationError: Error, Equatable, LocalizedError {
    case duplicateIdentity(String)
    case cleanupIncomplete
    case verificationFailed

    public var errorDescription: String? {
        switch self {
        case .duplicateIdentity(let id): "Two different notifications asked for the same identity (\(id))."
        case .cleanupIncomplete: "Old notifications could not be removed, so no new ones were added."
        case .verificationFailed: "The phone's notification list did not match what Cue asked for."
        }
    }
}

/// Makes the phone's pending notifications match the desired set.
/// Ported from Daybreak's `AlertReconciler`:
/// desired set → cancel obsolete → verify removal → schedule missing → verify.
/// All refreshes go through one FIFO gate, so concurrent refreshes never race,
/// and a refresh arriving mid-flight is queued, never dropped.
@MainActor public final class NotificationReconciler {
    private let scheduler: any NotificationScheduler
    private var busy = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    public init(scheduler: any NotificationScheduler) { self.scheduler = scheduler }

    @discardableResult
    public func reconcile(_ desired: [CueNotification], clock: any CueClock) async throws -> [ScheduledNotification] {
        await acquire()
        defer { release() }
        var byID: [String: CueNotification] = [:]
        // Past notifications are never (re)created.
        for item in desired where item.date > clock.now() {
            if let previous = byID[item.id], previous != item {
                throw NotificationReconciliationError.duplicateIdentity(item.id)
            }
            byID[item.id] = item
        }
        let targets = byID.values.sorted { ($0.date, $0.id) < ($1.date, $1.id) }
        let existing = try await scheduler.pending()
        let obsolete = existing.filter { installed in !targets.contains { $0 == installed.notification } }
        for item in obsolete { try await scheduler.cancel(id: item.id) }
        // A cancel request is not proof of removal. Verify before adding replacements.
        let afterRemoval = try await scheduler.pending()
        guard !afterRemoval.contains(where: { item in obsolete.contains { $0.id == item.id } }) else {
            throw NotificationReconciliationError.cleanupIncomplete
        }
        for target in targets where target.date > clock.now() {
            if !afterRemoval.contains(where: { $0.notification == target }) {
                try await scheduler.schedule(target)
            }
        }
        let effective = try await scheduler.pending()
        // A notification can fire while this runs; an expired one is neither
        // recreated nor reported as a failure.
        for target in targets where target.date > clock.now() {
            guard effective.contains(where: { $0.notification == target }) else {
                throw NotificationReconciliationError.verificationFailed
            }
        }
        return effective
    }

    private func acquire() async {
        if busy {
            await withCheckedContinuation { waiters.append($0) }
        } else {
            busy = true
        }
    }

    private func release() {
        if waiters.isEmpty {
            busy = false
        } else {
            waiters.removeFirst().resume()
        }
    }
}
