import Foundation

/// A work shift: one timed event in the calendar Shannon picked.
public struct Shift: Hashable, Sendable, Identifiable {
    /// Stable calendar identity: the event's identifier, plus the occurrence
    /// start for repeating events. An edited shift keeps its identity.
    public let id: String
    public var title: String
    public var start: Date
    public var end: Date
    public var location: String?
    public var calendarName: String

    public init(
        id: String, title: String, start: Date, end: Date,
        location: String? = nil, calendarName: String
    ) {
        self.id = id
        self.title = title
        self.start = start
        self.end = end
        self.location = location
        self.calendarName = calendarName
    }
}

/// A calendar event as read from the phone, before Cue decides whether it is a shift.
public struct CalendarEventRecord: Hashable, Sendable {
    public var id: String
    public var calendarID: String
    public var calendarName: String
    public var title: String
    public var start: Date
    public var end: Date
    public var isAllDay: Bool
    public var location: String?

    public init(
        id: String, calendarID: String, calendarName: String, title: String,
        start: Date, end: Date, isAllDay: Bool, location: String? = nil
    ) {
        self.id = id
        self.calendarID = calendarID
        self.calendarName = calendarName
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.location = location
    }
}

/// Which events count as shifts, and in what order.
/// Ordering and dedupe are ported from Daybreak's `CalendarShiftSelection`.
public enum ShiftSelection {
    /// Every timed event in the picked calendar is a shift. Other calendars and
    /// all-day events are ignored.
    public static func shifts(from events: [CalendarEventRecord], calendarID: String) -> [Shift] {
        events.filter { $0.calendarID == calendarID && !$0.isAllDay }.map {
            Shift(
                id: $0.id, title: $0.title, start: $0.start, end: $0.end,
                location: $0.location, calendarName: $0.calendarName)
        }
    }

    /// Deterministic order: start, then end, title and identity, independent of fetch order.
    public static func precedes(_ lhs: Shift, _ rhs: Shift) -> Bool {
        (lhs.start, lhs.end, lhs.title, lhs.id) < (rhs.start, rhs.end, rhs.title, rhs.id)
    }

    /// Shifts that have not started yet and start before `through`, in order,
    /// with each calendar identity kept once.
    public static func upcoming(_ shifts: [Shift], now: Date, through: Date) -> [Shift] {
        var seen = Set<String>()
        return shifts.filter { $0.start > now && $0.start < through }
            .sorted(by: precedes)
            .filter { seen.insert($0.id).inserted }
    }
}
