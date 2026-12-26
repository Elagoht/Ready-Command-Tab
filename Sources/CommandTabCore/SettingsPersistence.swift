import Foundation

extension SwitcherSettings {
    public init(saved data: Data?) {
        self = data.flatMap { try? JSONDecoder().decode(SwitcherSettings.self, from: $0) } ?? SwitcherSettings()
    }

    public func encoded() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Modes whose shortcuts cannot be told apart. Shift is ignored because it reverses the direction.
    public func conflicts(isISO: Bool) -> Set<Mode> {
        let used = shortcuts(isISO: isISO).mapValues { Shortcut(keyCode: $0.keyCode, modifiers: $0.modifiers.subtracting(.shift)) }
        return Set(used.filter { mode, shortcut in used.contains { $0.key != mode && $0.value == shortcut } }.keys)
    }
}

extension Shortcut {
    /// The switcher stays open while a modifier is held, and Shift alone means "go back".
    public var isUsable: Bool { !modifiers.subtracting(.shift).isEmpty }
}
