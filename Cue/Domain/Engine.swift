import Foundation

/// Whether Cue may read the calendar.
public enum CalendarAccess: String, Sendable, Equatable {
    case notRequested, denied, granted
}

/// A calendar Shannon can pick as the shift calendar.
public struct CalendarChoice: Hashable, Sendable, Identifiable {
    public let id: String
    public let name: String
    /// The account it belongs to, e.g. "iCloud".
    public let account: String

    public init(id: String, name: String, account: String) {
        self.id = id
        self.name = name
        self.account = account
    }
}

/// What reading the shift calendar produced.
public enum CalendarReading: Equatable, Sendable {
    case accessNotRequested
    case accessDenied
    case noCalendarPicked
    /// The picked calendar is no longer on the phone.
    case calendarMissing
    case shifts([Shift])
}

/// Where shifts come from. The app uses EventKit; tests and simulator checks use fakes.
@MainActor public protocol ShiftSource: AnyObject {
    var access: CalendarAccess { get }
    func requestAccess() async -> CalendarAccess
    func calendars() -> [CalendarChoice]
    func read(calendarID: String?, from: Date, through: Date) -> CalendarReading
}

public struct EngineInput: Sendable {
    public var now: Date
    public var reading: CalendarReading
    public var settings: CueSettings

    public init(now: Date, reading: CalendarReading, settings: CueSettings) {
        self.now = now
        self.reading = reading
        self.settings = settings
    }
}

/// Step 1's result: the facts Cue works from, cleaned up.
public struct EngineObservation: Equatable, Sendable {
    public let now: Date
    public let reading: CalendarReading
    public let settings: CueSettings
    public let horizonEnd: Date
    /// Shifts that have not started, before `horizonEnd`, in order, one per identity.
    public let upcoming: [Shift]
}

/// Something that needs Shannon. M1 knows one kind.
public enum Finding: Equatable, Sendable {
    case shiftNeedsDeparture(LeavePlan)
}

/// What Cue can recommend. M1 has exactly one action: Leave.
public enum CueAction: Equatable, Sendable {
    case leave(LeavePlan)

    public var plan: LeavePlan {
        switch self {
        case .leave(let plan): plan
        }
    }
}

public struct ScoredAction: Equatable, Sendable {
    public let action: CueAction
    public let score: Double
}

/// What happened after a recommendation. M1 records nothing (see `learn`).
public struct Outcome: Equatable, Sendable {
    public var notificationID: String?
    public var observedAt: Date

    public init(notificationID: String? = nil, observedAt: Date) {
        self.notificationID = notificationID
        self.observedAt = observedAt
    }
}

public struct EngineOutput: Sendable {
    public let observation: EngineObservation
    public let beliefs: [Belief]
    public let unknowns: [Unknown]
    public let findings: [Finding]
    public let actions: [ScoredAction]
    /// The notifications that earn an interruption (desired set for reconciling).
    public let notifications: [CueNotification]
    /// The one thing on the home card.
    public let recommendation: HomeCard
}

/// Cue's decision engine. Eight steps, each a pure function of its inputs:
/// observe → update beliefs → identify unknowns → detect opportunities/problems →
/// score actions → decide whether it earns an interruption → deliver one
/// recommendation → learn from outcome.
public struct CueEngine: Sendable {
    public static let horizonDays = 14
    /// The evening card starts at this hour on the day before a shift.
    public static let eveningStartHour = 17

    public var calendar: Calendar
    public var text: TimeText

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        text = TimeText(calendar: calendar, locale: locale)
    }

    public func run(_ input: EngineInput) -> EngineOutput {
        let observation = observe(input)
        let beliefs = updateBeliefs(observation)
        let unknowns = identifyUnknowns(observation)
        let findings = detect(observation)
        let actions = scoreActions(findings)
        let notifications = decideInterruptions(actions, now: observation.now)
        let recommendation = deliver(observation, actions: actions)
        return EngineOutput(
            observation: observation, beliefs: beliefs, unknowns: unknowns, findings: findings,
            actions: actions, notifications: notifications, recommendation: recommendation)
    }

    public func horizonEnd(from now: Date) -> Date {
        calendar.date(byAdding: .day, value: Self.horizonDays, to: now)
            ?? now.addingTimeInterval(Double(Self.horizonDays) * 86_400)
    }

    // MARK: 1. Observe

    public func observe(_ input: EngineInput) -> EngineObservation {
        let end = horizonEnd(from: input.now)
        var upcoming: [Shift] = []
        if case .shifts(let shifts) = input.reading {
            upcoming = ShiftSelection.upcoming(shifts, now: input.now, through: end)
        }
        return EngineObservation(
            now: input.now, reading: input.reading, settings: input.settings.normalized(),
            horizonEnd: end, upcoming: upcoming)
    }

    // MARK: 2. Update beliefs

    /// What Cue believes about the next shift, each with its source.
    public func updateBeliefs(_ observation: EngineObservation) -> [Belief] {
        guard let shift = observation.upcoming.first else { return [] }
        let plan = LeavePlan(shift: shift, settings: observation.settings)
        let now = observation.now
        let placeBelief =
            plan.usedDefaultPlace
            // The place is assumed, not observed: its confidence stays unknown.
            ? Belief(
                subject: "place",
                statement: "Assumed \(plan.place.name) (default place), \(plan.commuteMinutes) min commute",
                confidence: .unknown, source: .default, observedAt: now)
            : Belief(
                subject: "place", statement: "\(plan.place.name), \(plan.commuteMinutes) min commute",
                confidence: .certain, source: .settings, observedAt: now)
        return [
            Belief(
                subject: "next shift",
                statement: "\(shift.title) starts \(text.day(shift.start)) \(text.time(shift.start))",
                confidence: .certain, source: .calendar, observedAt: now),
            placeBelief,
            Belief(
                subject: "prep buffer", statement: "\(plan.prepBufferMinutes) min",
                confidence: .certain, source: .settings, observedAt: now),
            Belief(
                subject: "wake-up runway", statement: "\(plan.wakeRunwayMinutes) min",
                confidence: .certain, source: .settings, observedAt: now),
        ]
    }

    // MARK: 3. Identify unknowns

    public func identifyUnknowns(_ observation: EngineObservation) -> [Unknown] {
        switch observation.reading {
        case .accessNotRequested, .accessDenied:
            return [Unknown(question: "Can Cue read your calendar?", importance: .veryHigh)]
        case .noCalendarPicked, .calendarMissing:
            return [Unknown(question: "Which calendar holds your shifts?", importance: .veryHigh)]
        case .shifts:
            guard let shift = observation.upcoming.first,
                LeavePlan(shift: shift, settings: observation.settings).usedDefaultPlace
            else { return [] }
            return [
                Unknown(
                    question: "Where is your \(text.time(shift.start)) shift? Its location names no saved place.",
                    importance: .medium)
            ]
        }
    }

    // MARK: 4. Detect opportunities and problems

    /// Every upcoming shift is a problem to solve: getting there on time.
    /// M1 detects no opportunities.
    public func detect(_ observation: EngineObservation) -> [Finding] {
        observation.upcoming.map { .shiftNeedsDeparture(LeavePlan(shift: $0, settings: observation.settings)) }
    }

    // MARK: 5. Score actions

    /// M1 has one action kind (Leave), so scoring is only ordering: the soonest
    /// shift scores highest. Ties keep the deterministic shift order.
    public func scoreActions(_ findings: [Finding]) -> [ScoredAction] {
        let plans = findings.map { finding -> LeavePlan in
            switch finding {
            case .shiftNeedsDeparture(let plan): plan
            }
        }
        return plans.enumerated().map { index, plan in
            ScoredAction(action: .leave(plan), score: Double(plans.count - index))
        }
    }

    // MARK: 6. Decide whether it earns an interruption

    /// In M1, two moments per shift earn a notification: "Start getting ready" at
    /// get-ready time and "Leave now" at leave time. Nothing else interrupts.
    public func decideInterruptions(_ actions: [ScoredAction], now: Date) -> [CueNotification] {
        NotificationPlanner.desired(for: actions.map(\.action.plan), now: now, text: text)
    }

    // MARK: 7. Deliver one recommendation

    public func deliver(_ observation: EngineObservation, actions: [ScoredAction]) -> HomeCard {
        switch observation.reading {
        case .accessNotRequested: return .allowCalendarAccess
        case .accessDenied: return .calendarAccessDenied
        case .noCalendarPicked: return .pickShiftCalendar
        case .calendarMissing: return .shiftCalendarMissing
        case .shifts: break
        }
        guard let plan = actions.first?.action.plan else { return .noShifts }
        let now = observation.now
        if now >= plan.leave { return .leaveNow(plan) }
        if now >= plan.getReady {
            let minutes = Int((plan.leave.timeIntervalSince(now) / 60).rounded(.up))
            return .gettingReady(plan, minutesLeft: max(minutes, 1))
        }
        if calendar.isDate(now, inSameDayAs: plan.shift.start) || now >= plan.wake {
            return .shiftDay(plan)
        }
        if let eveningStart = eveningStart(before: plan.shift.start), now >= eveningStart {
            return .evening(plan)
        }
        return .nextShift(plan)
    }

    /// 5 PM on the day before the shift's day.
    public func eveningStart(before shiftStart: Date) -> Date? {
        let day = calendar.startOfDay(for: shiftStart)
        guard let dayBefore = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
        return calendar.date(bySettingHour: Self.eveningStartHour, minute: 0, second: 0, of: dayBefore)
    }

    // MARK: 8. Learn from outcome

    /// Honest no-op in M1: Cue records no outcomes and never changes settings or
    /// priorities by itself (NEVER-DO: no learning without Shannon's approval).
    /// Real durations arrive in M3.
    public func learn(from outcome: Outcome, settings: CueSettings) -> CueSettings {
        settings
    }
}
