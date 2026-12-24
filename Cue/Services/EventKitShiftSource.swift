import CueDomain
@preconcurrency import EventKit
import Foundation

/// Reads shifts from the one calendar Shannon picked (iOS 17 full access).
@MainActor public final class EventKitShiftSource: ShiftSource {
    /// Posted when the calendar database changes while Cue is running.
    public static let storeChanged: Notification.Name = .EKEventStoreChanged

    private let store = EKEventStore()

    public init() {}

    public var access: CalendarAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess: .granted
        case .notDetermined: .notRequested
        default: .denied  // denied, restricted, write-only
        }
    }

    public func requestAccess() async -> CalendarAccess {
        _ = try? await store.requestFullAccessToEvents()
        store.reset()
        return access
    }

    public func calendars() -> [CalendarChoice] {
        guard access == .granted else { return [] }
        return store.calendars(for: .event)
            .map { CalendarChoice(id: $0.calendarIdentifier, name: $0.title, account: $0.source.title) }
            .sorted {
                ($0.account.lowercased(), $0.name.lowercased(), $0.id)
                    < ($1.account.lowercased(), $1.name.lowercased(), $1.id)
            }
    }

    public func read(calendarID: String?, from: Date, through: Date) -> CalendarReading {
        switch access {
        case .notRequested: return .accessNotRequested
        case .denied: return .accessDenied
        case .granted: break
        }
        guard let calendarID, !calendarID.isEmpty else { return .noCalendarPicked }
        // Drop cached objects so edits made in other apps are seen.
        store.reset()
        guard let calendar = store.calendar(withIdentifier: calendarID) else { return .calendarMissing }
        let predicate = store.predicateForEvents(withStart: from, end: through, calendars: [calendar])
        let records = store.events(matching: predicate).map(Self.record)
        return .shifts(ShiftSelection.shifts(from: records, calendarID: calendarID))
    }

    /// Identity follows Daybreak: the calendar item identifier, plus the occurrence
    /// start for repeating (or detached) events, so an edited shift keeps its identity.
    static func record(_ event: EKEvent) -> CalendarEventRecord {
        let occurrence =
            (event.hasRecurrenceRules || event.isDetached)
            ? (event.occurrenceDate.map { "|\(Int($0.timeIntervalSince1970))" } ?? "") : ""
        return CalendarEventRecord(
            id: "\(event.calendarItemIdentifier)\(occurrence)",
            calendarID: event.calendar.calendarIdentifier,
            calendarName: event.calendar.title,
            title: event.title ?? "",
            start: event.startDate, end: event.endDate,
            isAllDay: event.isAllDay, location: event.location)
    }
}
