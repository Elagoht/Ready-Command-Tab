public struct AppCandidate: Sendable {
    public var info: AppInfo
    public var bundleID: String?
    /// Has a Dock icon.
    public var isRegular: Bool

    public init(info: AppInfo, bundleID: String?, isRegular: Bool) {
        self.info = info
        self.bundleID = bundleID
        self.isRegular = isRegular
    }
}

/// The app with a Dock icon that a background helper belongs to, judged by the bundle identifiers.
public func owner(of app: AppCandidate, in apps: [AppCandidate]) -> AppCandidate? {
    guard !app.isRegular, let helperID = app.bundleID else { return nil }
    return apps.filter { candidate in
        guard candidate.isRegular, let id = candidate.bundleID else { return false }
        return helperID.hasPrefix(id + ".")
    }.max { ($0.bundleID?.count ?? 0) < ($1.bundleID?.count ?? 0) }
}

/// Apps worth listing. A background app counts only while it has a window. If it is the helper that
/// shows another app's windows, as in Steam, it takes that app's place and name.
public func listedApps(_ apps: [AppCandidate], pidsWithWindows: Set<Int32>) -> [AppInfo] {
    var replaced: Set<Int32> = []
    let background = apps.filter { !$0.isRegular && pidsWithWindows.contains($0.info.pid) }.map { app -> AppInfo in
        guard let owner = owner(of: app, in: apps) else { return app.info }
        replaced.insert(owner.info.pid)
        var info = app.info
        info.name = owner.info.name
        info.lastActive = max(info.lastActive, owner.info.lastActive)
        return info
    }
    let regular = apps.filter { $0.isRegular && (pidsWithWindows.contains($0.info.pid) || !replaced.contains($0.info.pid)) }
    return regular.map(\.info) + background
}
