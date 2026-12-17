import Foundation

/// The leave math for one shift (decided for M1):
///
///     leave              = shift start − commute for the shift's place
///     start getting ready = leave − prep buffer
///     wake               = start getting ready − wake-up runway
///
/// Minutes are real elapsed minutes, so daylight-saving changes cannot shift them.
public struct LeavePlan: Equatable, Sendable, Identifiable {
    public let shift: Shift
    public let place: Place
    /// True when the event's location named no saved place, so the default place was used.
    public let usedDefaultPlace: Bool
    public let commuteMinutes: Int
    public let prepBufferMinutes: Int
    public let wakeRunwayMinutes: Int
    public let leave: Date
    public let getReady: Date
    public let wake: Date

    public var id: String { shift.id }

    public init(shift: Shift, settings: CueSettings) {
        let settings = settings.normalized()
        let match = PlaceMatcher.match(location: shift.location, settings: settings)
        self.shift = shift
        place = match.place
        usedDefaultPlace = match.usedDefault
        commuteMinutes = match.place.commuteMinutes
        prepBufferMinutes = settings.prepBufferMinutes
        wakeRunwayMinutes = settings.wakeRunwayMinutes
        leave = shift.start.addingTimeInterval(-Double(commuteMinutes) * 60)
        getReady = leave.addingTimeInterval(-Double(prepBufferMinutes) * 60)
        wake = getReady.addingTimeInterval(-Double(wakeRunwayMinutes) * 60)
    }
}
