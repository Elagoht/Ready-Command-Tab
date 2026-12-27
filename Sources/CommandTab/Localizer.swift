import Foundation
import Observation

/// The text in the chosen language. `english` is also the key in Resources/Localization.
func L(_ english: String) -> String { Localizer.shared.text(english) }

/// Finds texts in the app's language, which can change while the app runs.
@Observable
final class Localizer {
    static let shared = Localizer()

    /// macOS keeps the language chosen for one app under this key, also when it is chosen in System Settings.
    private static let key = "AppleLanguages"

    /// The languages the app has, by their own names.
    let languages: [(code: String, name: String)]
    /// The chosen language, or nil to follow the system.
    private(set) var choice: String?
    @ObservationIgnored var onChange: () -> Void = {}
    private var bundle = Bundle.main

    private init() {
        // English comes first because it is used when none of the user's languages is available.
        let codes = Bundle.main.localizations.filter { $0 != "Base" && $0 != "en" }
        languages = (["en"] + codes).map { code in
            let locale = Locale(identifier: code)
            let name = locale.localizedString(forIdentifier: code) ?? code
            return (code, name.prefix(1).uppercased(with: locale) + name.dropFirst())
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        let saved = Bundle.main.bundleIdentifier.flatMap { UserDefaults.standard.persistentDomain(forName: $0)?[Self.key] as? [String] }
        choice = saved.map(match)
        load()
    }

    func choose(_ code: String?) {
        guard code != choice else { return }
        choice = code
        if let code { UserDefaults.standard.set([code], forKey: Self.key) } else { UserDefaults.standard.removeObject(forKey: Self.key) }
        load()
        onChange()
    }

    func text(_ english: String) -> String { bundle.localizedString(forKey: english, value: english, table: nil) }

    private func load() {
        let system = CFPreferencesCopyValue(Self.key as CFString, kCFPreferencesAnyApplication, kCFPreferencesCurrentUser, kCFPreferencesAnyHost) as? [String]
        let code = choice ?? match(system ?? [])
        bundle = Bundle.main.path(forResource: code, ofType: "lproj").flatMap(Bundle.init(path:)) ?? .main
    }

    private func match(_ preferred: [String]) -> String {
        let codes = ["en"] + languages.map(\.code).filter { $0 != "en" }
        return Bundle.preferredLocalizations(from: codes, forPreferences: preferred).first ?? "en"
    }
}
