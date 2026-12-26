import AppKit

/// The menu bar icon.
final class StatusItem: NSObject {
    static let visibleKey = "showsMenuIcon"

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let openSettings: () -> Void
    private var observer: NSObjectProtocol?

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
        if item.isVisible != isVisible { item.isVisible = isVisible }
    }

    @objc private func showSettings() { openSettings() }
}
