import Foundation

/// The two notifications each shift gets in M1.
public enum CueNotificationKind: String, Codable, Sendable, CaseIterable {
    case getReady = "get-ready"
    case leave
}

/// One notification Cue wants on the phone. Its identifier is built from the
/// shift identity plus its kind, so it is stable across refreshes: a moved shift
/// replaces only its own notifications, and a deleted shift removes them.
public struct CueNotification: Codable, Hashable, Sendable, Identifiable {
    /// Every Cue notification identifier starts with this. Nothing else is touched.
    public static let identifierPrefix = "cue.shift."

    public let id: String
    public let shiftID: String
    public let kind: CueNotificationKind
    public let title: String
    public let body: String
    /// Whole seconds, so a value read back from the system compares equal.
    public let date: Date

    public init(shiftID: String, kind: CueNotificationKind, title: String, body: String, date: Date) {
        id = Self.identifier(shiftID: shiftID, kind: kind)
        self.shiftID = shiftID
        self.kind = kind
        self.title = title
        self.body = body
        self.date = Date(timeIntervalSince1970: floor(date.timeIntervalSince1970))
    }

    public static func identifier(shiftID: String, kind: CueNotificationKind) -> String {
        "\(identifierPrefix)\(shiftID).\(kind.rawValue)"
    }
}

/// Builds the full desired set of notifications before anything touches the system.
public enum NotificationPlanner {
    /// iOS keeps at most 64 pending notifications per app; the soonest are kept.
    public static let systemLimit = 64

    public static func desired(for plans: [LeavePlan], now: Date, text: TimeText) -> [CueNotification] {
        var result: [CueNotification] = []
        for plan in plans {
            let start = text.time(plan.shift.start)
            let candidates = [
                CueNotification(
                    shiftID: plan.shift.id, kind: .getReady, title: "Start getting ready",
                    body: "Leave at \(text.time(plan.leave)) for your \(start) shift.", date: plan.getReady),
                CueNotification(
                    shiftID: plan.shift.id, kind: .leave, title: "Leave now",
                    body: "Your shift starts at \(start).", date: plan.leave),
            ]
            // Never schedule a time that has already passed.
            result += candidates.filter { $0.date > now }
        }
        var seen = Set<String>()
        return
            result
            .filter { seen.insert($0.id).inserted }
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            .prefix(systemLimit)
            .map { $0 }
    }
}
