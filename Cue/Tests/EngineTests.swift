import CueDomain
import CuePersistence
import Foundation
import Testing

/// Every home card state, with an injected clock. Shift: Fri 2026-12-18 07:00,
/// wake 5:55, get ready 6:05, leave 6:50.
struct HomeCardTests {
    private let shift = T.shift("a", start: "2026-12-18 07:00")

    private func card(at time: String, reading: CalendarReading? = nil) -> HomeCard {
        T.engine.run(EngineInput(now: T.at(time), reading: reading ?? .shifts([shift]), settings: T.settings))
            .recommendation
    }

    private var plan: LeavePlan { LeavePlan(shift: shift, settings: T.settings) }

    @Test func otherwiseShowsNextShiftAndWake() {
        #expect(card(at: "2026-12-17 16:59") == .nextShift(plan))
        let text = card(at: "2026-12-16 09:00").text(T.text, now: T.at("2026-12-16 09:00"))
        #expect(text.headline == "Next shift: \(T.text.day(shift.start)) at \(T.text.time(shift.start)).")
        #expect(text.detail == "Wake up at \(T.text.time(plan.wake)).")
    }

    @Test func eveningBeforeFromFivePM() {
        #expect(card(at: "2026-12-17 17:00") == .evening(plan))
        #expect(card(at: "2026-12-17 23:59") == .evening(plan))
        let text = card(at: "2026-12-17 20:00").text(T.text, now: T.at("2026-12-17 20:00"))
        #expect(
            text.headline == "Tomorrow \(T.text.time(shift.start)) shift. Set your alarm for \(T.text.time(plan.wake))."
        )
        #expect(T.plain(T.text.time(plan.wake)) == "5:55 AM")
    }

    @Test func shiftDayBeforeGetReady() {
        #expect(card(at: "2026-12-18 00:00") == .shiftDay(plan))
        #expect(card(at: "2026-12-18 06:04") == .shiftDay(plan))
        let text = card(at: "2026-12-18 05:00").text(T.text, now: T.at("2026-12-18 05:00"))
        #expect(T.plain(text.headline) == "Start getting ready at 6:05 AM. Leave at 6:50 AM.")
    }

    @Test func gettingReadyCountsDownEachMinute() {
        #expect(card(at: "2026-12-18 06:05") == .gettingReady(plan, minutesLeft: 45))
        #expect(card(at: "2026-12-18 06:32") == .gettingReady(plan, minutesLeft: 18))
        #expect(card(at: "2026-12-18 06:32:30") == .gettingReady(plan, minutesLeft: 18))
        #expect(card(at: "2026-12-18 06:33") == .gettingReady(plan, minutesLeft: 17))
        #expect(card(at: "2026-12-18 06:49:59") == .gettingReady(plan, minutesLeft: 1))
        #expect(card(at: "2026-12-18 06:32").text(T.text, now: .now).headline == "Leave in 18 minutes")
        #expect(card(at: "2026-12-18 06:49").text(T.text, now: .now).headline == "Leave in 1 minute")
    }

    @Test func leaveNowUntilShiftStart() {
        #expect(card(at: "2026-12-18 06:50") == .leaveNow(plan))
        #expect(card(at: "2026-12-18 06:59:59") == .leaveNow(plan))
        #expect(card(at: "2026-12-18 06:55").text(T.text, now: .now).headline == "Leave now.")
    }

    @Test func afterShiftStartMovesToNextShiftOrNone() {
        #expect(card(at: "2026-12-18 07:00") == .noShifts)
        let next = T.shift("b", start: "2026-12-20 15:00")
        let card = T.engine.run(
            EngineInput(now: T.at("2026-12-18 07:00"), reading: .shifts([shift, next]), settings: T.settings))
        #expect(card.recommendation == .nextShift(LeavePlan(shift: next, settings: T.settings)))
        #expect(HomeCard.noShifts.text(T.text, now: .now).headline == "No shifts in the next 14 days")
    }

    @Test func wakeTimeBeforeMidnightShowsGetReadyCard() {
        // A 0:30 shift: wake 23:25 the day before. After wake, the evening card
        // would tell Shannon to set an alarm for a time already passed.
        let late = T.shift("late", start: "2026-12-19 00:30")
        let card = T.engine.run(
            EngineInput(now: T.at("2026-12-18 23:30"), reading: .shifts([late]), settings: T.settings))
        #expect(card.recommendation == .shiftDay(LeavePlan(shift: late, settings: T.settings)))
    }

    @Test func setupProblemsSayWhatToFixWithAButton() {
        #expect(card(at: "2026-12-17 12:00", reading: .accessNotRequested) == .allowCalendarAccess)
        #expect(card(at: "2026-12-17 12:00", reading: .accessDenied) == .calendarAccessDenied)
        #expect(card(at: "2026-12-17 12:00", reading: .noCalendarPicked) == .pickShiftCalendar)
        #expect(card(at: "2026-12-17 12:00", reading: .calendarMissing) == .shiftCalendarMissing)
        #expect(HomeCard.allowCalendarAccess.fix == .requestCalendarAccess)
        #expect(HomeCard.calendarAccessDenied.fix == .openSystemSettings)
        #expect(HomeCard.pickShiftCalendar.fix == .chooseCalendar)
        #expect(HomeCard.shiftCalendarMissing.fix == .chooseCalendar)
        for card in [HomeCard.allowCalendarAccess, .calendarAccessDenied, .pickShiftCalendar, .shiftCalendarMissing] {
            #expect(card.text(T.text, now: .now).fixTitle != nil)
            #expect(card.plan == nil)
        }
        #expect(HomeCard.leaveNow(plan).fix == nil)
    }
}

struct EngineStepTests {
    private let now = T.at("2026-12-17 12:00")

    private func run(_ reading: CalendarReading) -> EngineOutput {
        T.engine.run(EngineInput(now: now, reading: reading, settings: T.settings))
    }

    @Test func beliefsRecordTheirSource() {
        let matched = run(.shifts([T.shift(location: "Work, 2nd floor")])).beliefs
        #expect(matched.map(\.source) == [.calendar, .settings, .settings, .settings])
        let assumed = run(.shifts([T.shift(location: "Downtown")])).beliefs
        #expect(assumed.first { $0.subject == "place" }?.source == .default)
        #expect(assumed.first { $0.subject == "place" }?.confidence == .unknown)
        #expect(run(.shifts([])).beliefs.isEmpty)
    }

    @Test func unknownsStayUnknown() {
        #expect(run(.accessDenied).unknowns.map(\.question) == ["Can Cue read your calendar?"])
        #expect(run(.noCalendarPicked).unknowns.map(\.question) == ["Which calendar holds your shifts?"])
        #expect(run(.shifts([T.shift(location: "Downtown")])).unknowns.count == 1)
        #expect(run(.shifts([T.shift(location: "work")])).unknowns.isEmpty)
    }

    @Test func detectAndScoreOneLeavePerShiftSoonestFirst() {
        let output = run(.shifts([T.shift("b", start: "2026-12-20 07:00"), T.shift("a")]))
        #expect(output.findings.count == 2)
        #expect(output.actions.map(\.action.plan.shift.id) == ["a", "b"])
        #expect(output.actions[0].score > output.actions[1].score)
    }

    @Test func interruptionsAreTheTwoNotificationsPerShift() {
        let output = run(.shifts([T.shift("a"), T.shift("b", start: "2026-12-20 07:00")]))
        #expect(output.notifications.count == 4)
        #expect(run(.accessDenied).notifications.isEmpty)
        #expect(run(.calendarMissing).notifications.isEmpty)
    }

    @Test func learnIsAnHonestNoOp() {
        let settings = T.settings
        #expect(T.engine.learn(from: Outcome(notificationID: "x", observedAt: now), settings: settings) == settings)
    }
}

struct WhyTests {
    @Test func showsEventPlaceBufferRunwayAndTimes() {
        let plan = LeavePlan(shift: T.shift(title: "Front desk", location: "Lobby"), settings: T.settings)
        let sections = WhyExplanation.sections(for: plan, text: T.text)
        let values = sections.flatMap(\.rows).reduce(into: [String: String]()) { $0[$1.label] = $1.value }
        #expect(values["Title"] == "Front desk")
        #expect(values["Calendar"] == "Work Shifts")
        #expect(T.plain(values["Time"]) == "7:00 AM – 3:00 PM")
        #expect(values["Place"] == "Work (default)")
        #expect(values["Commute"] == "10 min")
        #expect(values["Prep buffer"] == "45 min")
        #expect(values["Wake-up runway"] == "10 min")
        #expect(T.plain(values["Wake up"]) == "5:55 AM")
        #expect(T.plain(values["Start getting ready"]) == "6:05 AM")
        #expect(T.plain(values["Leave"]) == "6:50 AM")
        #expect(sections.first { $0.title == "Place" }?.note?.contains("default place") == true)
    }

    @Test func saysWhenAPlaceWasMatched() {
        let plan = LeavePlan(shift: T.shift(location: "Work"), settings: T.settings)
        let place = WhyExplanation.sections(for: plan, text: T.text).first { $0.title == "Place" }
        #expect(place?.rows.first?.value == "Work")
        #expect(place?.note?.contains("default") == false)
    }
}

struct SettingsTests {
    @Test func firstLaunchDefaults() {
        let settings = CueSettings.firstLaunch()
        #expect(settings.places.map(\.name) == ["Work"])
        #expect(settings.defaultPlace.commuteMinutes == 10)
        #expect(settings.prepBufferMinutes == 45)
        #expect(settings.wakeRunwayMinutes == 10)
        #expect(settings.shiftCalendarID == nil)
    }

    @Test func normalizedRepairsBadValues() {
        var settings = T.settings
        settings.prepBufferMinutes = -5
        settings.wakeRunwayMinutes = 9_999
        settings.defaultPlaceID = UUID()
        settings.shiftCalendarID = ""
        let fixed = settings.normalized()
        #expect(fixed.prepBufferMinutes == 0)
        #expect(fixed.wakeRunwayMinutes == 240)
        #expect(fixed.defaultPlaceID == settings.places[0].id)
        #expect(fixed.shiftCalendarID == nil)
        var empty = T.settings
        empty.places = []
        #expect(empty.normalized().places.count == 1)
    }

    @Test func repositoryCreatesWorkOnceAndRoundTrips() throws {
        let suite = "cue.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = UserDefaultsSettingsRepository(defaults: defaults)
        let first = repository.load()
        #expect(repository.load() == first)
        var changed = first
        changed.shiftCalendarID = "calendar-1"
        changed.prepBufferMinutes = 30
        changed.places.append(Place(name: "Clinic", commuteMinutes: 20))
        try repository.save(changed)
        #expect(UserDefaultsSettingsRepository(defaults: defaults).load() == changed)
    }

    @Test func decodingToleratesMissingFields() throws {
        let decoded = try JSONDecoder().decode(CueSettings.self, from: Data(#"{"shiftCalendarID":"x"}"#.utf8))
        #expect(decoded.shiftCalendarID == "x")
        #expect(decoded.prepBufferMinutes == 45)
        #expect(decoded.places.count == 1)
    }
}
