import CueDomain
import Foundation

/// Stores Cue's settings as JSON in UserDefaults, on the phone only.
public final class UserDefaultsSettingsRepository: SettingsRepository {
    public static let key = "cue.settings.v1"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> CueSettings {
        if let data = defaults.data(forKey: Self.key),
            let settings = try? JSONDecoder().decode(CueSettings.self, from: data)
        {
            return settings.normalized()
        }
        // First launch: create "Work" (10 min commute) and keep it, so its identity is stable.
        let settings = CueSettings.firstLaunch()
        try? save(settings)
        return settings
    }

    public func save(_ settings: CueSettings) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        defaults.set(try encoder.encode(settings.normalized()), forKey: Self.key)
    }
}
