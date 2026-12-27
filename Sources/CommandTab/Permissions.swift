import AppKit
import Observation
import ServiceManagement

/// System state shown in the settings window. Read on demand, never polled.
@Observable
final class SystemStatus {
    private(set) var accessibility = false
    private(set) var screenRecording = false
    private(set) var opensAtLogin = false
    private(set) var loginNeedsApproval = false
    private(set) var altTabIsRunning = false

    init() { refresh() }

    func refresh() {
        // Since macOS 27.3 the first is also true for access to a few chosen apps, which is not enough.
        accessibility = AXIsProcessTrusted() && (!Self.needsOverride || CGPreflightPostEventAccess())
        screenRecording = WindowCapture.isAllowed
        opensAtLogin = SMAppService.mainApp.status == .enabled
        loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
        altTabIsRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.lwouis.alt-tab-macos").isEmpty
    }

    /// macOS 27.3 moved apps like this one out of Accessibility, and no longer shows them a prompt.
    private static let needsOverride = ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 27, minorVersion: 3, patchVersion: 0))

    /// What System Settings calls the permission on this version of macOS.
    static var accessibilityName: String {
        if needsOverride { return "System & App Protection Override" }
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(.init(majorVersion: 27, minorVersion: 0, patchVersion: 0))
            ? L("Device Control and Data Access") : L("Accessibility")
    }

    static var accessibilityHelp: String {
        let reason = L("Needed to see windows and to use shortcuts.")
        guard needsOverride else { return reason }
        return reason + " " + L("On the page that opens, add CommandTab with + and allow access to all apps. Choosing only some apps is not enough.")
    }

    func requestAccessibility() {
        if Self.needsOverride {
            // Asking puts the app in the page's list of recent requests.
            _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
            if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?Privacy_Accessibility") { NSWorkspace.shared.open(url) }
            return
        }
        guard isFirstRequest("askedAccessibility") else { return open("Privacy_Accessibility") }
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    func requestScreenRecording() {
        guard isFirstRequest("askedScreenRecording") else { return open("Privacy_ScreenCapture") }
        _ = CGRequestScreenCaptureAccess()
    }

    /// macOS shows its own prompt only once; after that the settings page is the only way.
    private func isFirstRequest(_ key: String) -> Bool {
        defer { UserDefaults.standard.set(true, forKey: key) }
        return !UserDefaults.standard.bool(forKey: key)
    }

    func setOpensAtLogin(_ isOn: Bool) {
        do {
            if isOn { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            NSLog("CommandTab: login item change failed: \(error.localizedDescription)")
        }
        refresh()
        if loginNeedsApproval { SMAppService.openSystemSettingsLoginItems() }
    }

    private func open(_ page: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(page)") { NSWorkspace.shared.open(url) }
    }
}
