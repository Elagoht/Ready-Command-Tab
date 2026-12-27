import Carbon.HIToolbox
import CommandTabCore
import SwiftUI

/// Shows a shortcut and records a new one through the event tap, which sees Cmd+Tab before the system does.
struct ShortcutRecorder: View {
    let mode: Mode
    let store: SettingsStore
    let tap: EventTap
    @Binding var recording: Mode?
    /// Brings a custom shortcut back when it is switched off and on again.
    @State private var beforeDisabling: ShortcutChoice?

    private var shortcut: Shortcut? { store.settings.shortcuts(isISO: tap.isISO)[mode] }

    var body: some View {
        HStack(spacing: 12) {
            if let shortcut {
                Button {
                    recording == mode ? stop() : start()
                } label: {
                    Text(recording == mode ? L("Press keys…") : shortcut.name).frame(minWidth: 84)
                }
                .disabled(!tap.isRunning)
                .help(L("Click to change"))
            }
            Toggle(L("Shortcut enabled"), isOn: Binding(get: { shortcut != nil }, set: setEnabled))
                .labelsHidden()
        }
    }

    private func setEnabled(_ isOn: Bool) {
        stop()
        if isOn {
            store.settings.shortcutChoices[mode] = beforeDisabling
        } else {
            beforeDisabling = store.settings.shortcutChoices[mode]
            store.settings.shortcutChoices[mode] = .disabled
        }
    }

    private func start() {
        guard NSApp.keyWindow != nil else { return }
        recording = mode
        tap.record { pressed in
            if pressed == Shortcut(keyCode: KeyCode.escape, modifiers: []) { return stop() }
            guard pressed.isUsable else { return NSSound.beep() }
            stop()
            store.settings.shortcutChoices[mode] = .custom(pressed)
        }
    }

    private func stop() {
        tap.record(nil)
        recording = nil
    }
}

extension Shortcut {
    var name: String {
        let symbols: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        return symbols.filter { modifiers.contains($0.0) }.map(\.1).joined() + Self.keyName(keyCode)
    }

    private static func keyName(_ code: UInt16) -> String {
        let special: [Int: String] = [
            kVK_Tab: "⇥", kVK_Space: L("Space"), kVK_Return: "↩", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        if let name = special[Int(code)] { return name }
        let fallback = "#\(code)"
        guard let source = TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let pointer = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return fallback }
        let layout = Unmanaged<CFData>.fromOpaque(pointer).takeUnretainedValue() as Data
        var deadKeys: UInt32 = 0, length = 0
        var characters = [UniChar](repeating: 0, count: 4)
        let status = layout.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress, code, UInt16(kUCKeyActionDisplay), 0, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysBit), &deadKeys, characters.count, &length, &characters)
        }
        let name = String(utf16CodeUnits: characters, count: length).uppercased()
        return status == noErr && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? name : fallback
    }
}
