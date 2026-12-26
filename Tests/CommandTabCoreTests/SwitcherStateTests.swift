import Testing
@testable import CommandTabCore

@Suite struct SwitcherStateTests {
    private let tab: UInt16 = 48, belowEscape: UInt16 = 50, escape: UInt16 = 53, left: UInt16 = 123, right: UInt16 = 124

    private func state(_ shortcuts: [Mode: Shortcut] = defaultShortcuts(isISO: false)) -> SwitcherState {
        SwitcherState(shortcuts: shortcuts)
    }

    @Test func opensEachModeAndSwallowsTheKey() {
        for (key, modifiers, mode) in [(tab, Modifiers.command, Mode.windows), (belowEscape, .command, .activeApp), (tab, .option, .apps)] {
            var state = state()
            let result = state.handle(.keyDown(key, modifiers))
            #expect(result.action == .open(mode, reversed: false))
            #expect(result.swallow)
        }
    }

    @Test func unassignedKeysPassThrough() {
        var state = state()
        for event in [KeyEvent.keyDown(tab, []), .keyDown(tab, .control), .keyDown(tab, [.command, .option]), .keyDown(12, .command), .keyDown(escape, []), .flagsChanged(.command), .flagsChanged([])] {
            let result = state.handle(event)
            #expect(result.action == nil)
            #expect(!result.swallow)
        }
    }

    @Test func disabledShortcutPassesThrough() {
        var shortcuts = defaultShortcuts(isISO: false)
        shortcuts[.apps] = nil
        var state = state(shortcuts)
        let result = state.handle(.keyDown(tab, .option))
        #expect(result.action == nil)
        #expect(!result.swallow)
    }

    @Test func quickReleaseConfirms() {
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        let release = state.handle(.flagsChanged([]))
        #expect(release.action == .confirm)
        #expect(!release.swallow)
        #expect(state.handle(.flagsChanged([])).action == nil)
    }

    @Test func repeatingAdvancesAndShiftGoesBack() {
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        #expect(state.handle(.keyDown(tab, .command)).action == .next)
        #expect(state.handle(.flagsChanged([.command, .shift])).action == nil)
        #expect(state.handle(.keyDown(tab, [.command, .shift])).action == .previous)
    }

    @Test func openingWithShiftHeldStartsBackwards() {
        var state = state()
        #expect(state.handle(.keyDown(tab, [.command, .shift])).action == .open(.windows, reversed: true))
    }

    @Test func aKeyWithoutTheHeldModifierMeansTheReleaseWasMissed() {
        // Sleep, the lock screen or a password field can hide the release from the tap.
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        let typed = state.handle(.keyDown(0, []))
        #expect(typed.action == .cancel)
        #expect(!typed.swallow)
        #expect(!state.handle(.keyDown(0, [])).swallow)
    }

    @Test func arrowsMoveAndEscapeCancels() {
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        #expect(state.handle(.keyDown(right, .command)).action == .next)
        #expect(state.handle(.keyDown(left, .command)).action == .previous)
        #expect(state.handle(.keyDown(escape, .command)).action == .cancel)
        #expect(state.handle(.flagsChanged([])).action == nil)
    }

    @Test func otherKeysAreSwallowedOnlyWhileOpen() {
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        let quit = state.handle(.keyDown(12, .command))
        #expect(quit.action == nil)
        #expect(quit.swallow)
    }

    @Test func closingFromOutsideStopsTracking() {
        var state = state()
        _ = state.handle(.keyDown(tab, .command))
        state.close()
        #expect(state.handle(.flagsChanged([])).action == nil)
        #expect(state.handle(.keyDown(tab, .command)).action == .open(.windows, reversed: false))
    }
}
