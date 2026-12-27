# CommandTab

A light window switcher for macOS with previews. It never captures the screen while the switcher is closed.

| Shortcut | What it shows |
|---|---|
| `⌘⇥` | All windows, with previews |
| `⌘` + the key below Esc (`` ` `` or `"`, depending on the keyboard) | Windows of the front app |
| `⌥⇥` | Apps, icons only |

While the switcher is open, `⇧` goes back and `Esc` cancels. The arrow keys and the mouse work too. All three shortcuts can be changed in settings.

## Installation

Requires macOS 26 and Xcode.

```bash
Scripts/build-app.sh
cp -R build/CommandTab.app /Applications/
open /Applications/CommandTab.app
```

On first launch the app asks for two permissions:
- **Accessibility:** required. It is called "Device Control and Data Access" in macOS 27.0 to 27.2, and "System & App Protection Override" from 27.3. On 27.3, add CommandTab yourself with + and allow access to all apps.
- **Screen Recording:** only for previews. Without it the switcher shows icons. Reopen the app after allowing it.

The script signs with your "Apple Development" identity if you have one. If the identity changes, macOS asks for the permissions again. Set `SIGN_ID` to use another identity.

## Languages

The app follows the system language. You can choose another one in Settings > General. It has 45 languages: most European languages written in the Latin alphabet, Turkish, Azerbaijani, Uzbek, Indonesian, Malay, Filipino, Vietnamese, Swahili, Russian, Korean, Japanese and Simplified Chinese.

The translations have not been checked by native speakers, so corrections are welcome. The texts are in `Resources/Localization/<language>.lproj/Localizable.strings`. To add a language, copy the `en.lproj` folder and translate the right-hand side. `swift test` checks that nothing is missing.

## Known limits

- When the switcher stays open longer than 100 ms, the macOS recording indicator lights up for a few seconds.
- The macOS setting that hides notifications while sharing most likely also hides them in your own screen recordings.
- Windows on other Spaces are found with undocumented macOS calls, which an update can break. Only the visible Space is listed then.

## Development

```bash
swift test
```

The pure logic is in `Sources/CommandTabCore` and has tests. The code that talks to macOS is in `Sources/CommandTab`, with every undocumented call in `PrivateAPI.swift`.

## License

Copyright (C) 2026 Furkan Baytekin

[GPL-3.0](LICENSE): you may use, change and share it. If you share a changed version, you must share its source under the same license.
