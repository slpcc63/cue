import CueDomain
import Foundation
import Testing

struct NotificationPlannerTests {
    private let now = T.at("2026-12-17 12:00")

    private func desired(_ shifts: [Shift], at time: Date? = nil) -> [CueNotification] {
        NotificationPlanner.desired(
            for: shifts.map { LeavePlan(shift: $0, settings: T.settings) }, now: time ?? now, text: T.text)
    }

    @Test func twoPerShiftAtGetReadyAndLeave() {
        let result = desired([T.shift("a")])
        #expect(result.map(\.kind) == [.getReady, .leave])
        #expect(result.map(\.title) == ["Start getting ready", "Leave now"])
        #expect(result[0].date == T.at("2026-12-18 06:05"))
        #expect(result[1].date == T.at("2026-12-18 06:50"))
        #expect(result.map(\.id) == ["cue.shift.a.get-ready", "cue.shift.a.leave"])
    }

    @Test func movedShiftKeepsIdentitiesWithNewTimes() {
        let before = desired([T.shift("a", start: "2026-12-18 07:00")])
        let after = desired([T.shift("a", start: "2026-12-18 08:00")])
        #expect(before.map(\.id) == after.map(\.id))
        for (old, new) in zip(before, after) { #expect(new.date.timeIntervalSince(old.date) == 3600) }
    }

    @Test func pastTimesAreNeverPlanned() {
        let result = desired([T.shift("a")], at: T.at("2026-12-18 06:30"))
        #expect(result.map(\.kind) == [.leave])
        #expect(desired([T.shift("a")], at: T.at("2026-12-18 06:50")).isEmpty)
    }

    @Test func deletedShiftHasNoNotifications() {
        #expect(desired([]).isEmpty)
    }

    @Test func keepsTheSoonestWithinTheSystemLimit() {
        let shifts = (0..<40).map { i in
            T.shift("s\(i)", start: "2026-12-18 07:00").with(
                start: T.at("2026-12-18 07:00").addingTimeInterval(Double(i) * 3600))
        }
        let result = desired(shifts)
        #expect(result.count == NotificationPlanner.systemLimit)
        #expect(result.first?.shiftID == "s0")
    }
}

extension Shift {
    fileprivate func with(start: Date) -> Shift {
        Shift(
            id: id, title: title, start: start, end: start.addingTimeInterval(3600), location: location,
            calendarName: calendarName)
    }
}

// MARK: - Reconciler (ported from Daybreak's AlertReconciliationTests)

@MainActor
private final class FakeScheduler: NotificationScheduler {
    var installed: [ScheduledNotification] = []
    var additions = 0
    var removals = 0
    var refuseRemoval = false
    var failAddition = false
    var suspendNextWrite = false
    var resumeWrite: CheckedContinuation<Void, Never>?

    func pending() async throws -> [ScheduledNotification] { installed }

    func cancel(id: String) async throws {
        removals += 1
        if !refuseRemoval { installed.removeAll { $0.id == id } }
    }

    func schedule(_ notification: CueNotification) async throws {
        if suspendNextWrite {
            suspendNextWrite = false
            await withCheckedContinuation { resumeWrite = $0 }
        }
        if failAddition { throw NotificationReconciliationError.verificationFailed }
        additions += 1
        installed.removeAll { $0.id == notification.id }
        installed.append(ScheduledNotification(id: notification.id, notification: notification))
    }
}

@MainActor
struct NotificationReconcilerTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private var clock: FixedClock { FixedClock(now) }

    private func note(_ shift: String = "a", _ kind: CueNotificationKind = .leave, in seconds: TimeInterval = 3600)
        -> CueNotification
    {
        CueNotification(shiftID: shift, kind: kind, title: "t", body: "b", date: now.addingTimeInterval(seconds))
    }

    @Test func tenIdenticalRefreshesAndRelaunchWriteOnce() async throws {
        let backend = FakeScheduler()
        let reconciler = NotificationReconciler(scheduler: backend)
        let desired = [note(), note("a", .getReady, in: 600)]
        let first = try await reconciler.reconcile(desired, clock: clock)
        #expect(first.count == 2)
        for _ in 0..<10 { #expect(try await reconciler.reconcile(desired, clock: clock) == first) }
        #expect(try await NotificationReconciler(scheduler: backend).reconcile(desired, clock: clock) == first)
        #expect(backend.additions == 2)
        #expect(backend.removals == 0)
    }

    @Test func changedTimeReplacesOnlyItsOwnAndRemovalEmpties() async throws {
        let backend = FakeScheduler()
        let reconciler = NotificationReconciler(scheduler: backend)
        let unchanged = note("b")
        try await reconciler.reconcile([note(), unchanged], clock: clock)
        let moved = note(in: 7200)
        let result = try await reconciler.reconcile([moved, unchanged], clock: clock)
        #expect(Set(result.compactMap(\.notification)) == Set([moved, unchanged]))
        #expect(backend.additions == 3)
        #expect(backend.removals == 1)
        #expect(try await reconciler.reconcile([], clock: clock).isEmpty)
    }

    @Test func unreadableSystemEntriesAreRemoved() async throws {
        let backend = FakeScheduler()
        backend.installed = [ScheduledNotification(id: "cue.shift.old.leave", notification: nil)]
        let result = try await NotificationReconciler(scheduler: backend).reconcile([note()], clock: clock)
        #expect(result.map(\.id) == [note().id])
    }

    @Test func failedCleanupCreatesNothingAndRetryConverges() async throws {
        let backend = FakeScheduler()
        let reconciler = NotificationReconciler(scheduler: backend)
        try await reconciler.reconcile([note()], clock: clock)
        backend.refuseRemoval = true
        await #expect(throws: NotificationReconciliationError.cleanupIncomplete) {
            try await reconciler.reconcile([note("new")], clock: clock)
        }
        #expect(backend.additions == 1)
        backend.refuseRemoval = false
        let result = try await reconciler.reconcile([note("new")], clock: clock)
        #expect(result.map(\.notification?.shiftID) == ["new"])
    }

    @Test func failedScheduleRetriesWithoutDuplicates() async throws {
        let backend = FakeScheduler()
        let reconciler = NotificationReconciler(scheduler: backend)
        try await reconciler.reconcile([note()], clock: clock)
        backend.failAddition = true
        await #expect(throws: NotificationReconciliationError.self) {
            try await reconciler.reconcile([note(), note("second")], clock: clock)
        }
        backend.failAddition = false
        let result = try await reconciler.reconcile([note(), note("second")], clock: clock)
        #expect(result.count == 2)
        #expect(backend.additions == 2)
    }

    @Test func concurrentRefreshesRunInOrderWithoutLosingTheLatestRemoval() async throws {
        let backend = FakeScheduler()
        backend.suspendNextWrite = true
        let reconciler = NotificationReconciler(scheduler: backend)
        let desired = note()
        let clock = self.clock
        let first = Task { try await reconciler.reconcile([desired], clock: clock) }
        while backend.resumeWrite == nil { await Task.yield() }
        let repeated = Task { try await reconciler.reconcile([desired], clock: clock) }
        await Task.yield()
        let removal = Task { try await reconciler.reconcile([], clock: clock) }
        await Task.yield()
        backend.resumeWrite?.resume()
        _ = try await first.value
        _ = try await repeated.value
        _ = try await removal.value
        #expect(backend.additions == 1)
        #expect(backend.removals == 1)
        #expect(backend.installed.isEmpty)
    }

    @Test func conflictingDuplicatesAreRejectedBeforeAnyWrite() async throws {
        let backend = FakeScheduler()
        let reconciler = NotificationReconciler(scheduler: backend)
        await #expect(throws: NotificationReconciliationError.duplicateIdentity(note().id)) {
            try await reconciler.reconcile([note(), note(in: 99)], clock: clock)
        }
        #expect(backend.additions == 0)
    }

    @Test func pastNotificationsAreNotRecreated() async throws {
        let backend = FakeScheduler()
        let result = try await NotificationReconciler(scheduler: backend).reconcile([note(in: -1)], clock: clock)
        #expect(result.isEmpty)
        #expect(backend.additions == 0)
    }
}
