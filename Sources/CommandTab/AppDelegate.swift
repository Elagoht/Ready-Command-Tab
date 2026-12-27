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
        NSApp.mainMenu = makeMenu()
        statusItem = StatusItem { [weak self] in self?.showSettings() }
        Localizer.shared.onChange = { [weak self] in
            guard let self else { return }
            NSApp.mainMenu = self.makeMenu()
            self.statusItem?.updateMenu()
        }
        controller.settings = store.settings
        controller.onClosedWithoutKey = { [weak self] in self?.tap.close() }
        controller.onCheckModifiers = { [weak self] in self?.tap.checkModifiers() }
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            workspace.addObserver(self, selector: #selector(sessionInterrupted), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(sessionInterrupted), name: .init("com.apple.screenIsLocked"), object: nil)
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

    @objc private func sessionInterrupted() { controller.dismiss() }

    func applicationDidBecomeActive(_ notification: Notification) {
        // The open panel can also count as becoming active, so do nothing in the usual case.
        if !tap.isRunning { _ = start() }
    }

    /// Matches the tap to the Accessibility permission. Returns false while the permission is missing.
    private func start() -> Bool {
        guard AXIsProcessTrusted() else {
            controller.dismiss()
            tap.stop()
            return false
        }
        if tap.isRunning { return true }
        guard tap.start() else { return false }
        tracker.start()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.controller.prewarm() }
        return true
    }

    @objc private func permissionsChanged() {
        // The new value becomes readable some time after the notification.
        for delay in [0.3, 1, 3] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                guard let self else { return }
                self.status.refresh()
                _ = self.start()
            }
        }
    }

    private func showSettings() {
        status.refresh()
        // While settings is open this is an ordinary app: in the Dock, with a menu, and in its own switcher.
        NSApp.setActivationPolicy(.regular)
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(store: store, status: status, tap: tap)))
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.title = L("General") // Replaced by the page title as soon as a page is chosen.
            window.toolbarStyle = .unified
            window.titlebarSeparatorStyle = .automatic
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.setContentSize(NSSize(width: 740, height: 520))
            window.contentMinSize = NSSize(width: 660, height: 420)
            window.center()
            settingsWindow = window
        }
        settingsWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // macOS may refuse to activate an app that was not clicked, which would leave the window behind others.
        if let window = settingsWindow, !NSApp.isActive {
            _ = PrivateAPI.bringForward(pid: getpid(), window: CGWindowID(window.windowNumber))
        }
        if tap.isRunning { tracker.addSelf() }
    }

    private func makeMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [NSMenuItem]) {
            let holder = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            let menu = NSMenu(title: title)
            items.forEach(menu.addItem)
            holder.submenu = menu
            main.addItem(holder)
        }
        submenu("CommandTab", [
            NSMenuItem(title: L("Hide CommandTab"), action: #selector(NSApplication.hide), keyEquivalent: "h"),
            .separator(),
            NSMenuItem(title: L("Quit CommandTab"), action: #selector(NSApplication.terminate), keyEquivalent: "q"),
        ])
        submenu(L("Window"), [
            NSMenuItem(title: L("Close"), action: #selector(NSWindow.performClose), keyEquivalent: "w"),
            NSMenuItem(title: L("Minimize"), action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m"),
        ])
        return main
    }

    func windowWillClose(_ notification: Notification) {
        tap.record(nil)
        settingsWindow = nil
        NSApp.setActivationPolicy(.accessory)
    }
}
