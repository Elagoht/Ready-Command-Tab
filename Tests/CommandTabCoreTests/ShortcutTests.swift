import Testing
@testable import CommandTabCore

@Suite struct ShortcutTests {
    @Test func defaultsUseThePhysicalKeyBelowEscape() {
        let ansi = defaultShortcuts(isISO: false)
        let iso = defaultShortcuts(isISO: true)
        #expect(ansi[.activeApp] == Shortcut(keyCode: 50, modifiers: .command))
        #expect(iso[.activeApp] == Shortcut(keyCode: 10, modifiers: .command))
        #expect(ansi[.windows] == Shortcut(keyCode: 48, modifiers: .command))
        #expect(ansi[.apps] == Shortcut(keyCode: 48, modifiers: .option))
    }

    @Test func unsetShortcutsFollowTheKeyboardButCustomAndDisabledOnesStay() {
        var settings = SwitcherSettings()
        #expect(settings.shortcuts(isISO: true)[.activeApp]?.keyCode == 10)
        #expect(settings.shortcuts(isISO: false)[.activeApp]?.keyCode == 50)
        let custom = Shortcut(keyCode: 7, modifiers: .control)
        settings.shortcutChoices[.activeApp] = .custom(custom)
        settings.shortcutChoices[.apps] = .disabled
        #expect(settings.shortcuts(isISO: true)[.activeApp] == custom)
        #expect(settings.shortcuts(isISO: true)[.apps] == nil)
    }
}
