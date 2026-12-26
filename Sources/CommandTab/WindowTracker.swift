import AppKit
import CommandTabCore

/// Keeps the window and app lists current from system events, so opening the switcher reads memory
/// instead of asking every app. All accessibility calls run off the main thread, one queue per app:
/// a frozen app only delays itself.
final class WindowTracker {
    struct Snapshot {
        var windows: [WindowInfo]
        var apps: [AppInfo]
        var sizes: [CGWindowID: CGSize]
    }

    private final class App {
        let running: NSRunningApplication
        let element: AXElement
        let queue: DispatchQueue
        var observer: AXObserver?
        var lastActive: UInt64 = 0
        /// Server windows that turned out not to be real windows.
        var ignored: Set<CGWindowID> = []

        init(_ running: NSRunningApplication) {
            self.running = running
            element = .app(running.processIdentifier)
            queue = DispatchQueue(label: "CommandTab.AX.\(running.processIdentifier)", qos: .userInitiated, target: .global(qos: .userInitiated))
        }
    }

    private struct Window {
        let pid: pid_t
        let element: AXElement
        var title: String
        var isMinimized: Bool
        var size: CGSize
        var lastFocus: UInt64
    }

    private var apps: [pid_t: App] = [:]
    private var windows: [CGWindowID: Window] = [:]
    private var clock: UInt64 = 0
    /// Initial stacking order; replaced by real focus times as windows are used.
    private var initialRank: [CGWindowID: UInt64] = [:]
    private var tokens: [NSObjectProtocol] = []

    /// A window went away. The panel uses it to drop the tile, the cache to drop the image.
    var onWindowClosed: (CGWindowID) -> Void = { _ in }

    var frontmostPid: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    func start() {
        guard tokens.isEmpty else { return }
        let server = ServerWindow.all()
        clock = UInt64(server.count) + 1
        for (index, window) in server.enumerated() { initialRank[window.id] = UInt64(server.count - index) }

        let center = NSWorkspace.shared.notificationCenter
        func observe(_ name: Notification.Name, _ handler: @escaping @MainActor (WindowTracker, NSRunningApplication) -> Void) {
            tokens.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let running = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                MainActor.assumeIsolated {
                    if let self, let running { handler(self, running) }
                }
            })
        }
        observe(NSWorkspace.didLaunchApplicationNotification) { $0.add($1) }
        observe(NSWorkspace.didTerminateApplicationNotification) { $0.remove($1.processIdentifier) }
        observe(NSWorkspace.didActivateApplicationNotification) { $0.activated($1) }
        tokens.append(center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAll() }
        })

        for running in NSWorkspace.shared.runningApplications { add(running) }
        for app in apps.values {
            app.lastActive = server.first { $0.pid == app.running.processIdentifier }.flatMap { initialRank[$0.id] } ?? 0
        }
        if let front = frontmostPid { apps[front]?.lastActive = tick() }
    }

    /// The lists as of now. Reads the window server once, never an app.
    func snapshot() -> Snapshot {
        let server = Dictionary(ServerWindow.all().map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for id in windows.keys where server[id] == nil { drop(id) }
        let open = PrivateAPI.openWindows()
        var infos: [WindowInfo] = []
        var sizes: [CGWindowID: CGSize] = [:]
        for (id, window) in windows {
            let isOnScreen = server[id]?.isOnScreen ?? false
            let isAway = window.isMinimized || apps[window.pid]?.running.isHidden == true
            // Background tabs and closed windows still exist for the system, but not for the user.
            if !isOnScreen, !isAway, open?.contains(id) != true { continue }
            infos.append(WindowInfo(id: id, pid: window.pid, title: window.title, isMinimized: window.isMinimized,
                                    isOnVisibleSpace: isOnScreen || isAway, lastFocus: window.lastFocus))
            sizes[id] = server[id]?.size ?? window.size
        }
        let appInfos = apps.values.map {
            AppInfo(pid: $0.running.processIdentifier, name: $0.running.localizedName ?? "", isHidden: $0.running.isHidden, lastActive: $0.lastActive)
        }
        return Snapshot(windows: infos, apps: appInfos, sizes: sizes)
    }

    func running(_ pid: pid_t) -> NSRunningApplication? { apps[pid]?.running }

    /// Runs accessibility work for one app in order, off the main thread.
    func perform(on pid: pid_t, _ work: @escaping @Sendable () -> Void) {
        apps[pid]?.queue.async(execute: work)
    }

    func element(of window: CGWindowID) -> AXElement? { windows[window]?.element }

    /// Records a switch right away; the system's own event can arrive after the next key press.
    func markFocused(pid: pid_t, window: CGWindowID?) {
        apps[pid]?.lastActive = tick()
        if let window { windows[window]?.lastFocus = tick() }
    }

    // MARK: - Apps

    private func add(_ running: NSRunningApplication) {
        let pid = running.processIdentifier
        guard apps[pid] == nil, running.activationPolicy == .regular, pid != getpid() else { return }
        let app = App(running)
        app.lastActive = tick()
        apps[pid] = app
        observe(app, attempt: 0)
    }

    private func remove(_ pid: pid_t) {
        guard let app = apps.removeValue(forKey: pid) else { return }
        if let observer = app.observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        for (id, window) in windows where window.pid == pid { drop(id) }
    }

    private func activated(_ running: NSRunningApplication) {
        add(running) // It may have been a background app until now.
        guard let app = apps[running.processIdentifier] else { return }
        app.lastActive = tick()
        refresh(app)
    }

    private func observe(_ app: App, attempt: Int) {
        let pid = app.running.processIdentifier
        if app.observer == nil {
            var observer: AXObserver?
            AXObserverCreate(pid, { _, element, name, info in
                guard let info else { return }
                let tracker = Unmanaged<WindowTracker>.fromOpaque(info).takeUnretainedValue()
                let element = AXElement(raw: element)
                let name = name as String
                MainActor.assumeIsolated { tracker.received(name, element) }
            }, &observer)
            guard let observer else { return }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            app.observer = observer
        }
        guard let observer = app.observer else { return }
        let registration = Registration(observer: observer, element: app.element, info: Unmanaged.passUnretained(self).toOpaque())
        app.queue.async { [weak self] in
            let ready = registration.add([kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification])
            DispatchQueue.main.async {
                guard let self, let app = self.apps[pid] else { return }
                if ready { return self.refresh(app) }
                // Apps answer only once they finish launching.
                guard attempt < 6 else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25 * pow(2, Double(attempt))) { [weak self] in
                    if let self, let app = self.apps[pid] { self.observe(app, attempt: attempt + 1) }
                }
            }
        }
    }

    private nonisolated struct Registration: @unchecked Sendable {
        let observer: AXObserver
        let element: AXElement
        let info: UnsafeMutableRawPointer

        func add(_ names: [String]) -> Bool {
            names.allSatisfy { name in
                let result = AXObserverAddNotification(observer, element.raw, name as CFString, info)
                return result == .success || result == .notificationAlreadyRegistered || result == .notificationUnsupported
            }
        }
    }

    // MARK: - Windows

    private func refreshAll() {
        let server = Dictionary(grouping: ServerWindow.all(), by: \.pid)
        for app in apps.values { refresh(app, server: server[app.running.processIdentifier] ?? []) }
    }

    private func refresh(_ app: App) {
        let pid = app.running.processIdentifier
        refresh(app, server: ServerWindow.all().filter { $0.pid == pid })
    }

    /// Reads the app's windows and its focused window; searches other Spaces only for unknown ones.
    private func refresh(_ app: App, server: [ServerWindow]) {
        let pid = app.running.processIdentifier
        let element = app.element
        let known = Set(windows.filter { $0.value.pid == pid }.keys)
        let isHidden = app.running.isHidden
        let open = PrivateAPI.openWindows() ?? []
        let candidates = Set(server.filter { $0.size.width >= 100 && $0.size.height >= 50 && (isHidden || open.contains($0.id)) }.map(\.id))
            .subtracting(known).subtracting(app.ignored)
        app.queue.async { [weak self] in
            guard let listed = element.windows else { return }
            var found = listed.compactMap(WindowSnapshot.init)
            let missing = candidates.subtracting(found.map(\.id))
            found += Self.search(pid: pid, for: missing)
            let focused = element.element(kAXFocusedWindowAttribute)?.windowID
            let ignored = missing.subtracting(found.map(\.id))
            DispatchQueue.main.async { [found] in
                guard let self, let app = self.apps[pid] else { return }
                app.ignored.formUnion(ignored)
                for window in found { self.store(window, app) }
                if let focused, self.frontmostPid == pid { self.focus(focused) }
            }
        }
    }

    private nonisolated static func search(pid: pid_t, for missing: Set<CGWindowID>) -> [WindowSnapshot] {
        var missing = missing
        var found: [WindowSnapshot] = []
        var number: UInt64 = 0
        let deadline = Date().addingTimeInterval(0.3)
        while !missing.isEmpty, number < 5000, Date() < deadline {
            defer { number += 1 }
            guard let raw = PrivateAPI.element(pid: pid, number: number) else { continue }
            let element = AXElement(raw: raw)
            guard let id = element.windowID, missing.contains(id), let window = Self.enclosingWindow(of: element, id: id) else { continue }
            missing.remove(id)
            found.append(window)
        }
        return found
    }

    /// The window's own element is often unreachable by number, but its buttons are, and they know their window.
    private nonisolated static func enclosingWindow(of element: AXElement, id: CGWindowID) -> WindowSnapshot? {
        if let window = WindowSnapshot(element) { return window }
        guard let window = element.element(kAXWindowAttribute) ?? element.element(kAXParentAttribute),
              let snapshot = WindowSnapshot(window), snapshot.id == id else { return nil }
        return snapshot
    }

    private func store(_ snapshot: WindowSnapshot, _ app: App) {
        let pid = app.running.processIdentifier
        app.ignored.remove(snapshot.id)
        if windows[snapshot.id] == nil, let observer = app.observer {
            let registration = Registration(observer: observer, element: snapshot.element, info: Unmanaged.passUnretained(self).toOpaque())
            app.queue.async {
                _ = registration.add([kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification,
                                      kAXWindowDeminiaturizedNotification, kAXTitleChangedNotification])
            }
        }
        windows[snapshot.id] = Window(pid: pid, element: snapshot.element, title: snapshot.title, isMinimized: snapshot.isMinimized, size: snapshot.size,
                                      lastFocus: windows[snapshot.id]?.lastFocus ?? initialRank[snapshot.id] ?? tick())
    }

    private func drop(_ id: CGWindowID) {
        guard windows.removeValue(forKey: id) != nil else { return }
        initialRank[id] = nil
        onWindowClosed(id)
    }

    private func focus(_ id: CGWindowID) {
        windows[id]?.lastFocus = tick()
    }

    private func received(_ name: String, _ element: AXElement) {
        if name == kAXUIElementDestroyedNotification {
            // A destroyed element no longer knows its window number.
            if let (id, window) = windows.first(where: { CFEqual($0.value.element.raw, element.raw) }) {
                apps[window.pid]?.ignored.insert(id) // Some apps keep closed windows; do not find it again.
                drop(id)
            }
            return
        }
        if name == kAXWindowMiniaturizedNotification || name == kAXWindowDeminiaturizedNotification {
            // The window cannot be read during the animation, so trust the event.
            if let id = windows.first(where: { CFEqual($0.value.element.raw, element.raw) })?.key {
                windows[id]?.isMinimized = name == kAXWindowMiniaturizedNotification
            }
            return
        }
        guard let pid = element.pid, let app = apps[pid] else { return }
        app.queue.async { [weak self] in
            let window = WindowSnapshot(element)
            DispatchQueue.main.async {
                guard let self, let window, let app = self.apps[pid] else { return }
                self.store(window, app)
                if name == kAXFocusedWindowChangedNotification, self.frontmostPid == pid { self.focus(window.id) }
            }
        }
    }

    private func tick() -> UInt64 {
        clock += 1
        return clock
    }
}
