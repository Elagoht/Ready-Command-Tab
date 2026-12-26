import Foundation
import Testing
@testable import CommandTabCore

@Suite struct SettingsPersistenceTests {
    @Test func savedSettingsReadBackTheSame() throws {
        var settings = SwitcherSettings()
        settings.windowlessInWindowMode = .end
        settings.spaces = .visible
        settings.previewSize = .large
        settings.glassFrost = 0.8
        settings.shortcutChoices = [.windows: .custom(Shortcut(keyCode: 7, modifiers: [.control, .shift])), .apps: .disabled]
        #expect(SwitcherSettings(saved: try settings.encoded()) == settings)
    }

    @Test func missingOrBrokenDataGivesDefaults() {
        #expect(SwitcherSettings(saved: nil) == SwitcherSettings())
        #expect(SwitcherSettings(saved: Data("not json".utf8)) == SwitcherSettings())
    }

    @Test func oneUnreadableFieldDoesNotLoseTheOthers() {
        let settings = SwitcherSettings(saved: Data(#"{"minimized":"sideways","hidden":"hide"}"#.utf8))
        #expect(settings.minimized == .end)
        #expect(settings.hidden == .hide)
        #expect(settings.previewSize == .medium)
    }

    @Test func glassFrostIsHalfByDefaultAndStaysWithinRange() {
        #expect(SwitcherSettings(saved: Data("{}".utf8)).glassFrost == 0.5)
        #expect(SwitcherSettings(saved: Data(#"{"glassFrost":0.2}"#.utf8)).glassFrost == 0.2)
        #expect(SwitcherSettings(saved: Data(#"{"glassFrost":7}"#.utf8)).glassFrost == 1)
        #expect(SwitcherSettings(saved: Data(#"{"glassFrost":-1}"#.utf8)).glassFrost == 0)
    }

    @Test func findsModesThatShareAShortcut() {
        var settings = SwitcherSettings()
        #expect(settings.conflicts(isISO: false) == [])
        settings.shortcutChoices[.apps] = .custom(Shortcut(keyCode: 48, modifiers: .command))
        #expect(settings.conflicts(isISO: false) == [.windows, .apps])
    }

    @Test func aShortcutThatIsAnotherOnePlusShiftAlsoConflicts() {
        // Shift reverses the direction, so Cmd+Shift+Tab already belongs to Cmd+Tab.
        var settings = SwitcherSettings()
        settings.shortcutChoices[.apps] = .custom(Shortcut(keyCode: 48, modifiers: [.command, .shift]))
        #expect(settings.conflicts(isISO: false) == [.windows, .apps])
    }

    @Test func aShortcutNeedsAModifierToHold() {
        #expect(!Shortcut(keyCode: 0, modifiers: []).isUsable)
        #expect(!Shortcut(keyCode: 0, modifiers: .shift).isUsable)
        #expect(Shortcut(keyCode: 0, modifiers: [.option, .shift]).isUsable)
    }
}
