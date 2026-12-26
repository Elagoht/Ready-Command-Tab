public struct Modifiers: OptionSet, Codable, Hashable, Sendable {
    public let rawValue: UInt8
    public init(rawValue: UInt8) { self.rawValue = rawValue }

    public static let command = Modifiers(rawValue: 1)
    public static let option = Modifiers(rawValue: 2)
    public static let control = Modifiers(rawValue: 4)
    public static let shift = Modifiers(rawValue: 8)
}

public struct Shortcut: Codable, Hashable, Sendable {
    /// Physical key code, independent of the keyboard layout.
    public var keyCode: UInt16
    public var modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }
}

public enum ShortcutChoice: Codable, Equatable, Sendable {
    case standard
    case custom(Shortcut)
    case disabled
}

public enum KeyCode {
    public static let tab: UInt16 = 48
    public static let escape: UInt16 = 53
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
    /// The key under Escape reports a different code on ISO and ANSI keyboards.
    public static func belowEscape(isISO: Bool) -> UInt16 { isISO ? 10 : 50 }
}

public func defaultShortcuts(isISO: Bool) -> [Mode: Shortcut] {
    [
        .windows: Shortcut(keyCode: KeyCode.tab, modifiers: .command),
        .activeApp: Shortcut(keyCode: KeyCode.belowEscape(isISO: isISO), modifiers: .command),
        .apps: Shortcut(keyCode: KeyCode.tab, modifiers: .option),
    ]
}

extension SwitcherSettings {
    /// The shortcuts in effect; a disabled mode has no entry.
    public func shortcuts(isISO: Bool) -> [Mode: Shortcut] {
        var result = defaultShortcuts(isISO: isISO)
        for (mode, choice) in shortcutChoices {
            switch choice {
            case .standard: break
            case .custom(let shortcut): result[mode] = shortcut
            case .disabled: result[mode] = nil
            }
        }
        return result
    }
}
