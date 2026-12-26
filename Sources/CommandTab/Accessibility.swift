import AppKit

/// AX elements may be used from any thread, which the compiler cannot know.
nonisolated struct AXElement: @unchecked Sendable {
    let raw: AXUIElement

    static func app(_ pid: pid_t) -> AXElement {
        let element = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(element, 0.25)
        return AXElement(raw: element)
    }

    private func value(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(raw, name as CFString, &value) == .success ? value : nil
    }

    func string(_ name: String) -> String? { value(name) as? String }

    func bool(_ name: String) -> Bool? { value(name) as? Bool }

    func element(_ name: String) -> AXElement? {
        guard let value = value(name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        let element = AXElement(raw: unsafeDowncast(value, to: AXUIElement.self))
        AXUIElementSetMessagingTimeout(element.raw, 0.25)
        return element
    }

    /// Nil when the app did not answer, which is different from having no windows.
    var windows: [AXElement]? {
        (value(kAXWindowsAttribute) as? [AXUIElement])?.map(AXElement.init)
    }

    var size: CGSize? {
        guard let value = value(kAXSizeAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var size = CGSize.zero
        return AXValueGetValue(unsafeDowncast(value, to: AXValue.self), .cgSize, &size) ? size : nil
    }

    var pid: pid_t? {
        var pid: pid_t = 0
        return AXUIElementGetPid(raw, &pid) == .success ? pid : nil
    }

    var windowID: CGWindowID? { PrivateAPI.windowID(of: raw) }

    func set(_ name: String, _ flag: Bool) {
        AXUIElementSetAttributeValue(raw, name as CFString, flag as CFBoolean)
    }

    func raise() {
        AXUIElementPerformAction(raw, kAXRaiseAction as CFString)
    }
}

/// What one accessibility read learned about a window.
nonisolated struct WindowSnapshot: Sendable {
    let id: CGWindowID
    let element: AXElement
    let title: String
    let isMinimized: Bool
    let size: CGSize

    /// Nil for anything that is not a real window: sheets, popovers, palettes, the Finder desktop.
    init?(_ element: AXElement) {
        AXUIElementSetMessagingTimeout(element.raw, 0.25)
        guard let id = element.windowID, element.string(kAXRoleAttribute) == kAXWindowRole,
              let subrole = element.string(kAXSubroleAttribute),
              [kAXStandardWindowSubrole, kAXDialogSubrole].contains(subrole),
              let size = element.size, size.width >= 100, size.height >= 50 else { return nil }
        self.id = id
        self.element = element
        self.size = size
        title = element.string(kAXTitleAttribute) ?? ""
        isMinimized = element.bool(kAXMinimizedAttribute) ?? false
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

    /// Every window, front to back. Nil when the system does not answer. Needs no permission.
    static func all() -> [ServerWindow]? {
        guard let rows = CGWindowListCopyWindowInfo([.optionAll, .excludeDesktopElements], kCGNullWindowID) as? [NSDictionary], !rows.isEmpty else { return nil }
        return rows.compactMap { row in
            guard let layer = row[kCGWindowLayer as String] as? Int,
                  let id = row[kCGWindowNumber as String] as? CGWindowID,
                  let pid = row[kCGWindowOwnerPID as String] as? pid_t,
                  let bounds = row[kCGWindowBounds as String] as? NSDictionary,
                  let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return ServerWindow(id: id, pid: pid, isOnScreen: row[kCGWindowIsOnscreen as String] as? Bool ?? false, size: frame.size, layer: layer)
        }
    }
}
