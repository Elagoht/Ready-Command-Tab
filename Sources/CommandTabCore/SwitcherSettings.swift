public enum Placement: String, Codable, CaseIterable, Sendable {
    case hide, recent, end
}

public enum SpaceScope: String, Codable, CaseIterable, Sendable {
    case all, visible
}

public enum PreviewSize: String, Codable, CaseIterable, Sendable {
    case small, medium, large
}

public struct SwitcherSettings: Codable, Equatable, Sendable {
    public var windowlessInWindowMode: Placement = .hide
    public var windowlessInAppMode: Placement = .recent
    public var minimized: Placement = .end
    public var hidden: Placement = .end
    public var spaces: SpaceScope = .all
    public var previewSize: PreviewSize = .medium
    /// Modes without an entry use `.standard`.
    public var shortcutChoices: [Mode: ShortcutChoice] = [:]

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case windowlessInWindowMode, windowlessInAppMode, minimized, hidden, spaces, previewSize, shortcutChoices
    }

    /// Fields that are missing or unreadable keep their default, so an update never resets the rest.
    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        func read<Value: Decodable>(_ key: CodingKeys, into field: inout Value) {
            if let value = try? values.decode(Value.self, forKey: key) { field = value }
        }
        read(.windowlessInWindowMode, into: &windowlessInWindowMode)
        read(.windowlessInAppMode, into: &windowlessInAppMode)
        read(.minimized, into: &minimized)
        read(.hidden, into: &hidden)
        read(.spaces, into: &spaces)
        read(.previewSize, into: &previewSize)
        read(.shortcutChoices, into: &shortcutChoices)
    }
}
