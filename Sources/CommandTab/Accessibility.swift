import AppKit

/// AX elements may be used from any thread, which the compiler cannot know.
nonisolated struct AXElement: @unchecked Sendable {
    let raw: AXUIElement

    /// Busy apps such as a loading Godot need about half a second per answer.
    static let timeout: Float = 3

    static func app(_ pid: pid_t) -> AXElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, AXElement.timeout)
        return AXElement(raw: element)
    }

    private func value(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, name as CFString, &value) == .success ? value : nil
    }

    func string(_ name: String) -> String? { value(name) as? String }

    func element(_ name: String) -> AXElement? {
        guard let value = value(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = AXElement(raw: unsafeDowncast(value, to: AXUIElement.self))
        AXUIElementSetMessagingTimeout(element.raw, AXElement.timeout)
        return element
    }

    /// Nil when the app did not answer, which is different from having no windows.
    var windows: [AXElement]? {
        (value(kAXWindowsAttribute) as? [AXUIElement])?.map(AXElement.init)
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    /// Several attributes in one round trip, which matters when each answer takes long. Nil without an answer.
    func values(_ names: [String]) -> [CFTypeRef]? {
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(raw, names as CFArray, [], &values) == .success,
              let list = values as? [CFTypeRef], list.count == names.count else { return nil }
        return list
    }

    var windowID: CGWindowID? { PrivateAPI.windowID(of: raw) }

    func set(_ name: String, _ flag: Bool) {
        AXUIElementSetAttributeValue(raw, name as CFString, flag as CFBoolean)
    }

    func bringToFront() {
        AXUIElementPerformAction(raw, kAXRaiseAction as CFString)
        set(kAXMainAttribute, true)
    }
}

/// What one accessibility read learned about a window.
nonisolated struct WindowSnapshot: Sendable {
    let id: CGWindowID
    let element: AXElement
    let title: String
    let isMinimized: Bool
    let size: CGSize

    /// Whether the app answered that this is something else than a window for the user.
    static func isRejected(_ element: AXElement) -> Bool {
        guard WindowSnapshot(element) == nil, let role = element.string(kAXRoleAttribute) else { return false }
        return role == kAXWindowRole && element.string(kAXSubroleAttribute) != nil
    }

    /// Nil for anything that is not a real window: sheets, popovers, palettes, the Finder desktop.
    init?(_ element: AXElement) {
        AXUIElementSetMessagingTimeout(element.raw, AXElement.timeout)
        guard let id = element.windowID,
              let values = element.values([kAXRoleAttribute, kAXSubroleAttribute, kAXSizeAttribute, kAXTitleAttribute, kAXMinimizedAttribute]),
              values[0] as? String == kAXWindowRole, let subrole = values[1] as? String,
              [kAXStandardWindowSubrole, kAXDialogSubrole].contains(subrole),
              CFGetTypeID(values[2]) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        guard AXValueGetValue(unsafeDowncast(values[2], to: AXValue.self), .cgSize, &size), size.width >= 100, size.height >= 50 else { return nil }
        self.id = id
        self.element = element
        self.size = size
        title = values[3] as? String ?? ""
        isMinimized = values[4] as? Bool ?? false
    }
}

/// One row of the window server's list.
nonisolated struct ServerWindow: Sendable {
    let id: CGWindowID
    let pid: pid_t
    let isOnScreen: Bool
    let size: CGSize
    /// Zero for ordinary windows. "Stay on top" windows are higher, like menus and overlays.
    let layer: Int
    /// Empty without the Screen Recording permission.
    let name: String

    /// Windows whose app forbids recording them, as players of protected video do. Trying can stop the video.
    static func protected() -> Set<CGWindowID> {
        let rows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [NSDictionary] ?? []
        return Set(rows.filter { $0[kCGWindowSharingState as String] as? UInt32 == CGWindowSharingType.none.rawValue }
            .compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
    }

    /// Every window, front to back. Nil when the system does not answer. Needs no permission.
    static func all() -> [ServerWindow]? {
        guard let rows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [NSDictionary], !rows.isEmpty else { return nil }
        return rows.compactMap { row in
            guard let layer = row[kCGWindowLayer as String] as? Int,
                  let id = row[kCGWindowNumber as String] as? CGWindowID,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return ServerWindow(id: id, pid: pid, isOnScreen: row[kCGWindowIsOnscreen as String] as? Bool ?? false, size: frame.size, layer: layer,
                                name: row[kCGWindowName as String] as? String ?? "")
        }
    }
}
