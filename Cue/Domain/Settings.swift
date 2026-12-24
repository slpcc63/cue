import Foundation

/// A saved place with a fixed commute (Shannon walks or bikes; no live traffic).
public struct Place: Codable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public var name: String
    public var commuteMinutes: Int

    public init(id: UUID = UUID(), name: String, commuteMinutes: Int) {
        self.id = id
        self.name = name
        self.commuteMinutes = commuteMinutes
    }
}

/// Everything Shannon sets in Settings. Stored on the phone only.
public struct CueSettings: Codable, Equatable, Sendable {
    public static let defaultPrepBufferMinutes = 45
    public static let defaultWakeRunwayMinutes = 10
    public static let defaultCommuteMinutes = 10
    public static let firstPlaceName = "Work"
    /// Allowed range for commute, prep buffer and wake-up runway.
    public static let minuteRange = 0...240

    /// The EventKit calendar whose timed events are shifts. `nil` until picked.
    public var shiftCalendarID: String?
    public var places: [Place]
    public var defaultPlaceID: UUID
    public var prepBufferMinutes: Int
    public var wakeRunwayMinutes: Int

    public init(
        shiftCalendarID: String? = nil, places: [Place], defaultPlaceID: UUID,
        prepBufferMinutes: Int = defaultPrepBufferMinutes,
        wakeRunwayMinutes: Int = defaultWakeRunwayMinutes
    ) {
        self.shiftCalendarID = shiftCalendarID
        self.places = places
        self.defaultPlaceID = defaultPlaceID
        self.prepBufferMinutes = prepBufferMinutes
        self.wakeRunwayMinutes = wakeRunwayMinutes
    }

    /// First launch: one "Work" place, 10 min commute, as the default place.
    public static func firstLaunch(placeID: UUID = UUID()) -> CueSettings {
        CueSettings(
            places: [Place(id: placeID, name: firstPlaceName, commuteMinutes: defaultCommuteMinutes)],
            defaultPlaceID: placeID)
    }

    /// The default place. `normalized()` guarantees it exists.
    public var defaultPlace: Place {
        places.first { $0.id == defaultPlaceID } ?? places.first
            ?? Place(id: defaultPlaceID, name: Self.firstPlaceName, commuteMinutes: Self.defaultCommuteMinutes)
    }

    /// Repairs anything out of range: at least one place, a default that exists,
    /// minutes within `minuteRange`, no empty calendar ID.
    public func normalized() -> CueSettings {
        var copy = self
        if copy.places.isEmpty {
            copy.places = [
                Place(id: defaultPlaceID, name: Self.firstPlaceName, commuteMinutes: Self.defaultCommuteMinutes)
            ]
        }
        if !copy.places.contains(where: { $0.id == copy.defaultPlaceID }) {
            copy.defaultPlaceID = copy.places[0].id
        }
        for index in copy.places.indices {
            copy.places[index].commuteMinutes = Self.clamp(copy.places[index].commuteMinutes)
        }
        copy.prepBufferMinutes = Self.clamp(copy.prepBufferMinutes)
        copy.wakeRunwayMinutes = Self.clamp(copy.wakeRunwayMinutes)
        if copy.shiftCalendarID?.isEmpty == true { copy.shiftCalendarID = nil }
        return copy
    }

    private static func clamp(_ minutes: Int) -> Int {
        min(max(minutes, minuteRange.lowerBound), minuteRange.upperBound)
    }

    private enum CodingKeys: String, CodingKey {
        case shiftCalendarID, places, defaultPlaceID, prepBufferMinutes, wakeRunwayMinutes
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = CueSettings.firstLaunch()
        shiftCalendarID = try values.decodeIfPresent(String.self, forKey: .shiftCalendarID)
        places = try values.decodeIfPresent([Place].self, forKey: .places) ?? fallback.places
        defaultPlaceID =
            try values.decodeIfPresent(UUID.self, forKey: .defaultPlaceID) ?? places.first?.id
            ?? fallback.defaultPlaceID
        prepBufferMinutes =
            try values.decodeIfPresent(Int.self, forKey: .prepBufferMinutes) ?? Self.defaultPrepBufferMinutes
        wakeRunwayMinutes =
            try values.decodeIfPresent(Int.self, forKey: .wakeRunwayMinutes) ?? Self.defaultWakeRunwayMinutes
    }
}

/// Settings storage. The app uses a phone-only implementation (no accounts, no cloud).
public protocol SettingsRepository: AnyObject {
    /// Returns saved settings, creating and saving first-launch settings if there are none.
    func load() -> CueSettings
    func save(_ settings: CueSettings) throws
}

/// Which place a shift uses, and why.
public struct PlaceMatch: Equatable, Sendable {
    public let place: Place
    /// True when no saved place's name was in the event's location, so the default was used.
    public let usedDefault: Bool
}

public enum PlaceMatcher {
    /// A shift uses a saved place when its location text contains that place's name
    /// (case-insensitive). If several match, the longest name wins. Otherwise the
    /// default place is used.
    public static func match(location: String?, settings: CueSettings) -> PlaceMatch {
        let settings = settings.normalized()
        let text = location ?? ""
        let candidates = settings.places.filter { place in
            let name = place.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return !name.isEmpty && text.range(of: name, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
        func key(_ place: Place) -> (Int, String, String) {
            let name = place.name.trimmingCharacters(in: .whitespacesAndNewlines)
            return (-name.count, name.lowercased(), place.id.uuidString)
        }
        let best = candidates.min { key($0) < key($1) }
        if let best { return PlaceMatch(place: best, usedDefault: false) }
        return PlaceMatch(place: settings.defaultPlace, usedDefault: true)
    }
}
