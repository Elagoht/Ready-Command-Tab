# CommandTab: design

Status: approved (2026-12-26). **[User]** = decided by the user, **[Proposal]** = decided by the designer, open to objection.

## Purpose

A native macOS window switcher for personal use, to replace AltTab. AltTab captures the screen in the background, which slows the Mac down, lights the recording indicator and keeps the notification setting from working as expected. Its Pro shortcuts also take over keys and open popups.

## Goals
- Switching windows with previews. **[User: previews are essential]**
- Never capture the screen while the switcher is closed.
- Lowest memory use, fastest operation. **[User]**
- Liquid Glass look, if possible. **[User]**
- A settings window. **[User]**

Measurable limits **[Proposal]**: the panel appears within 50 ms of the key press (p95). About 0% CPU when idle, no repeating timers. Memory (`footprint`) under 50 MB when settings has never been opened and the preview cache is empty, under 70 MB when the cache is full.

## Out of scope
A Pro version, popups, telemetry, automatic updates, the App Store, distribution, a large preview of the selected window, closing windows from the panel, listing tabs separately, trackpad gestures.

## What counts as failure
- Starting a new capture while the panel is closed. (One that started before the panel closed may finish, and the indicator may stay lit for a few more seconds.)
- Swallowing a shortcut that is not assigned.
- Leaving the system's own `Cmd+Tab` broken after a crash.

## Behaviour

### Shortcuts **[User]**
| Default | Mode | Contents |
|---|---|---|
| `Cmd+Tab` | Windows | Windows of all apps, with previews |
| `Cmd+"` (the physical key below Esc) | Active app | Only windows of the front app, with previews |
| `Option+Tab` | Apps | One icon per app, no capture |

All three can be changed or turned off in settings. Keys are stored by physical key code, not by character. The default `"` key is the code of the key below Esc for the keyboard type (ISO/ANSI). **[Proposal]**

### Panel **[Proposal]**
- Opens on key press with the previous item selected. Pressing again while the modifier is held moves on, releasing it switches to the selection. A very quick press switches without drawing the panel.
- `Shift` goes back, `Esc` cancels, the arrow keys and the mouse select, a click switches. Selection wraps around at the ends.
- The panel opens in the middle of the display with the pointer. If the items do not fit they wrap into rows, and then scroll.
- A window that closes while the panel is open leaves the list. New ones are not added.
- With an empty list the panel does not open, but the shortcut is still swallowed.
- An item is a preview (or the app icon), a small app icon and a one-line title. In app mode it is an icon and a name.

### Order
Most recently used first. **[User]** By window focus in the window modes, by app activation in app mode. The first order after launch comes from the front-to-back order on screen. **[Proposal]**

### Apps without windows **[User: the most important topic]**
An app is "windowless" when it is in the Dock and running but has no window that could be listed. A minimized window counts as a window. So does a window on another Space, even when it is filtered out. **[Proposal]**

A separate choice for the Windows and Apps modes:
| Choice | Meaning |
|---|---|
| Don't show | Not in the list. **Default for window mode** |
| By recent use | Mixed with the rest, placed by when the app was last in front. **Default for app mode** |
| At the end | After the items with windows, ordered by recent use |

In window mode they appear as icons. Choosing one sends a reopen request, like a click in the Dock. The active app mode does not have this setting.

### Choosing in app mode **[Proposal]**
Like the system's own `Cmd+Tab`: the app comes forward with all its windows. A hidden app is shown. If all its windows are minimized, the most recent one is restored. In this mode apps are always ordered by recent use. The settings for minimized and hidden windows do not apply, only the one for windowless apps does.

### Spaces
Default: all Spaces, can be changed. **[User]** Choosing a window goes to its Space. There is one setting for both window modes: all Spaces or only the visible one. App mode always shows all apps. **[Proposal]** If the undocumented calls this needs do not work, the list falls back to the visible Space and settings says so.

### Minimized and hidden windows **[Proposal]**
A separate setting for each: Don't show / By recent use / At the end. Default: at the end. Choosing one restores it. The preview is the last image, or the icon if there is none.

## Capture
- Only in the modes with previews, after the panel has been visible for 100 ms, one frame with `SCScreenshotManager`. A quick `Cmd+Tab` therefore captures nothing and does not light the indicator. **[Proposal]**
- The panel opens at once with the last images in memory and replaces them as new frames arrive. New captures happen only when the panel opens again.
- Images are requested at the size they are shown, full resolution is not kept. The image of a closed window is deleted. The cache is limited to 20 MB in total, drops the oldest first and is never written to disk. **[Proposal]**
- The selected and visible items come first, with at most 4 captures at a time. Closing the panel cancels the ones still waiting.
- Without the screen recording permission the app keeps working with icons.

### Test findings (macOS 27.0.1, 5 windows, AltTab closed)
- Single frame: about 0.35 s. The indicator stays lit for about 4 s, and a notification sent right after was visible.
- Continuous recording: the notification was hidden.
- The undocumented `CGSHWCaptureWindowList`: the indicator stayed lit for about 11 s in the measured round.
- Not tested: a notification at the exact moment of capture, real Teams sharing.

## Known limit
The macOS setting that hides notifications while sharing most likely also hides them in the user's own screen recordings. The app cannot change this.

## Settings window **[Proposal, contents]**
- **General:** open at login, menu bar icon (on by default), language, the state of the permissions and buttons that open the system settings.
- **Shortcuts:** record, reset and turn off the three shortcuts, with a warning about conflicts.
- **Windows:** which Spaces, minimized windows, hidden windows, windowless apps for both modes.
- **Appearance:** preview size (small, medium, large, default medium), frost of the glass (clear to frosted, default in the middle). **[User: slightly frosted]**
- Like System Settings: a sidebar with coloured icons on the left. **[User]** While the window is open the app is in the Dock and in its own list, and leaves both when it closes.

Changes apply at once and are stored in `UserDefaults`. When the menu bar icon is off, opening the app again opens settings. The app is not in the Dock.

The interface was Turkish at first. Since 2026-12-27 it is written in English and translated into the languages in `Resources/Localization`. It follows the system language unless another one is chosen. **[User]**

## Approaches

### Previews (the user chose 1, a test confirmed it)
1. **One frame with the official API when the panel opens: chosen.** The indicator is lit for a short time.
2. The same with an undocumented API: the indicator stayed lit longer and a macOS update can break it. Rejected.
3. Turning off AltTab's background capture: it still captures when the focus changes and the Pro popups remain. Rejected.

### Language (the user gave three options, the designer chose)
1. **Swift + AppKit: chosen.** Direct access to Liquid Glass (`NSGlassEffectView`), ScreenCaptureKit and Accessibility, no garbage collector. Most of the time goes to system calls, so another language would not be noticeably faster.
2. Rust: reaches the same frameworks through a bridge. More code, no clear gain.
3. Blood: a pre-alpha announced in December 2026, AppKit support could not be confirmed.

## Technical decisions **[Proposal]**
- macOS 26 or later (Liquid Glass needs it). No third-party dependencies.
- The panel is AppKit, an `NSPanel` created in advance. **[User: clear Liquid Glass, not frosted]** macOS draws glass clear only in the active window, so the panel becomes the key window while it is open. The front app does not change, and the keyboard returns to the same field when the panel closes. Settings is SwiftUI, loaded when first opened.
- The `Any` type is not written in the Swift code.
- Shortcuts are caught with a `CGEventTap`: when the app quits or crashes, the system behaviour returns by itself. The tap swallows only matching keys, does no heavy work, and is turned on again if the system disables it.
- The window list is kept current with events (`NSWorkspace`, `AXObserver`) and is not scanned again when the panel opens. AX calls run off the main thread with a time limit, so a frozen app does not hold up the panel.
- Undocumented calls are in one file, each with a fallback.
- AltTab is GPLv3: its code is not copied.
- The app is signed with a stable developer identity, so that permissions are not reset by every build. The sandbox is off.
- Permissions: Accessibility is required, Screen Recording is for previews. If AltTab is running, settings warns about conflicting shortcuts.

### Risks to check first
1. Can a `CGEventTap` on macOS 27 swallow `Cmd+Tab` before the system does? If not, the system shortcut is turned off for the time being, and a small helper process restores it even if the app crashes.
2. Can a window on another Space be listed and brought forward?
3. Does Liquid Glass fit in the 50 ms and 50 MB limits? If not, speed comes first and `NSVisualEffectView` is used.
4. Is a notification visible when it arrives at the exact moment of capture? If not, development stops and the user decides between capturing less often and accepting this short gap.

Results (2026-12-26, macOS 27.0.1, with throwaway code):
1. Passed. The `CGEventTap` swallowed `Cmd+Tab`, and the system behaviour came back when the process was killed with `kill -9`. No fallback needed.
2. Passed. A window on another Space was listed and brought forward, and returning worked. The normal AX list does not include such windows, a remote token is needed.
3. Passed. Test glass panel: first opening 45 ms, p95 15.8 ms, 17 MB. To be measured again with the real panel.
4. Passed. All 10 notifications sent during capture were visible.

## Verification
- Unit tests: order, filters, choices for windowless apps, moving the selection, cache limit, matching shortcuts.
- By hand on this Mac: the three shortcuts, switching between Spaces, minimized windows, a notification showing after the panel was used, the indicator never lighting while the panel is closed, notifications hidden while sharing in Teams.
- Measurements: panel delay, idle CPU and memory.

## Left to the implementer
File layout, exact sizes, animations, the menu bar icon.
