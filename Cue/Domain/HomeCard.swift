import Foundation

/// The one thing on the home card.
public enum HomeCard: Equatable, Sendable {
    case allowCalendarAccess
    case calendarAccessDenied
    case pickShiftCalendar
    case shiftCalendarMissing
    /// From 5 PM the day before a shift.
    case evening(LeavePlan)
    /// Shift day, before get-ready time.
    case shiftDay(LeavePlan)
    /// Between get-ready time and leave time.
    case gettingReady(LeavePlan, minutesLeft: Int)
    /// From leave time until the shift starts.
    case leaveNow(LeavePlan)
    /// Any other time: the next shift and its wake time.
    case nextShift(LeavePlan)
    case noShifts

    /// The plan behind the card, which the Why? explains. Nil when there is none.
    public var plan: LeavePlan? {
        switch self {
        case .evening(let plan), .shiftDay(let plan), .gettingReady(let plan, _), .leaveNow(let plan),
            .nextShift(let plan):
            plan
        case .allowCalendarAccess, .calendarAccessDenied, .pickShiftCalendar, .shiftCalendarMissing, .noShifts:
            nil
        }
    }

    /// The button that fixes a setup problem, if the card shows one.
    public var fix: CardFix? {
        switch self {
        case .allowCalendarAccess: .requestCalendarAccess
        case .calendarAccessDenied: .openSystemSettings
        case .pickShiftCalendar, .shiftCalendarMissing: .chooseCalendar
        default: nil
        }
    }

    public func text(_ t: TimeText, now: Date) -> CardText {
        switch self {
        case .allowCalendarAccess:
            return CardText(
                headline: "Cue needs your calendar to find your shifts.",
                detail: "Cue only uses the one calendar you pick.", fixTitle: "Allow Calendar Access")
        case .calendarAccessDenied:
            return CardText(
                headline: "Cue can't read your calendar.",
                detail: "In Settings, turn on Full Access for Cue under Calendars.", fixTitle: "Open Settings")
        case .pickShiftCalendar:
            return CardText(
                headline: "Pick your shift calendar.",
                detail: "Every timed event in that calendar counts as a shift.", fixTitle: "Choose Calendar")
        case .shiftCalendarMissing:
            return CardText(
                headline: "Your shift calendar is gone.",
                detail: "Cue can't find the calendar you picked. Pick it again.", fixTitle: "Choose Calendar")
        case .evening(let plan):
            return CardText(
                headline: "Tomorrow \(t.time(plan.shift.start)) shift. Set your alarm for \(t.time(plan.wake)).",
                detail: "Cue doesn't ring an alarm. Use your alarm app.")
        case .shiftDay(let plan):
            return CardText(
                headline: "Start getting ready at \(t.time(plan.getReady)). Leave at \(t.time(plan.leave)).",
                detail: "Your shift starts at \(t.time(plan.shift.start)).")
        case .gettingReady(let plan, let minutesLeft):
            return CardText(
                headline: "Leave in \(t.minutes(minutesLeft))",
                detail: "Leave at \(t.time(plan.leave)) for your \(t.time(plan.shift.start)) shift.")
        case .leaveNow(let plan):
            return CardText(headline: "Leave now.", detail: "Your shift starts at \(t.time(plan.shift.start)).")
        case .nextShift(let plan):
            return CardText(
                headline: "Next shift: \(t.relativeDay(plan.shift.start, now: now)) at \(t.time(plan.shift.start)).",
                detail: "Wake up at \(t.time(plan.wake)).")
        case .noShifts:
            return CardText(
                headline: "No shifts in the next \(CueEngine.horizonDays) days",
                detail: "Cue checks your shift calendar each time you open it.")
        }
    }
}

public enum CardFix: Equatable, Sendable {
    case requestCalendarAccess
    case openSystemSettings
    case chooseCalendar
}

public struct CardText: Equatable, Sendable {
    public let headline: String
    public let detail: String?
    public let fixTitle: String?

    public init(headline: String, detail: String? = nil, fixTitle: String? = nil) {
        self.headline = headline
        self.detail = detail
        self.fixTitle = fixTitle
    }
}

/// The Why? behind a leave plan: the event, the place and commute, the prep
/// buffer, the wake-up runway, and the times they produce.
public struct WhySection: Equatable, Sendable, Identifiable {
    public let title: String
    public let rows: [WhyRow]
    public let note: String?
    public var id: String { title }
}

public struct WhyRow: Equatable, Sendable, Identifiable {
    public let label: String
    public let value: String
    public var id: String { label }
}

public enum WhyExplanation {
    public static func sections(for plan: LeavePlan, text t: TimeText) -> [WhySection] {
        let shift = plan.shift
        let title = shift.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let location = shift.location?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let placeNote: String
        if !plan.usedDefaultPlace {
            placeNote = "The event's location “\(location)” contains “\(plan.place.name)”."
        } else if location.isEmpty {
            placeNote = "The event has no location, so Cue used your default place."
        } else {
            placeNote = "The event's location “\(location)” doesn't name a saved place, so Cue used your default place."
        }
        return [
            WhySection(
                title: "Event",
                rows: [
                    WhyRow(label: "Title", value: title.isEmpty ? "Untitled event" : title),
                    WhyRow(label: "Date", value: t.day(shift.start)),
                    WhyRow(label: "Time", value: "\(t.time(shift.start)) – \(t.time(shift.end))"),
                    WhyRow(label: "Calendar", value: shift.calendarName),
                ], note: nil),
            WhySection(
                title: "Place",
                rows: [
                    WhyRow(
                        label: "Place", value: plan.usedDefaultPlace ? "\(plan.place.name) (default)" : plan.place.name),
                    WhyRow(label: "Commute", value: t.shortMinutes(plan.commuteMinutes)),
                ], note: placeNote),
            WhySection(
                title: "Getting ready",
                rows: [
                    WhyRow(label: "Prep buffer", value: t.shortMinutes(plan.prepBufferMinutes)),
                    WhyRow(label: "Wake-up runway", value: t.shortMinutes(plan.wakeRunwayMinutes)),
                ], note: nil),
            WhySection(
                title: "Times",
                rows: [
                    WhyRow(label: "Wake up", value: t.time(plan.wake)),
                    WhyRow(label: "Start getting ready", value: t.time(plan.getReady)),
                    WhyRow(label: "Leave", value: t.time(plan.leave)),
                ],
                note:
                    "Leave = shift start − \(t.shortMinutes(plan.commuteMinutes)) commute. "
                    + "Get ready = leave − \(t.shortMinutes(plan.prepBufferMinutes)) prep buffer. "
                    + "Wake = get ready − \(t.shortMinutes(plan.wakeRunwayMinutes)) runway."),
        ]
    }
}
