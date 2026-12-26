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
}
