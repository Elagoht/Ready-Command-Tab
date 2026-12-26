import Testing
@testable import CommandTabCore

private func window(_ id: UInt32, pid: Int32, focus: UInt64, minimized: Bool = false, visible: Bool = true) -> WindowInfo {
    WindowInfo(id: id, pid: pid, title: "w\(id)", isMinimized: minimized, isOnVisibleSpace: visible, lastFocus: focus)
}

private func app(_ pid: Int32, active: UInt64, hidden: Bool = false) -> AppInfo {
    AppInfo(pid: pid, name: "a\(pid)", isHidden: hidden, lastActive: active)
}

/// "w3" for windows, "a3" for apps, in list order.
private func names(_ items: [Item]) -> [String] {
    items.map { item in
        switch item {
        case .window(let window): "w\(window.id)"
        case .app(let app): "a\(app.pid)"
        }
    }
}

@Suite struct SwitcherListTests {
    // App 3 has no window and was used between windows 1 and 2.
    let windows = [window(1, pid: 1, focus: 10), window(2, pid: 2, focus: 30)]
    let apps = [app(1, active: 10), app(2, active: 30), app(3, active: 20)]

    private func list(_ mode: Mode, _ settings: SwitcherSettings = .init(), windows: [WindowInfo]? = nil, apps: [AppInfo]? = nil, front: Int32? = 2) -> [String] {
        names(buildList(mode: mode, windows: windows ?? self.windows, apps: apps ?? self.apps, frontmost: front, settings: settings))
    }

    @Test func windowModeIsMostRecentFirstWithoutWindowlessAppsByDefault() {
        #expect(list(.windows) == ["w2", "w1"])
    }

    @Test func appModeShowsWindowlessAppsByRecencyByDefault() {
        #expect(list(.apps) == ["a2", "a3", "a1"])
    }

    @Test(arguments: [(Placement.hide, ["w2", "w1"]), (.recent, ["w2", "a3", "w1"]), (.end, ["w2", "w1", "a3"])])
    func windowlessPlacementInWindowMode(placement: Placement, expected: [String]) {
        var settings = SwitcherSettings()
        settings.windowlessInWindowMode = placement
        #expect(list(.windows, settings) == expected)
    }

    @Test(arguments: [(Placement.hide, ["a2", "a1"]), (.recent, ["a2", "a3", "a1"]), (.end, ["a2", "a1", "a3"])])
    func windowlessPlacementInAppMode(placement: Placement, expected: [String]) {
        var settings = SwitcherSettings()
        settings.windowlessInAppMode = placement
        #expect(list(.apps, settings) == expected)
    }

    @Test func appWhoseWindowsAreFilteredBySpaceIsNotWindowless() {
        var settings = SwitcherSettings()
        settings.spaces = .visible
        settings.windowlessInWindowMode = .recent
        let windows = [window(1, pid: 1, focus: 10, visible: false), window(2, pid: 2, focus: 30)]
        #expect(list(.windows, settings, windows: windows) == ["w2", "a3"])
    }

    @Test func allSpacesAreListedByDefault() {
        #expect(list(.windows, windows: [window(1, pid: 1, focus: 10, visible: false), window(2, pid: 2, focus: 5)]) == ["w1", "w2"])
    }

    @Test(arguments: [(Placement.hide, ["w1"]), (.recent, ["w2", "w1"]), (.end, ["w1", "w2"])])
    func minimizedPlacement(placement: Placement, expected: [String]) {
        var settings = SwitcherSettings()
        settings.minimized = placement
        let windows = [window(1, pid: 1, focus: 10), window(2, pid: 2, focus: 30, minimized: true)]
        #expect(list(.windows, settings, windows: windows) == expected)
    }

    @Test(arguments: [(Placement.hide, ["w1"]), (.recent, ["w2", "w1"]), (.end, ["w1", "w2"])])
    func hiddenAppPlacement(placement: Placement, expected: [String]) {
        var settings = SwitcherSettings()
        settings.hidden = placement
        #expect(list(.windows, settings, apps: [app(1, active: 10), app(2, active: 30, hidden: true)]) == expected)
    }

    @Test func hidingEitherStateWinsForAMinimizedWindowOfAHiddenApp() {
        var settings = SwitcherSettings()
        settings.minimized = .recent
        settings.hidden = .hide
        let result = list(.windows, settings, windows: [window(1, pid: 1, focus: 10, minimized: true)], apps: [app(1, active: 1, hidden: true)])
        #expect(result == [])
    }

    @Test func appModeIgnoresMinimizedHiddenAndSpaceSettings() {
        var settings = SwitcherSettings()
        settings.minimized = .hide
        settings.hidden = .hide
        settings.spaces = .visible
        let windows = [window(1, pid: 1, focus: 10, minimized: true, visible: false)]
        #expect(list(.apps, settings, windows: windows, apps: [app(1, active: 10, hidden: true)]) == ["a1"])
    }

    @Test func neverFocusedItemsKeepAFixedOrder() {
        let windows = [window(3, pid: 1, focus: 0), window(7, pid: 1, focus: 0), window(5, pid: 1, focus: 0), window(1, pid: 1, focus: 4)]
        #expect(list(.windows, windows: windows) == ["w1", "w7", "w5", "w3"])
        #expect(list(.windows, windows: windows.reversed()) == ["w1", "w7", "w5", "w3"])
    }

    @Test func activeAppModeListsOnlyTheFrontmostAppsWindows() {
        let windows = [window(1, pid: 1, focus: 10), window(2, pid: 2, focus: 30), window(3, pid: 1, focus: 20)]
        #expect(list(.activeApp, windows: windows, front: 1) == ["w3", "w1"])
        #expect(list(.activeApp, windows: windows, front: nil) == [])
    }
}
