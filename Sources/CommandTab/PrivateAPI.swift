import AppKit

/// Every undocumented call lives here. Each one is looked up at run time, so a macOS update that
/// removes it turns the call into its fallback instead of a launch crash.
nonisolated enum PrivateAPI {
    private typealias GetWindow = @convention(c) (AXUIElement, UnsafeMutablePointer<CGWindowID>) -> AXError
    private typealias CreateWithToken = @convention(c) (CFData) -> Unmanaged<AXUIElement>?
    private typealias GetPSN = @convention(c) (pid_t, UnsafeMutablePointer<ProcessSerialNumber>) -> OSStatus
    private typealias SetFront = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, CGWindowID, UInt32) -> CGError
    private typealias PostEvent = @convention(c) (UnsafeMutablePointer<ProcessSerialNumber>, UnsafeMutablePointer<UInt8>) -> CGError
    private typealias Connection = @convention(c) () -> UInt32
    private typealias CopySpaces = @convention(c) (UInt32) -> Unmanaged<CFArray>?
    private typealias CopyWindows = @convention(c) (UInt32, UInt32, CFArray, UInt32, UnsafeMutablePointer<UInt64>, UnsafeMutablePointer<UInt64>) -> Unmanaged<CFArray>?

    private static func symbol<Function>(_ name: String, as type: Function.Type) -> Function? {
        let skyLight = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
        let everywhere = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard let address = dlsym(everywhere, name) ?? skyLight.flatMap({ dlsym($0, name) }) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    private static let getWindow = symbol("_AXUIElementGetWindow", as: GetWindow.self)
    private static let createWithToken = symbol("_AXUIElementCreateWithRemoteToken", as: CreateWithToken.self)
    private static let getPSN = symbol("GetProcessForPID", as: GetPSN.self)
    private static let setFront = symbol("_SLPSSetFrontProcessWithOptions", as: SetFront.self)
    private static let postEvent = symbol("SLPSPostEventRecordTo", as: PostEvent.self)
    private static let connection = symbol("CGSMainConnectionID", as: Connection.self)
    private static let copySpaces = symbol("CGSCopyManagedDisplaySpaces", as: CopySpaces.self)
    private static let copyWindows = symbol("CGSCopyWindowsWithOptionsAndTags", as: CopyWindows.self)

    /// Whether windows on other Spaces can be found and focused.
    static let spacesAvailable = getWindow != nil && createWithToken != nil && getPSN != nil
        && setFront != nil && connection != nil && copySpaces != nil && copyWindows != nil

    static func windowID(of element: AXUIElement) -> CGWindowID? {
        var id: CGWindowID = 0
        guard let getWindow, getWindow(element, &id) == .success, id != 0 else { return nil }
        return id
    }

    /// The app's accessibility element with this internal number; the normal window list omits
    /// windows on other Spaces, but their elements still exist.
    static func element(pid: pid_t, number: UInt64) -> AXUIElement? {
        guard let createWithToken else { return nil }
        var token = Data(count: 20)
        withUnsafeBytes(of: pid) { token.replaceSubrange(0..<4, with: $0) }
        withUnsafeBytes(of: UInt32(0x636f_636f)) { token.replaceSubrange(8..<12, with: $0) }
        withUnsafeBytes(of: number) { token.replaceSubrange(12..<20, with: $0) }
        guard let element = createWithToken(token as CFData)?.takeRetainedValue() else { return nil }
        AXUIElementSetMessagingTimeout(element, AXElement.timeout)
        return element
    }

    /// Brings the app forward with `window` in front, or with all its windows when nil.
    static func bringForward(pid: pid_t, window: CGWindowID?) -> Bool {
        var psn = ProcessSerialNumber()
        guard let getPSN, let setFront, getPSN(pid, &psn) == noErr else { return false }
        let userGenerated: UInt32 = 0x200, allWindows: UInt32 = 0x100
        guard setFront(&psn, window ?? 0, window == nil ? allWindows : userGenerated) == .success else { return false }
        if let window { makeKey(window, &psn) }
        return true
    }

    /// Without this an app coming forward gives the keyboard back to its previous window.
    /// The record imitates a mouse press and release that hits the window but none of its content.
    private static func makeKey(_ window: CGWindowID, _ psn: inout ProcessSerialNumber) {
        // During a drag the app would take the imitated release for the real one and end the drag.
        guard let postEvent, !CGEventSource.buttonState(.combinedSessionState, button: .left) else { return }
        var record = [UInt8](repeating: 0, count: 0xf8)
        record[0x04] = 0xf8 // record length
        record[0x3a] = 0x10
        withUnsafeBytes(of: window) { record.replaceSubrange(0x3c..<0x40, with: $0) }
        record.replaceSubrange(0x20..<0x30, with: repeatElement(0xff, count: 0x10))
        for phase: UInt8 in [1, 2] {
            record[0x08] = phase
            _ = postEvent(&psn, &record)
        }
    }

    /// Windows that are open on any Space. Leaves out background tabs, minimised windows, windows of
    /// hidden apps, and closed windows their app keeps in memory. Nil when the system calls are missing.
    static func openWindows() -> Set<CGWindowID>? {
        guard let connection, let copySpaces, let copyWindows,
              let displays = copySpaces(connection())?.takeRetainedValue() as? [NSDictionary] else { return nil }
        let spaces = displays.flatMap { ($0["Spaces"] as? [NSDictionary]) ?? [] }.compactMap { $0["id64"] as? NSNumber }
        var setTags: UInt64 = 0, clearTags: UInt64 = 0
        let onlyShown: UInt32 = 0x2
        guard !spaces.isEmpty,
              let windows = copyWindows(connection(), 0, spaces as CFArray, onlyShown, &setTags, &clearTags)?.takeRetainedValue() as? [CGWindowID]
        else { return nil }
        return Set(windows)
    }
}
