import Foundation

/// Where Cue gets "now". Every time-based rule takes its time from a clock,
/// so tests and simulator checks can inject any moment without waiting.
public protocol CueClock: Sendable {
    func now() -> Date
}

/// The phone's real clock.
public struct SystemClock: CueClock {
    public init() {}
    public func now() -> Date { Date() }
}

/// A clock that always reads the same moment. Used by tests.
public struct FixedClock: CueClock {
    public var date: Date
    public init(_ date: Date) { self.date = date }
    public func now() -> Date { date }
}

/// A clock that runs at normal speed but starts from a chosen moment.
/// Used for simulator checks, so countdowns still tick.
public struct OffsetClock: CueClock {
    public let offset: TimeInterval
    public init(startingAt start: Date, from realNow: Date = Date()) {
        offset = start.timeIntervalSince(realNow)
    }
    public func now() -> Date { Date().addingTimeInterval(offset) }
}
