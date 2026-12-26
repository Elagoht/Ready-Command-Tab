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
        accessibility = AXIsProcessTrusted()
        screenRecording = WindowCapture.isAllowed
        opensAtLogin = SMAppService.mainApp.status == .enabled
        loginNeedsApproval = SMAppService.mainApp.status == .requiresApproval
        altTabIsRunning = !NSRunningApplication.runningApplications(withBundleIdentifier: "com.lwouis.alt-tab-macos").isEmpty
    }

    /// Shows the system prompt the first time; afterwards macOS only opens the settings page.
    func requestAccessibility() {
        let prompted = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if !prompted { open("Privacy_Accessibility") }
    }

    func requestScreenRecording() {
        if !CGRequestScreenCaptureAccess() { open("Privacy_ScreenCapture") }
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
