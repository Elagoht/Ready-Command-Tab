import AppKit

/// The menu bar icon.
final class StatusItem: NSObject {
    static let visibleKey = "showsMenuIcon"

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let openSettings: () -> Void
    private var observer: NSObjectProtocol?
    /// The last value applied. `item.isVisible` still returns the old value while it is being changed.
    private var isShown: Bool?

    init(openSettings: @escaping () -> Void) {
        self.openSettings = openSettings
        super.init()
        UserDefaults.standard.register(defaults: [Self.visibleKey: true])
        item.button?.image = NSImage(systemSymbolName: "rectangle.on.rectangle", accessibilityDescription: "CommandTab")
        let menu = NSMenu()
        menu.addItem(withTitle: "Ayarlar…", action: #selector(showSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "CommandTab'dan Çık", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        item.menu = menu
        updateVisibility()
        observer = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateVisibility() }
        }
    }

    private func updateVisibility() {
        let isVisible = UserDefaults.standard.bool(forKey: Self.visibleKey)
        guard isShown != isVisible else { return }
        // Set first: changing the icon writes to the defaults, which calls this again.
        isShown = isVisible
        item.isVisible = isVisible
    }

    @objc private func showSettings() { openSettings() }
}
