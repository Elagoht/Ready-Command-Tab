import Testing
@testable import CommandTabCore

@Suite struct ListedAppsTests {
    private func app(_ pid: Int32, _ name: String, _ bundleID: String?, regular: Bool, active: UInt64 = 0) -> AppCandidate {
        AppCandidate(info: AppInfo(pid: pid, name: name, isHidden: false, lastActive: active), bundleID: bundleID, isRegular: regular)
    }

    @Test func backgroundAppIsListedOnlyWithAWindow() {
        let apps = [app(1, "Notes", "com.apple.Notes", regular: true), app(2, "Menu tool", "org.tool", regular: false)]
        #expect(listedApps(apps, pidsWithWindows: []).map(\.pid) == [1])
        #expect(listedApps(apps, pidsWithWindows: [2]).map(\.pid) == [1, 2])
    }

    @Test func helperWithAWindowStandsInForItsApp() {
        let apps = [app(-1, "Steam", "com.valvesoftware.steam", regular: true, active: 9),
                    app(2, "Steam Helper", "com.valvesoftware.steam.helper", regular: false, active: 4)]
        let listed = listedApps(apps, pidsWithWindows: [2])
        #expect(listed == [AppInfo(pid: 2, name: "Steam", isHidden: false, lastActive: 9)])
        #expect(listedApps(apps, pidsWithWindows: []).map(\.name) == ["Steam"])
        #expect(listedApps(apps, pidsWithWindows: []).map(\.pid) == [-1])
    }

    @Test func appWithItsOwnWindowStaysNextToItsHelper() {
        let apps = [app(1, "Editor", "org.editor", regular: true), app(2, "Editor Helper", "org.editor.helper", regular: false)]
        #expect(listedApps(apps, pidsWithWindows: [1, 2]).map(\.pid) == [1, 2])
    }

    @Test func ownerNeedsAWholeMatchingIdentifier() {
        let apps = [app(1, "Steam", "com.valve.steam", regular: true), app(2, "Steam", "com.valve.steam.helper", regular: true),
                    app(3, "Other", "com.valve.steamlink", regular: false), app(4, "Unnamed", nil, regular: false),
                    app(5, "Renderer", "com.valve.steam.helper.gpu", regular: false)]
        #expect(owner(of: apps[2], in: apps) == nil)
        #expect(owner(of: apps[3], in: apps) == nil)
        #expect(owner(of: apps[1], in: apps) == nil) // An ordinary app speaks for itself.
        #expect(owner(of: apps[4], in: apps)?.info.pid == 2) // The closest one.
    }
}
