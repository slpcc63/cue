import CueDomain
import Foundation

/// A fixed calendar and locale so tests do not depend on the Mac's settings.
enum T {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        return calendar
    }()
    static let locale = Locale(identifier: "en_US_POSIX")
    static let text = TimeText(calendar: calendar, locale: locale)
    static let engine = CueEngine(calendar: calendar, locale: locale)

    /// Foundation puts a narrow no-break space before AM/PM; compare with plain spaces.
    static func plain(_ string: String?) -> String? {
        string?.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    /// "2026-12-18 07:00" in America/Chicago.
    static func at(_ string: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = locale
        formatter.dateFormat = string.count > 16 ? "yyyy-MM-dd HH:mm:ss" : "yyyy-MM-dd HH:mm"
        return formatter.date(from: string)!
    }

    static func shift(
        _ id: String = "a", start: String = "2026-12-18 07:00", hours: Double = 8,
        title: String = "Shift", location: String? = nil
    ) -> Shift {
        let begin = at(start)
        return Shift(
            id: id, title: title, start: begin, end: begin.addingTimeInterval(hours * 3600),
            location: location, calendarName: "Work Shifts")
    }

    /// Work (10 min, default), prep 45, runway 10: the decided M1 example.
    static let settings = CueSettings.firstLaunch(placeID: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!)
}
