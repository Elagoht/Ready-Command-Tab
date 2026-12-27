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
        let pid: pid_t
        let element: AXElement
        let queue: DispatchQueue
        var observer: AXObserver?
        var isObserved = false
        var isRegistering = false
        var lastActive: UInt64 = 0
        /// Server windows not worth another search.
        var ignored: Set<CGWindowID> = []
        /// Server windows that turned out not to be real windows.
        var rejected: Set<CGWindowID> = []
        /// Where the next search for windows on other Spaces continues.
        var searchStart: UInt64 = 0
        var searchRounds = 0
        /// Reads in a row that the app was too busy to answer.
        var failedReads = 0
        var isWaitingToRead = false
        /// Too slow to describe its windows, as while Godot imports a project.
        var isBusy = false

        init(_ running: NSRunningApplication) {
            self.running = running
            pid = running.pid
            element = .app(pid)
            queue = DispatchQueue(label: "CommandTab.AX.\(pid)", qos: .userInitiated, target: .global(qos: .userInitiated))
        }
    }

    private struct Window {
        let pid: pid_t
        let element: AXElement
        var title: String
        var isMinimized: Bool
        var size: CGSize
        var lastFocus: UInt64
        var isObserved = false
        /// Whether it was a real, open window when its app was last visible. Hiding an app makes its
        /// background tabs and closed windows look the same as its open ones.
        var wasOpen = true
    }

    private var apps: [pid_t: App] = [:]
    private var windows: [CGWindowID: Window] = [:]
    private var clock: UInt64 = 0
    /// The switch in progress, until its events have arrived.
    private var switching: (pid: pid_t, window: CGWindowID?, started: UInt64)?
    /// Initial stacking order; replaced by real focus times as windows are used.
    private var initialRank: [CGWindowID: UInt64] = [:]
    private var tokens: [NSObjectProtocol] = []
    private var wanted: (window: CGWindowID, until: Date)?
    private var titlesToRead: Set<CGWindowID> = []

    /// A window went away. The panel uses it to drop the tile, the cache to drop the image.
    var onWindowClosed: (CGWindowID) -> Void = { _ in }

    var frontmostPid: pid_t? { NSWorkspace.shared.frontmostApplication?.pid }

    func start() {
        guard tokens.isEmpty else { return }
        let server = (ServerWindow.all() ?? []).filter { $0.layer == 0 }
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
        observe(NSWorkspace.didLaunchApplicationNotification) { if $1.activationPolicy == .regular { $0.add($1) } }
        observe(NSWorkspace.didTerminateApplicationNotification) { $0.remove($1) }
        observe(NSWorkspace.didActivateApplicationNotification) { $0.activated($1) }
        tokens.append(center.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.refreshAll() }
        })

        for running in NSWorkspace.shared.runningApplications where running.activationPolicy == .regular { add(running) }
        addBackgroundApps(server: server, open: PrivateAPI.openWindows())
        for app in apps.values {
            app.lastActive = server.first { $0.pid == app.pid }.flatMap { initialRank[$0.id] } ?? 0
        }
        if let front = frontmostPid { apps[front]?.lastActive = tick() }
    }

    /// The lists as of now. Reads the window server once, never an app.
    func snapshot() -> Snapshot {
        let rows = ServerWindow.all()
        let server = Dictionary((rows ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        if rows != nil {
            for id in windows.keys where server[id] == nil { drop(id) }
        }
        let open = PrivateAPI.openWindows()
        updateOpenState(server: rows ?? [], open: open)
        addBackgroundApps(server: rows ?? [], open: open)
        var infos: [WindowInfo] = []
        var sizes: [CGWindowID: CGSize] = [:]
        for (id, window) in windows {
            let isOnScreen = server[id]?.isOnScreen ?? false
            let isAway = window.isMinimized || apps[window.pid]?.running.isHidden == true
            // Background tabs and closed windows still exist for the system, but not for the user.
            if !window.isMinimized, !window.wasOpen { continue }
            infos.append(WindowInfo(id: id, pid: window.pid, title: window.title, isMinimized: window.isMinimized,
                                    isOnVisibleSpace: isOnScreen || isAway, lastFocus: window.lastFocus))
            sizes[id] = server[id]?.size ?? window.size
        }
        // The window server also knows windows their app cannot describe: those of a busy app, and those on a
        // Space not visited yet, which macOS keeps from us until then.
        for row in rows ?? [] where windows[row.id] == nil && Self.canBeWindow(row) && !row.name.isEmpty && open?.contains(row.id) == true {
            guard let app = apps[row.pid], !app.rejected.contains(row.id), app.running.activationPolicy == .regular else { continue }
            let isUnvisited = app.ignored.contains(row.id) && !row.isOnScreen && row.size.width >= 200 && row.size.height >= 150
            guard isUnvisited || (app.isBusy && !app.ignored.contains(row.id)) else { continue }
            initialRank[row.id] = max(initialRank[row.id] ?? 0, app.lastActive)
            infos.append(WindowInfo(id: row.id, pid: row.pid, title: row.name, isMinimized: false,
                                    isOnVisibleSpace: row.isOnScreen, lastFocus: initialRank[row.id] ?? 0))
            sizes[row.id] = row.size
        }
        return Snapshot(windows: infos, apps: listedApps(candidates, pidsWithWindows: Set(infos.map(\.pid))), sizes: sizes)
    }

    private var candidates: [AppCandidate] {
        apps.map { pid, app in
            AppCandidate(info: AppInfo(pid: pid, name: app.running.localizedName ?? "", isHidden: app.running.isHidden, lastActive: app.lastActive),
                         bundleID: app.running.bundleIdentifier, isRegular: app.running.activationPolicy == .regular)
        }
    }

    /// The app whose name and icon stand for this process: itself, or the app it is a helper of.
    func face(of pid: pid_t) -> NSRunningApplication? {
        guard let app = apps[pid], app.running.activationPolicy != .regular else { return running(pid) }
        let all = candidates
        return all.first { $0.info.pid == pid }.flatMap { owner(of: $0, in: all) }.flatMap { running($0.info.pid) } ?? app.running
    }

    func running(_ pid: pid_t) -> NSRunningApplication? { apps[pid]?.running }

    /// Runs accessibility work for one app in order, off the main thread.
    func perform(on pid: pid_t, _ work: @escaping @Sendable () -> Void) {
        apps[pid]?.queue.async(execute: work)
    }

    func element(of window: CGWindowID) -> AXElement? { windows[window]?.element }

    /// Raises a window as soon as its app describes it, unless that takes too long to still be wanted.
    func raiseWhenKnown(_ window: CGWindowID) { wanted = (window, Date().addingTimeInterval(3)) }

    /// Records a switch right away; the system's own event can arrive after the next key press.
    func markFocused(pid: pid_t, window: CGWindowID?) {
        apps[pid]?.lastActive = tick()
        if let window { windows[window]?.lastFocus = tick() }
        let started = clock
        switching = (pid, window, started)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.settle(started) }
    }

    /// The switch is over: take over what really is in front, in case it failed or the user moved on.
    private func settle(_ started: UInt64) {
        guard switching?.started == started else { return }
        switching = nil
        guard let front = frontmostPid, let app = apps[front] else { return }
        if apps.values.contains(where: { $0.lastActive > app.lastActive }) { app.lastActive = tick() }
        refresh(app)
    }

    /// Late events about the window being left would otherwise put it back on top of the order.
    private func contradictsSwitch(pid: pid_t, window: CGWindowID?) -> Bool {
        guard let switching else { return false }
        if pid != switching.pid { return true }
        guard let window, let target = switching.window else { return false }
        return window != target
    }

    /// Lists this app too while its settings window is open; it is an ordinary app during that time.
    func addSelf() {
        add(.current)
        if let app = apps[getpid()] { refresh(app) }
    }

    // MARK: - Apps

    private func add(_ running: NSRunningApplication) {
        let pid = running.pid
        // This app is listed only while its settings are open, when it is a regular one.
        guard apps[pid] == nil, running.activationPolicy == .regular || (running.activationPolicy == .accessory && pid != getpid()) else { return }
        let app = App(running)
        apps[pid] = app // An app that opens in the background stays last until it is used.
        observe(app, attempt: 0)
    }

    /// Apps without a Dock icon matter only once they show a window, such as Steam's, which belong to its helper.
    private func addBackgroundApps(server: [ServerWindow], open: Set<CGWindowID>?) {
        guard let open else { return }
        let pids = Set(server.filter { apps[$0.pid] == nil && Self.canBeWindow($0) && open.contains($0.id) }.map(\.pid))
        for pid in pids {
            if let running = NSRunningApplication(processIdentifier: pid) { add(running) }
        }
    }

    private static func canBeWindow(_ window: ServerWindow) -> Bool {
        window.layer == 0 && window.size.width >= 100 && window.size.height >= 50
    }

    private func remove(_ running: NSRunningApplication) {
        // A finished process can no longer be looked up, so compare the apps.
        guard let pid = apps.first(where: { $0.value.running == running })?.key, let app = apps.removeValue(forKey: pid) else { return }
        if let observer = app.observer { CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes) }
        for (id, window) in windows where window.pid == pid { drop(id) }
    }

    private func activated(_ running: NSRunningApplication) {
        let pid = running.pid
        add(running) // It may be a background app that is about to show a window.
        guard let app = apps[pid] else { return }
        if !contradictsSwitch(pid: pid, window: nil) { app.lastActive = tick() }
        if !app.isObserved { observe(app, attempt: 0) }
        app.failedReads = 0
        refresh(app)
    }

    private func observe(_ app: App, attempt: Int) {
        guard attempt > 0 || !app.isRegistering else { return }
        app.isRegistering = true
        let pid = app.pid
        if app.observer == nil {
            var observer: AXObserver?
            AXObserverCreate(pid, { _, element, name, info in
                guard let info else { return }
                let tracker = Unmanaged<WindowTracker>.fromOpaque(info).takeUnretainedValue()
                let element = AXElement(raw: element)
                let name = name as String
                MainActor.assumeIsolated { tracker.received(name, element) }
            }, &observer)
            guard let observer else {
                app.isRegistering = false
                return
            }
            CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
            app.observer = observer
        }
        guard let observer = app.observer else { return }
        let registration = Registration(observer: observer, element: app.element, info: Unmanaged.passUnretained(self).toOpaque())
        app.queue.async { [weak self] in
            let ready = registration.add([kAXWindowCreatedNotification, kAXFocusedWindowChangedNotification])
            DispatchQueue.main.async {
                guard let self, let app = self.apps[pid] else { return }
                if ready {
                    app.isObserved = true
                    app.isRegistering = false
                    return self.refresh(app)
                }
                // Apps answer only once they finish launching. After this, using the app tries again.
                guard attempt < 6 else {
                    app.isRegistering = false
                    return
                }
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
        guard let rows = ServerWindow.all() else { return }
        let open = PrivateAPI.openWindows()
        updateOpenState(server: rows, open: open)
        addBackgroundApps(server: rows, open: open)
        let server = Dictionary(grouping: rows, by: \.pid)
        for app in apps.values {
            if !app.isObserved { observe(app, attempt: 0) }
            refresh(app, server: server[app.pid] ?? [], open: open ?? [])
        }
    }

    private func refresh(_ app: App) {
        let pid = app.pid
        guard let rows = ServerWindow.all() else { return }
        let open = PrivateAPI.openWindows()
        updateOpenState(server: rows, open: open)
        refresh(app, server: rows.filter { $0.pid == pid }, open: open ?? [])
    }

    private func updateOpenState(server: [ServerWindow], open: Set<CGWindowID>?) {
        let onScreen = Set(server.filter(\.isOnScreen).map(\.id))
        for (id, window) in windows where !window.isMinimized && apps[window.pid]?.running.isHidden != true {
            windows[id]?.wasOpen = onScreen.contains(id) || open?.contains(id) == true
        }
    }

    /// Reads the app's windows and its focused window; searches other Spaces only for unknown ones.
    private func refresh(_ app: App, server: [ServerWindow], open: Set<CGWindowID>) {
        let pid = app.pid
        let element = app.element
        let known = Set(windows.filter { $0.value.pid == pid }.keys)
        let isHidden = app.running.isHidden
        app.ignored.formIntersection(server.map(\.id))
        app.rejected.formIntersection(server.map(\.id))
        let start = app.searchStart
        let candidates = Set(server.filter { Self.canBeWindow($0) && (isHidden || open.contains($0.id)) }.map(\.id))
            .subtracting(known).subtracting(app.ignored)
        app.queue.async { [weak self] in
            let asked = Date()
            guard let listed = element.windows else {
                DispatchQueue.main.async { self?.readAgain(pid) }
                return
            }
            let isBusy = Date().timeIntervalSince(asked) > 0.1
            var found = listed.compactMap(WindowSnapshot.init)
            var rejected = Set(listed.filter { element in !found.contains { CFEqual($0.element.raw, element.raw) } && WindowSnapshot.isRejected(element) }
                .compactMap(\.windowID))
            let missing = candidates.subtracting(found.map(\.id))
            let search = Self.search(pid: pid, for: missing, from: start)
            found += search.found
            rejected.formUnion(search.rejected)
            let focused = element.element(kAXFocusedWindowAttribute)?.windowID
            let unfound = missing.subtracting(found.map(\.id))
            DispatchQueue.main.async { [found, rejected] in
                guard let self, let app = self.apps[pid] else { return }
                app.failedReads = 0
                app.isBusy = isBusy
                app.rejected.formUnion(rejected)
                self.finishSearch(app, unfound: unfound, stoppedAt: search.stoppedAt)
                for window in found { self.store(window, app) }
                if let focused, self.frontmostPid == pid { self.focus(focused) }
            }
        }
    }

    /// Asks a busy app again, ever less often, for about a minute. Using the app starts over.
    private func readAgain(_ pid: pid_t) {
        guard let app = apps[pid] else { return }
        app.isBusy = true
        guard !app.isWaitingToRead, app.failedReads < 6 else { return }
        app.isWaitingToRead = true
        app.failedReads += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 * pow(2, Double(app.failedReads))) { [weak self] in
            guard let self, let app = self.apps[pid] else { return }
            app.isWaitingToRead = false
            self.refresh(app)
        }
    }

    /// Gives up on windows only after looking everywhere. A search cut short continues soon.
    private func finishSearch(_ app: App, unfound: Set<CGWindowID>, stoppedAt: UInt64?) {
        guard !unfound.isEmpty, let stoppedAt, app.searchRounds < 12 else {
            // A busy app may answer later, so nothing is settled about these windows.
            if stoppedAt == nil || !app.isBusy { app.ignored.formUnion(unfound) }
            app.searchStart = 0
            app.searchRounds = 0
            return
        }
        app.searchStart = stoppedAt
        app.searchRounds += 1
        let pid = app.pid
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            if let self, let app = self.apps[pid] { self.refresh(app) }
        }
    }

    /// `stoppedAt` is nil once the whole range has been covered.
    private nonisolated static func search(pid: pid_t, for missing: Set<CGWindowID>, from start: UInt64) -> (found: [WindowSnapshot], rejected: Set<CGWindowID>, stoppedAt: UInt64?) {
        var missing = missing
        var found: [WindowSnapshot] = []
        var rejected: Set<CGWindowID> = []
        var number = start
        let deadline = Date().addingTimeInterval(0.3)
        while !missing.isEmpty, number < 20_000 {
            if Date() >= deadline { return (found, rejected, number) }
            defer { number += 1 }
            guard let raw = PrivateAPI.element(pid: pid, number: number) else { continue }
            let element = AXElement(raw: raw)
            guard let id = element.windowID, missing.contains(id) else { continue }
            guard let window = Self.enclosingWindow(of: element, id: id) else {
                if WindowSnapshot.isRejected(element) { rejected.insert(id) }
                continue
            }
            missing.remove(id)
            found.append(window)
        }
        return (found, rejected, nil)
    }

    /// The window's own element is often unreachable by number, but its buttons are, and they know their window.
    private nonisolated static func enclosingWindow(of element: AXElement, id: CGWindowID) -> WindowSnapshot? {
        if let window = WindowSnapshot(element) { return window }
        guard let window = element.element(kAXWindowAttribute) ?? element.element(kAXParentAttribute),
              let snapshot = WindowSnapshot(window), snapshot.id == id else { return nil }
        return snapshot
    }

    private func store(_ snapshot: WindowSnapshot, _ app: App) {
        let pid = app.pid
        app.ignored.remove(snapshot.id)
        app.rejected.remove(snapshot.id)
        if let wanted, wanted.window == snapshot.id {
            self.wanted = nil
            if Date() < wanted.until { app.queue.async { snapshot.element.bringToFront() } }
        }
        let old = windows[snapshot.id]
        if old?.isObserved != true, let observer = app.observer {
            let registration = Registration(observer: observer, element: snapshot.element, info: Unmanaged.passUnretained(self).toOpaque())
            let id = snapshot.id
            app.queue.async { [weak self] in
                let added = registration.add([kAXUIElementDestroyedNotification, kAXWindowMiniaturizedNotification,
                                      kAXWindowDeminiaturizedNotification, kAXTitleChangedNotification])
                DispatchQueue.main.async {
                    if added { self?.windows[id]?.isObserved = true }
                }
            }
        }
        windows[snapshot.id] = Window(pid: pid, element: snapshot.element, title: snapshot.title, isMinimized: snapshot.isMinimized, size: snapshot.size,
                                      lastFocus: old?.lastFocus ?? initialRank[snapshot.id] ?? 0,
                                      isObserved: old?.isObserved ?? false, wasOpen: old?.wasOpen ?? true)
    }

    private func drop(_ id: CGWindowID) {
        guard windows.removeValue(forKey: id) != nil else { return }
        initialRank[id] = nil
        onWindowClosed(id)
    }

    private func focus(_ id: CGWindowID) {
        guard let window = windows[id], !contradictsSwitch(pid: window.pid, window: id) else { return }
        // Repeated reports about the same window must not advance it past a newer one.
        if windows.contains(where: { $0.key != id && $0.value.lastFocus >= window.lastFocus }) { windows[id]?.lastFocus = tick() }
    }

    private func received(_ name: String, _ element: AXElement) {
        if name == kAXUIElementDestroyedNotification {
            // A destroyed element no longer knows its window number.
            if let (id, window) = windows.first(where: { CFEqual($0.value.element.raw, element.raw) }) {
                // Some apps keep closed windows; do not find it again.
                apps[window.pid]?.ignored.insert(id)
                apps[window.pid]?.rejected.insert(id)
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
        if name == kAXTitleChangedNotification {
            if let id = windows.first(where: { CFEqual($0.value.element.raw, element.raw) })?.key { readTitle(of: id) }
            return
        }
        guard let pid = element.pid, let app = apps[pid] else { return }
        app.queue.async { [weak self] in
            let window = WindowSnapshot(element)
            DispatchQueue.main.async {
                guard let self, let window, let app = self.apps[pid] else { return }
                self.store(window, app)
                if name == kAXFocusedWindowChangedNotification, self.frontmostPid == pid {
                    self.focus(window.id)
                    // Switching tabs changes which windows count as open.
                    if let rows = ServerWindow.all() { self.updateOpenState(server: rows, open: PrivateAPI.openWindows()) }
                }
            }
        }
    }

    /// Some apps animate their title; read it at most twice a second.
    private func readTitle(of id: CGWindowID) {
        guard titlesToRead.insert(id).inserted else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self else { return }
            self.titlesToRead.remove(id)
            guard let window = self.windows[id] else { return }
            let element = window.element
            self.perform(on: window.pid) { [weak self] in
                guard let title = element.string(kAXTitleAttribute) else { return }
                DispatchQueue.main.async { self?.windows[id]?.title = title }
            }
        }
    }

    private func tick() -> UInt64 {
        clock += 1
        return clock
    }
}
