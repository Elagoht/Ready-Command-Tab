import CommandTabCore
import Foundation
import Observation

@Observable
final class SettingsStore {
    private static let key = "settings"

    var settings: SwitcherSettings {
        didSet {
            guard settings != oldValue else { return }
            if let data = try? settings.encoded() { UserDefaults.standard.set(data, forKey: Self.key) }
            onChange(settings)
        }
    }

    @ObservationIgnored var onChange: (SwitcherSettings) -> Void = { _ in }

    init() {
        settings = SwitcherSettings(saved: UserDefaults.standard.data(forKey: Self.key))
    }
}
