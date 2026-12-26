public enum KeyEvent: Equatable, Sendable {
    case keyDown(UInt16, Modifiers)
    case flagsChanged(Modifiers)
}

public enum SwitcherAction: Equatable, Sendable {
    case open(Mode, reversed: Bool), next, previous, confirm, cancel
}

/// Decides what each key event does and whether other apps may see it.
public struct SwitcherState: Sendable {
    public var shortcuts: [Mode: Shortcut]
    /// The shortcut that opened the switcher, while it is open.
    private var active: Shortcut?

    public init(shortcuts: [Mode: Shortcut]) {
        self.shortcuts = shortcuts
    }

    public mutating func handle(_ event: KeyEvent) -> (action: SwitcherAction?, swallow: Bool) {
        switch event {
        case .flagsChanged(let modifiers):
            guard let active, !modifiers.isSuperset(of: active.modifiers) else { return (nil, false) }
            self.active = nil
            return (.confirm, false)
        case .keyDown(let key, let modifiers):
            guard let active else { return open(key, modifiers) }
            guard modifiers.isSuperset(of: active.modifiers) else {
                // The release was missed, so this key belongs to the current app.
                self.active = nil
                return (.cancel, false)
            }
            switch key {
            case active.keyCode:
                let reversed = modifiers.contains(.shift) && !active.modifiers.contains(.shift)
                return (reversed ? .previous : .next, true)
            case KeyCode.rightArrow, KeyCode.downArrow: return (.next, true)
            case KeyCode.leftArrow, KeyCode.upArrow: return (.previous, true)
            case KeyCode.escape:
                self.active = nil
                return (.cancel, true)
            default: return (nil, true)
            }
        }
    }

    /// The switcher was closed by something other than a key.
    public mutating func close() {
        active = nil
    }

    private mutating func open(_ key: UInt16, _ modifiers: Modifiers) -> (action: SwitcherAction?, swallow: Bool) {
        let match = mode(for: Shortcut(keyCode: key, modifiers: modifiers))
            ?? mode(for: Shortcut(keyCode: key, modifiers: modifiers.subtracting(.shift)))
        guard let match else { return (nil, false) }
        active = shortcuts[match]
        let reversed = modifiers.contains(.shift) && active?.modifiers.contains(.shift) == false
        return (.open(match, reversed: reversed), true)
    }

    private func mode(for shortcut: Shortcut) -> Mode? {
        Mode.allCases.first { shortcuts[$0] == shortcut }
    }
}
