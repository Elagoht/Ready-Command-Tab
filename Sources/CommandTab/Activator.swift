import AppKit
import CommandTabCore

/// Brings the chosen item to the front.
struct Activator {
    let tracker: WindowTracker

    func activate(_ item: Item, mode: Mode) {
        switch item {
        case .window(let window): activate(window)
        case .app(let app): mode == .apps ? activateAll(app) : reopen(app.pid)
        }
    }

    private func activate(_ window: WindowInfo) {
        if window.pid == getpid() { return activateOwn(window) }
        guard let running = tracker.running(window.pid) else { return }
        tracker.markFocused(pid: window.pid, window: window.id)
        if running.isHidden { running.unhide() }
        guard let element = tracker.element(of: window.id) else {
            // The app cannot raise the window itself yet. Bringing it forward by window would then stay on
            // this Space, and would also keep a plain activation from leaving it.
            tracker.raiseWhenKnown(window.id)
            if !window.isOnVisibleSpace, running.activate() { return }
            _ = PrivateAPI.bringForward(pid: window.pid, window: window.id)
            return
        }
        if !PrivateAPI.bringForward(pid: window.pid, window: window.id) { leaveGame(for: running, window: window.id) }
        let isMinimized = window.isMinimized
        tracker.perform(on: window.pid) {
            if isMinimized { element.set(kAXMinimizedAttribute, false) }
            element.bringToFront()
        }
    }

    /// A game that has taken over the display blocks every switch until it is hidden.
    private func leaveGame(for running: NSRunningApplication, window: CGWindowID) {
        if let front = NSWorkspace.shared.frontmostApplication, front != running, let screen = NSScreen.main?.frame.size,
           ServerWindow.all()?.contains(where: {
               $0.pid == front.pid && $0.isOnScreen && $0.layer >= Int(CGShieldingWindowLevel()) - 1
                   && $0.size.width >= screen.width && $0.size.height >= screen.height
           }) == true { front.hide() }
        running.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { _ = PrivateAPI.bringForward(pid: running.pid, window: window) }
    }

    private func activateOwn(_ info: WindowInfo) {
        guard let window = NSApp.windows.first(where: { $0.windowNumber == Int(info.id) }) else { return }
        tracker.markFocused(pid: info.pid, window: info.id)
        NSApp.unhide(nil)
        if window.isMiniaturized { window.deminiaturize(nil) }
        _ = PrivateAPI.bringForward(pid: info.pid, window: info.id)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    private func activateAll(_ app: AppInfo) {
        guard let running = tracker.running(app.pid) else { return }
        let windows = tracker.snapshot().windows.filter { $0.pid == app.pid }.sorted { $0.lastFocus > $1.lastFocus }
        guard let latest = windows.first else { return reopen(app.pid) }
        if windows.allSatisfy(\.isMinimized) || app.pid == getpid() { return activate(latest) }
        tracker.markFocused(pid: app.pid, window: nil)
        if running.isHidden { running.unhide() }
        if !PrivateAPI.bringForward(pid: app.pid, window: nil) { running.activate(options: .activateAllWindows) }
    }

    /// Not every running program can be opened again: a bare program would start in Terminal, and Steam runs
    /// from a folder that macOS calls damaged. The installed app with the same identifier is right for those.
    private func appURL(of running: NSRunningApplication) -> URL? {
        guard let id = running.bundleIdentifier, let url = running.bundleURL else { return nil }
        if url.pathExtension == "app" { return url }
        return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).first { $0.pathExtension == "app" }
    }

    /// Same as clicking the app in the Dock: asks it to open a window.
    private func reopen(_ pid: pid_t) {
        guard let running = tracker.running(pid) else { return }
        tracker.markFocused(pid: pid, window: nil)
        guard let url = appURL(of: running) else {
            running.activate()
            return
        }
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
