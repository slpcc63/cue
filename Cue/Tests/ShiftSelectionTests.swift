import CueDomain
import Foundation
import Testing

/// Ported from Daybreak's CalendarPipelineTests (ordering, dedupe, boundaries),
/// adapted to Cue's one-calendar rule.
struct ShiftSelectionTests {
    private let now = T.at("2026-12-16 12:00")
    private var horizon: Date { T.engine.horizonEnd(from: now) }

    private func shift(_ id: String = "a", in seconds: TimeInterval = 86_400, title: String = "Shift") -> Shift {
        let start = now.addingTimeInterval(seconds)
        return Shift(
            id: id, title: title, start: start, end: start.addingTimeInterval(8 * 3600), calendarName: "Work Shifts")
    }

    private func upcoming(_ shifts: [Shift]) -> [Shift] {
        ShiftSelection.upcoming(shifts, now: now, through: horizon)
    }

    @Test func emptyAndOne() {
        #expect(upcoming([]).isEmpty)
        #expect(upcoming([shift()]) == [shift()])
    }

    @Test func earliestFirstWithDeterministicTiesAndDedupe() {
        let started = shift("started", in: -3600)
        let expired = shift("expired", in: -9 * 3600)
        let earlier = shift("earlier", in: 3000)
        let a = shift("a")
        let b = shift("b")
        for _ in 0..<20 {
            #expect(upcoming([a, b, expired, earlier, started, a].shuffled()) == [earlier, a, b])
        }
        #expect(upcoming([b, a]).first == a)
    }

    @Test func horizonIsFourteenDays() {
        #expect(upcoming([shift(in: 13 * 86_400)]).count == 1)
        #expect(upcoming([shift(in: 14 * 86_400 + 60)]).isEmpty)
    }

    @Test func monthRolloverOrdersAcrossBoundary() {
        let sep = T.at("2026-09-30 17:00")
        let oct = T.at("2026-10-01 18:00")
        let a = Shift(id: "a", title: "s", start: sep, end: sep.addingTimeInterval(3600), calendarName: "W")
        let b = Shift(id: "b", title: "s", start: oct, end: oct.addingTimeInterval(3600), calendarName: "W")
        let early = T.at("2026-09-30 08:00")
        #expect(ShiftSelection.upcoming([b, a], now: early, through: oct.addingTimeInterval(86_400)) == [a, b])
        #expect(
            ShiftSelection.upcoming([a, b], now: sep.addingTimeInterval(60), through: oct.addingTimeInterval(86_400))
                == [b])
        #expect(ShiftSelection.upcoming([b], now: early, through: oct).isEmpty)
    }

    @Test func onlyTimedEventsInThePickedCalendarAreShifts() {
        let start = now.addingTimeInterval(86_400)
        func record(_ id: String, calendar: String, allDay: Bool = false) -> CalendarEventRecord {
            CalendarEventRecord(
                id: id, calendarID: calendar, calendarName: calendar, title: id, start: start,
                end: start.addingTimeInterval(3600), isAllDay: allDay)
        }
        let shifts = ShiftSelection.shifts(
            from: [
                record("shift", calendar: "work"), record("dentist", calendar: "personal"),
                record("holiday", calendar: "work", allDay: true),
            ],
            calendarID: "work")
        #expect(shifts.map(\.id) == ["shift"])
    }

    @Test func distinctSameStartEventsGetDistinctNotifications() {
        let plans = upcoming([shift("a"), shift("b")]).map { LeavePlan(shift: $0, settings: T.settings) }
        let desired = NotificationPlanner.desired(for: plans, now: now, text: T.text)
        #expect(desired.count == 4)
        #expect(Set(desired.map(\.id)).count == 4)
    }
}
