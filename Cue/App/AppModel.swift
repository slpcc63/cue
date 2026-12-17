import CueDomain
import CuePersistence
import CueServices
import Foundation
import Observation

/// Holds Cue's state on the phone and keeps scheduled notifications right.
/// Refreshes when Cue opens, comes to the foreground, a setting changes, or the
/// calendar changes while Cue is open.
@MainActor @Observable final class AppModel {
    let clock: any CueClock
    let engine: CueEngine

    private(set) var settings: CueSettings
    private(set) var reading: CalendarReading = .accessNotRequested
    private(set) var calendarChoices: [CalendarChoice] = []
    private(set) var notificationPermission: NotificationPermission = .notAsked
    private(set) var lastChecked: Date?
    private(set) var queuedCount: Int?
    private(set) var problem: String?

    @ObservationIgnored private let source: any ShiftSource
    @ObservationIgnored private let repository: any SettingsRepository
    @ObservationIgnored private let scheduler: any NotificationScheduler
    @ObservationIgnored private let reconciler: NotificationReconciler
    @ObservationIgnored private let permissions: NotificationPermissions
    @ObservationIgnored private var refreshing = false
    @ObservationIgnored private var refreshAgain = false
    @ObservationIgnored private var calendarObserver: NSObjectProtocol?

    init(
        clock: any CueClock, source: any ShiftSource, repository: any SettingsRepository,
        scheduler: any NotificationScheduler, permissions: NotificationPermissions,
        engine: CueEngine = CueEngine()
    ) {
        self.clock = clock
        self.source = source
        self.repository = repository
        self.scheduler = scheduler
        self.permissions = permissions
        self.engine = engine
        reconciler = NotificationReconciler(scheduler: scheduler)
        settings = repository.load()
    }

    static func live() -> AppModel {
        #if DEBUG
            if let demo = DemoMode.fromLaunchArguments() {
                return AppModel(
                    clock: demo.clock, source: demo.source, repository: demo.repository,
                    scheduler: UserNotificationScheduler(), permissions: NotificationPermissions())
            }
        #endif
        return AppModel(
            clock: SystemClock(), source: EventKitShiftSource(),
            repository: UserDefaultsSettingsRepository(), scheduler: UserNotificationScheduler(),
            permissions: NotificationPermissions())
    }

    /// Recompute while the calendar changes with Cue open.
    func observeCalendarChanges() {
        guard calendarObserver == nil else { return }
        calendarObserver = NotificationCenter.default.addObserver(
            forName: EventKitShiftSource.storeChanged, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in await self?.refresh() }
        }
    }

    func output(at now: Date) -> EngineOutput {
        engine.run(EngineInput(now: now, reading: reading, settings: settings))
    }

    var shiftCalendarName: String? {
        calendarChoices.first { $0.id == settings.shiftCalendarID }?.name
    }

    /// Reads the calendar, recomputes, and reconciles notifications. Overlapping
    /// requests collapse into one more pass, so the latest state always wins.
    func refresh() async {
        if refreshing {
            refreshAgain = true
            return
        }
        refreshing = true
        defer { refreshing = false }
        repeat {
            refreshAgain = false
            await refreshOnce()
        } while refreshAgain
    }

    private func refreshOnce() async {
        let now = clock.now()
        calendarChoices = source.calendars()
        reading = source.read(
            calendarID: settings.shiftCalendarID, from: now, through: engine.horizonEnd(from: now))
        notificationPermission = await permissions.current()
        // Without permission nothing can be delivered, so nothing stays queued.
        let desired = notificationPermission.canDeliver ? output(at: now).notifications : []
        do {
            queuedCount = try await reconciler.reconcile(desired, clock: clock).count
            problem = nil
        } catch {
            queuedCount = (try? await scheduler.pending())?.count
            problem = error.localizedDescription
        }
        lastChecked = clock.now()
    }

    func update(_ change: (inout CueSettings) -> Void) {
        var next = settings
        change(&next)
        next = next.normalized()
        guard next != settings else { return }
        settings = next
        do {
            try repository.save(next)
        } catch {
            problem = "Settings could not be saved: \(error.localizedDescription)"
        }
        Task { await refresh() }
    }

    func requestCalendarAccess() async {
        _ = await source.requestAccess()
        await refresh()
    }

    /// Picking the shift calendar is when notifications become useful, so that is
    /// when Cue asks for permission (once).
    func pickShiftCalendar(_ id: String) {
        update { $0.shiftCalendarID = id }
        Task {
            if await permissions.current() == .notAsked {
                await requestNotifications()
            }
        }
    }

    func requestNotifications() async {
        notificationPermission = await permissions.request()
        await refresh()
    }
}
