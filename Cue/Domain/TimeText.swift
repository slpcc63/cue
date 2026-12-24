import Foundation

/// Turns times into words, using the phone's locale and time zone
/// (for example "7:00 AM" in the US, "07:00" in a 24-hour locale).
public struct TimeText: Sendable {
    public var calendar: Calendar
    public var locale: Locale

    public init(calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.calendar = calendar
        self.locale = locale
    }

    /// "7:00 AM"
    public func time(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(
                date: .omitted, time: .shortened, locale: locale, calendar: calendar,
                timeZone: calendar.timeZone))
    }

    /// "Thu, Dec 18"
    public func day(_ date: Date) -> String {
        date.formatted(
            Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
                .weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "today", "tomorrow" or "Thu, Dec 18", relative to `now`.
    public func relativeDay(_ date: Date, now: Date) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "today" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
            calendar.isDate(date, inSameDayAs: tomorrow)
        {
            return "tomorrow"
        }
        return day(date)
    }

    /// "1 minute", "18 minutes"
    public func minutes(_ count: Int) -> String {
        count == 1 ? "1 minute" : "\(count) minutes"
    }

    /// "10 min"
    public func shortMinutes(_ count: Int) -> String { "\(count) min" }
}
