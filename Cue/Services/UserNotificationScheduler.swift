import CueDomain
import Foundation
@preconcurrency import UserNotifications

/// Schedules Cue's notifications with iOS. Only identifiers starting with
/// `CueNotification.identifierPrefix` are listed or changed.
@MainActor public final class UserNotificationScheduler: NotificationScheduler {
    private static let payloadKey = "cue"
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func pending() async throws -> [ScheduledNotification] {
        let requests = await center.pendingNotificationRequests()
        return requests.filter { $0.identifier.hasPrefix(CueNotification.identifierPrefix) }.map { request in
            ScheduledNotification(id: request.identifier, notification: Self.readBack(request))
        }
    }

    public func cancel(id: String) async throws {
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.removeDeliveredNotifications(withIdentifiers: [id])
    }

    public func schedule(_ notification: CueNotification) async throws {
        let content = UNMutableNotificationContent()
        content.title = notification.title
        content.body = notification.body
        content.sound = .default
        // Time Sensitive, so a Focus does not hide it (needs the Time Sensitive entitlement).
        content.interruptionLevel = .timeSensitive
        content.threadIdentifier = "cue.shift"
        let payload = try JSONEncoder().encode(notification)
        content.userInfo = [Self.payloadKey: String(decoding: payload, as: UTF8.self)]
        // An absolute moment in UTC, so a time-zone change cannot move it.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var components = calendar.dateComponents(
            [.year, .month, .day, .hour, .minute, .second], from: notification.date)
        components.timeZone = calendar.timeZone
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        try await center.add(UNNotificationRequest(identifier: notification.id, content: content, trigger: trigger))
    }

    /// Rebuilds the notification from what iOS actually holds (title, body, trigger
    /// date), so any difference from the desired one makes it obsolete.
    private static func readBack(_ request: UNNotificationRequest) -> CueNotification? {
        guard let json = request.content.userInfo[payloadKey] as? String,
            let stored = try? JSONDecoder().decode(CueNotification.self, from: Data(json.utf8)),
            let trigger = request.trigger as? UNCalendarNotificationTrigger, !trigger.repeats,
            let date = trigger.nextTriggerDate(),
            request.content.interruptionLevel == .timeSensitive
        else { return nil }
        let actual = CueNotification(
            shiftID: stored.shiftID, kind: stored.kind, title: request.content.title,
            body: request.content.body, date: date)
        return actual.id == request.identifier ? actual : nil
    }
}

/// Notification permission as Settings shows it.
public enum NotificationPermission: Equatable, Sendable {
    case notAsked
    /// `timeSensitive` is false when Shannon turned Time Sensitive off for Cue.
    case allowed(timeSensitive: Bool)
    case denied

    public var canDeliver: Bool {
        if case .allowed = self { return true }
        return false
    }
}

@MainActor public final class NotificationPermissions {
    private let center: UNUserNotificationCenter

    public init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    public func current() async -> NotificationPermission {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            return .notAsked
        case .authorized, .provisional, .ephemeral:
            return .allowed(timeSensitive: settings.timeSensitiveSetting != .disabled)
        default:
            return .denied
        }
    }

    public func request() async -> NotificationPermission {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await current()
    }
}

/// Shows Cue's notifications as banners even while Cue is open.
public final class ForegroundNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    public override init() { super.init() }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
