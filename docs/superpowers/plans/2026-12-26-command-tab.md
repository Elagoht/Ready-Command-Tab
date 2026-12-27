# CommandTab Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: implement task by task with superpowers:subagent-driven-development or superpowers:executing-plans.

**Goal:** A fast, light, native window switcher with previews that does not capture the screen while its panel is closed.

**Architecture:** The pure logic is in the `CommandTabCore` library and has unit tests. Everything that talks to macOS is in the `CommandTab` app. Events keep the window list current, and the panel draws the list that is ready.

**Tech stack:** Swift 6, AppKit, SwiftUI (settings only), ScreenCaptureKit, Swift Package Manager, Swift Testing.

**Spec:** `docs/superpowers/specs/2026-12-26-command-tab-design.md`

## Global constraints
- macOS 26+, no third-party dependencies, sandbox off, Turkish interface (translated since 2026-12-27).
- The `Any` type is not written in the code. AltTab code (GPLv3) is not copied.
- Panel p95 50 ms. About 0% CPU when idle. Memory under 50 MB, under 70 MB with a full cache.
- Capture starts only after the panel has been visible for 100 ms, at most 4 at a time, 20 MB cache.
- In logic tasks the failing test comes first, then the code. Each task ends with its own commit once `swift test` passes.

## Review focus
- When the selected window closes while the panel is open, the selection moves to a valid neighbour (Task 2).
- When the key is released before the panel is drawn, it still switches to the previous window (Task 3).
- A frozen app does not hold up the panel, its last known information is shown (Task 4).
- When the Screen Recording permission is removed later, icons are used (Task 6).
- When the keyboard changes between ISO and ANSI, the default `"` shortcut stays on the key below Esc (Task 3).

### Task 1: Try the risks (throwaway code, in the scratchpad)
- [ ] Swallow `Cmd+Tab` with a `CGEventTap`. Expected: the system switcher does not open, and returns when the process is killed with `kill -9`.
- [ ] List a window on another Space and bring it forward. Expected: macOS goes to that Space.
- [ ] Send 10 notifications at the exact moment of capture. Expected: all 10 are visible.
- [ ] Measure the opening time and memory of a Liquid Glass panel. Expected: under 50 ms and 50 MB.
- [ ] Write the results in the spec. **If the notification test fails, stop and ask the user.** For the others, use the fallback in the spec.

### Task 2: List logic
Files: `Package.swift`, `Sources/CommandTabCore/{Models,Settings,SwitcherList,Selection}.swift`, `Tests/CommandTabCoreTests/`
- [ ] Types: `WindowInfo(id: UInt32, pid: Int32, title: String, isMinimized: Bool, isOnVisibleSpace: Bool, lastFocus: UInt64)`, `AppInfo(pid: Int32, name: String, isHidden: Bool, lastActive: UInt64)`.
- [ ] Types: `Mode { windows, activeApp, apps }`, `Placement { hide, recent, end }`, `SpaceScope { all, visible }`, `Item { window(WindowInfo), app(AppInfo) }`.
- [ ] `Settings: Codable, Equatable`. Defaults: windowless (window mode) `.hide`, windowless (app mode) `.recent`, minimized `.end`, hidden `.end`, Spaces `.all`, size `.medium`.
- [ ] `buildList(mode: Mode, windows: [WindowInfo], apps: [AppInfo], frontmost: Int32?, settings: Settings) -> [Item]`.
- [ ] Tests: order by recent use; the result of the three placements in both modes; a window on a filtered Space does not make its app windowless; app mode ignores the settings for minimized and hidden windows.
- [ ] `Selection(count: Int)`, `next()`, `previous()`, `remove(at: Int)`. Tests: starts at the second item, wraps at the ends, one item and an empty list, removing the selected item.

### Task 3: Shortcuts
Files: `Sources/CommandTabCore/{Shortcut,SwitcherState}.swift`, `Sources/CommandTab/EventTap.swift`
- [ ] `Shortcut(keyCode: UInt16, modifiers: Modifiers)` and `defaultShortcuts(isISO: Bool) -> [Mode: Shortcut]`.
- [ ] `SwitcherState.handle(_ event: KeyEvent) -> (action: SwitcherAction?, swallow: Bool)`. Actions: `open(Mode)`, `next`, `previous`, `confirm`, `cancel`.
- [ ] Tests: a shortcut that is not assigned or is turned off is not swallowed; `Shift` goes back; `Esc` cancels; a quick release gives `confirm`; ISO and ANSI defaults.
- [ ] `EventTap` turns itself on again when the system disables it. `Scripts/build-app.sh` produces a signed `build/CommandTab.app`.

### Task 4: Tracking windows and bringing them forward
Files: `Sources/CommandTab/{PrivateAPI,WindowTracker,Activator}.swift`
- [ ] `WindowTracker` keeps the `windows` and `apps` lists with `NSWorkspace` and `AXObserver` events. AX calls run in the background with a 250 ms time limit.
- [ ] `Activator.activate(_ item: Item, mode: Mode)`: brings the window forward, restores it if minimized, reopens a windowless app, brings all windows in app mode.
- [ ] If an undocumented call is missing, the list falls back to the visible Space and `spacesAvailable = false`.
- [ ] Try on this Mac: another Space, a minimized window, a hidden app, an app frozen with `kill -STOP`.

### Task 5: Panel
Files: `Sources/CommandTab/{SwitcherPanel,ItemView,SwitcherController}.swift`, `Sources/CommandTabCore/GridLayout.swift`
- [ ] `gridLayout(sizes: [CGSize], maxWidth: CGFloat, spacing: CGFloat) -> [CGRect]`. Tests: one row, wrapping into rows, a very wide item.
- [ ] An `NSPanel` with an `NSGlassEffectView`, created in advance, that does not steal the focus, in the middle of the display with the pointer. The mouse and arrow keys work.
- [ ] Try the three shortcuts end to end with icons, and measure the delay over 50 openings with `OSSignposter`.

### Task 6: Previews
Files: `Sources/CommandTabCore/ThumbnailCache.swift`, `Sources/CommandTab/WindowCapture.swift`
- [ ] `ThumbnailCache<Image>(byteLimit: Int)`. Tests: the oldest is dropped above the limit, a closed window is deleted.
- [ ] `WindowCapture.start(ids: [UInt32], selected: UInt32?, size: CGSize)` and `cancel()`. The selected item first, silently icons without the permission.
- [ ] Try on this Mac: a quick `Cmd+Tab` and `Option+Tab` do not light the indicator, it never lights during 5 idle minutes, a notification is visible after the panel.

### Task 7: Settings and menu bar
Files: `Sources/CommandTab/{SettingsStore,SettingsView,ShortcutRecorder,StatusItem,Permissions}.swift`
- [ ] Four pages: General, Shortcuts, Windows, Appearance. Changes apply at once and are stored in `UserDefaults`.
- [ ] Tests: save and read back, return to the defaults when the saved data is broken, find conflicting shortcuts.
- [ ] Opening at login, the state of the permissions and their buttons, a warning when AltTab is running, a row that says Spaces are not supported.

### Task 8: Final verification
- [ ] `swift test`, a Release build, measurements of delay, idle CPU and memory. Write the results in `README.md`.
- [ ] With the user: are notifications hidden in real Teams sharing? The user grants both permissions.
- [ ] With the user's approval, copy `build/CommandTab.app` to `/Applications`. Removing AltTab is left to the user.

## Execution
- I suggest **doing it in this session**: the tasks depend closely on each other's interfaces, and most need live trials on this Mac. An independent review follows at the end.
- The other way is a separate agent and a separate review for each task: more thorough, more expensive.
