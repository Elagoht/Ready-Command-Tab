import AppKit
import CommandTabCore
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let store = SettingsStore()
    private let status = SystemStatus()
    private let tracker = WindowTracker()
    private lazy var controller = SwitcherController(tracker: tracker)
    private lazy var tap = EventTap(settings: store.settings) { [weak self] in self?.controller.handle($0) }
    private var statusItem: StatusItem?
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = StatusItem { [weak self] in self?.showSettings() }
        controller.settings = store.settings
        controller.onClosedByMouse = { [weak self] in self?.tap.close() }
        store.onChange = { [weak self] settings in
            self?.controller.settings = settings
            self?.tap.setSettings(settings)
        }
        // Posted whenever any app's Accessibility permission changes.
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(permissionsChanged), name: .init("com.apple.accessibility.api"), object: nil)
        if !start() {
            showSettings()
            status.requestAccessibility()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    /// Returns false while the Accessibility permission is missing.
    private func start() -> Bool {
        guard AXIsProcessTrusted(), tap.start() else { return false }
        tracker.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.controller.prewarm() }
        return true
    }

    @objc private func permissionsChanged() {
        // The new value becomes readable shortly after the notification.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.status.refresh()
            _ = self.start()
        }
    }

    private func showSettings() {
        status.refresh()
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, status: status, tap: tap)))
            window.title = "CommandTab Ayarları"
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            settingsWindow = window
        }
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        tap.record(nil)
        settingsWindow = nil
    }
}
