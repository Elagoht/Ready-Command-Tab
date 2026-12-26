public struct WindowInfo: Equatable, Sendable {
    public var id: UInt32
    public var pid: Int32
    public var title: String
    public var isMinimized: Bool
    public var isOnVisibleSpace: Bool
    /// Position on the shared recency clock; larger is more recent.
    public var lastFocus: UInt64

    public init(id: UInt32, pid: Int32, title: String, isMinimized: Bool, isOnVisibleSpace: Bool, lastFocus: UInt64) {
        self.id = id
        self.pid = pid
        self.title = title
        self.isMinimized = isMinimized
        self.isOnVisibleSpace = isOnVisibleSpace
        self.lastFocus = lastFocus
    }
}

public struct AppInfo: Equatable, Sendable {
    public var pid: Int32
    public var name: String
    public var isHidden: Bool
    /// Same clock as `WindowInfo.lastFocus`, so windows and apps can be interleaved.
    public var lastActive: UInt64

    public init(pid: Int32, name: String, isHidden: Bool, lastActive: UInt64) {
        self.pid = pid
        self.name = name
        self.isHidden = isHidden
        self.lastActive = lastActive
    }
}

public enum Mode: String, Codable, CaseIterable, Sendable {
    case windows, activeApp, apps
}

public enum Item: Equatable, Sendable {
    case window(WindowInfo)
    case app(AppInfo)

    public var pid: Int32 {
        switch self {
        case .window(let window): window.pid
        case .app(let app): app.pid
        }
    }

    var number: Int64 {
        switch self {
        case .window(let window): Int64(window.id)
        case .app(let app): Int64(app.pid)
        }
    }

    var recency: UInt64 {
        switch self {
        case .window(let window): window.lastFocus
        case .app(let app): app.lastActive
        }
    }
}
