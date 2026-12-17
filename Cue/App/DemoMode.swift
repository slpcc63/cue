#if DEBUG
    import CueDomain
    import CuePersistence
    import Foundation

    /// Simulator checks only (Debug builds). Launch arguments:
    ///
    ///     -CueDemoNow "2026-12-18 06:32"     injected clock (runs forward from there)
    ///     -CueDemoShift "2026-12-18 07:00"   one fake shift in "Work Shifts"
    ///     -CueDemoReading noAccess|denied|noCalendar|missing|none
    ///
    /// Settings live in a separate store so demo runs never touch real ones.
    struct DemoMode {
        let clock: any CueClock
        let source: DemoShiftSource
        let repository: UserDefaultsSettingsRepository

        @MainActor static func fromLaunchArguments(_ defaults: UserDefaults = .standard) -> DemoMode? {
            guard let nowText = defaults.string(forKey: "CueDemoNow"), let now = parse(nowText) else { return nil }
            let shiftStart = defaults.string(forKey: "CueDemoShift").flatMap(parse)
            let reading = defaults.string(forKey: "CueDemoReading")
            let suite = UserDefaults(suiteName: "cue.demo") ?? .standard
            suite.removePersistentDomain(forName: "cue.demo")
            let repository = UserDefaultsSettingsRepository(defaults: suite)
            var settings = repository.load()
            settings.shiftCalendarID = reading == "noCalendar" ? nil : DemoShiftSource.calendar.id
            try? repository.save(settings)
            return DemoMode(
                clock: OffsetClock(startingAt: now),
                source: DemoShiftSource(shiftStart: shiftStart, mode: reading),
                repository: repository)
        }

        static func parse(_ text: String) -> Date? {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd HH:mm"
            return formatter.date(from: text)
        }
    }

    @MainActor final class DemoShiftSource: ShiftSource {
        static let calendar = CalendarChoice(id: "demo-work-shifts", name: "Work Shifts", account: "Demo")
        let shiftStart: Date?
        let mode: String?

        init(shiftStart: Date?, mode: String?) {
            self.shiftStart = shiftStart
            self.mode = mode
        }

        var access: CalendarAccess {
            switch mode {
            case "noAccess": .notRequested
            case "denied": .denied
            default: .granted
            }
        }

        func requestAccess() async -> CalendarAccess { access }

        func calendars() -> [CalendarChoice] { access == .granted ? [Self.calendar] : [] }

        func read(calendarID: String?, from: Date, through: Date) -> CalendarReading {
            switch access {
            case .notRequested: return .accessNotRequested
            case .denied: return .accessDenied
            case .granted: break
            }
            guard let calendarID else { return .noCalendarPicked }
            if mode == "missing" || calendarID != Self.calendar.id { return .calendarMissing }
            guard mode != "none", let shiftStart else { return .shifts([]) }
            return .shifts([
                Shift(
                    id: "demo-shift", title: "Morning shift", start: shiftStart,
                    end: shiftStart.addingTimeInterval(8 * 3600), location: "Main St",
                    calendarName: Self.calendar.name)
            ])
        }
    }
#endif
