import CueDomain
import Foundation
import Testing

struct LeavePlanTests {
    @Test func decidedExample() {
        // 7:00 shift, 10 min commute, 45 min prep buffer, 10 min runway.
        let plan = LeavePlan(shift: T.shift(start: "2026-12-18 07:00"), settings: T.settings)
        #expect(plan.wake == T.at("2026-12-18 05:55"))
        #expect(plan.getReady == T.at("2026-12-18 06:05"))
        #expect(plan.leave == T.at("2026-12-18 06:50"))
        #expect(plan.commuteMinutes == 10)
        #expect(plan.prepBufferMinutes == 45)
        #expect(plan.wakeRunwayMinutes == 10)
    }

    @Test func crossesMidnightAndMonthBoundary() {
        let plan = LeavePlan(shift: T.shift(start: "2026-10-01 00:15"), settings: T.settings)
        #expect(plan.leave == T.at("2026-10-01 00:05"))
        #expect(plan.getReady == T.at("2026-09-30 23:20"))
        #expect(plan.wake == T.at("2026-09-30 23:10"))
    }

    @Test func zeroMinutesLeaveAtShiftStart() {
        var settings = T.settings
        settings.places[0].commuteMinutes = 0
        settings.prepBufferMinutes = 0
        settings.wakeRunwayMinutes = 0
        let shift = T.shift()
        let plan = LeavePlan(shift: shift, settings: settings)
        #expect(plan.leave == shift.start && plan.getReady == shift.start && plan.wake == shift.start)
    }

    @Test func usesTheMatchedPlacesCommute() {
        var settings = T.settings
        settings.places.append(Place(name: "Hospital", commuteMinutes: 25))
        let plan = LeavePlan(shift: T.shift(location: "St. Mary's hospital, 3rd floor"), settings: settings)
        #expect(plan.place.name == "Hospital")
        #expect(!plan.usedDefaultPlace)
        #expect(plan.leave == T.at("2026-12-18 06:35"))
    }

    @Test func spansDaylightSavingInRealMinutes() {
        // Clocks go forward at 2:00 on 2027-03-14 in Chicago. A 4:00 shift with
        // 3 h of prep: leave 3:50 CDT, get ready 3 real hours earlier, which is
        // 23:50 CST the night before (the wall clock skips an hour).
        var settings = T.settings
        settings.prepBufferMinutes = 180
        let plan = LeavePlan(shift: T.shift(start: "2027-03-14 04:00"), settings: settings)
        #expect(plan.leave == T.at("2027-03-14 03:50"))
        #expect(plan.leave.timeIntervalSince(plan.getReady) == 180 * 60)
        #expect(plan.getReady == T.at("2027-03-13 23:50"))
    }
}

struct PlaceMatcherTests {
    private var settings: CueSettings {
        var settings = T.settings
        settings.places += [
            Place(name: "Clinic", commuteMinutes: 15),
            Place(name: "North Clinic", commuteMinutes: 30),
            Place(name: "   ", commuteMinutes: 99),
        ]
        return settings
    }

    @Test func caseInsensitiveMatch() {
        let match = PlaceMatcher.match(location: "the CLINIC on 5th", settings: settings)
        #expect(match.place.name == "Clinic" && !match.usedDefault)
    }

    @Test func longestNameWins() {
        #expect(PlaceMatcher.match(location: "North Clinic", settings: settings).place.name == "North Clinic")
    }

    @Test func defaultPlaceIsMatchedByNameToo() {
        let match = PlaceMatcher.match(location: "work", settings: settings)
        #expect(match.place.name == "Work" && !match.usedDefault)
    }

    @Test(arguments: [nil, "", "Somewhere else", "   "] as [String?])
    func fallsBackToDefault(_ location: String?) {
        let match = PlaceMatcher.match(location: location, settings: settings)
        #expect(match.place.id == settings.defaultPlaceID)
        #expect(match.usedDefault)
    }
}
