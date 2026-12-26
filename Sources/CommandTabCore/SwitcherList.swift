/// Builds the ordered list shown for `mode`.
/// An app counts as windowless only if `windows` holds none of its windows, before any filter.
public func buildList(mode: Mode, windows: [WindowInfo], apps: [AppInfo], frontmost: Int32?, settings: SwitcherSettings) -> [Item] {
    let pidsWithWindows = Set(windows.map(\.pid))
    let windowless = apps.filter { !pidsWithWindows.contains($0.pid) }
    var recent: [Item] = []
    var end: [Item] = []
    var last: [Item] = []

    func addWindowless(_ placement: Placement) {
        switch placement {
        case .hide: break
        case .recent: recent += windowless.map(Item.app)
        case .end: last += windowless.map(Item.app)
        }
    }

    switch mode {
    case .apps:
        recent = apps.filter { pidsWithWindows.contains($0.pid) }.map(Item.app)
        addWindowless(settings.windowlessInAppMode)
    case .windows, .activeApp:
        let hiddenPids = Set(apps.filter(\.isHidden).map(\.pid))
        for window in windows where mode == .windows || window.pid == frontmost {
            if settings.spaces == .visible, !window.isOnVisibleSpace { continue }
            var placements: [Placement] = []
            if window.isMinimized { placements.append(settings.minimized) }
            if hiddenPids.contains(window.pid) { placements.append(settings.hidden) }
            if placements.contains(.hide) { continue }
            if placements.contains(.end) { end.append(.window(window)) } else { recent.append(.window(window)) }
        }
        if mode == .windows { addWindowless(settings.windowlessInWindowMode) }
    }

    // Never-used items share a recency of zero; the newest of them comes first.
    return [recent, end, last].flatMap { group in group.sorted { ($0.recency, $0.number) > ($1.recency, $1.number) } }
}
