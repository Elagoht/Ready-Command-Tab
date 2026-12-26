import AppKit
import Carbon.HIToolbox
import CommandTabCore
import Synchronization

/// Session-wide key listener. It runs on its own thread, so a busy main thread never delays typing,
/// and it dies with the process, which gives the system shortcuts back even after a crash.
nonisolated final class EventTap: Sendable {
    private struct State {
        var switcher: SwitcherState
        var settings: SwitcherSettings
        var keyboardType: Int64
        var isISO: Bool
        var recorder: (@MainActor @Sendable (Shortcut) -> Void)?
    }

    /// Core Foundation ports may be used from any thread, which the compiler cannot know.
    private struct Port: @unchecked Sendable {
        let tap: CFMachPort
    }

    private let state: Mutex<State>
    private let port = Mutex<Port?>(nil)
    private let onAction: @MainActor @Sendable (SwitcherAction) -> Void

    init(settings: SwitcherSettings, onAction: @escaping @MainActor @Sendable (SwitcherAction) -> Void) {
        let type = Int64(LMGetKbdType())
        let isISO = Self.isISO(type)
        state = Mutex(State(switcher: SwitcherState(shortcuts: settings.shortcuts(isISO: isISO)), settings: settings, keyboardType: type, isISO: isISO))
        self.onAction = onAction
    }

    var isRunning: Bool { port.withLock { $0 != nil } }

    /// Returns false when the Accessibility permission is missing.
    func start() -> Bool {
        if isRunning { return true }
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue) | CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        // The tap lives as long as the app, so the unretained pointer stays valid.
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask,
            callback: { _, type, event, info in
                guard let info else { return Unmanaged.passUnretained(event) }
                let swallow = Unmanaged<EventTap>.fromOpaque(info).takeUnretainedValue().receive(type, event)
                return swallow ? nil : Unmanaged.passUnretained(event)
            },
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ) else { return false }
        let opened = Port(tap: tap)
        port.withLock { $0 = opened }
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), CFMachPortCreateRunLoopSource(nil, opened.tap, 0), .commonModes)
            CFRunLoopRun()
        }
        thread.name = "CommandTab.EventTap"
        thread.qualityOfService = .userInteractive
        thread.start()
        return true
    }

    /// Layout of the keyboard used last.
    var isISO: Bool { state.withLock { $0.isISO } }

    func setSettings(_ settings: SwitcherSettings) {
        state.withLock {
            $0.settings = settings
            $0.switcher.shortcuts = settings.shortcuts(isISO: $0.isISO)
        }
    }

    /// Ends the tap. Needed when the permission is withdrawn: a dead tap never recovers by itself.
    func stop() {
        let old = port.withLock { port in
            defer { port = nil }
            return port
        }
        if let old { CFMachPortInvalidate(old.tap) }
        state.withLock {
            $0.switcher.close()
            $0.recorder = nil
        }
    }

    /// Reads the modifier keys directly, in case the tap never saw their release.
    func checkModifiers() {
        _ = send(.flagsChanged(Modifiers(CGEventSource.flagsState(.combinedSessionState))))
    }

    /// The switcher closed without a key press, for example by a click.
    func close() {
        state.withLock { $0.switcher.close() }
    }

    /// Sends the next key press to `handler` instead of the switcher; nil stops recording.
    func record(_ handler: (@MainActor @Sendable (Shortcut) -> Void)?) {
        state.withLock { $0.recorder = handler }
    }

    private func receive(_ type: CGEventType, _ event: CGEvent) -> Bool {
        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            // Without the permission, forcing the tap back on could block the keyboard.
            guard AXIsProcessTrusted() else { return false }
            if let port = port.withLock({ $0 }) { CGEvent.tapEnable(tap: port.tap, enable: true) }
            checkModifiers()
            return false
        case .flagsChanged:
            return send(.flagsChanged(Modifiers(event.flags)))
        case .keyDown:
            noteKeyboard(event.getIntegerValueField(.keyboardEventKeyboardType))
            let key = UInt16(truncatingIfNeeded: event.getIntegerValueField(.keyboardEventKeycode))
            return send(.keyDown(key, Modifiers(event.flags)))
        default:
            return false
        }
    }

    private func send(_ event: KeyEvent) -> Bool {
        let (recorder, result) = state.withLock { state -> ((@MainActor @Sendable (Shortcut) -> Void)?, (action: SwitcherAction?, swallow: Bool)) in
            if let recorder = state.recorder {
                if case .keyDown = event { return (recorder, (nil, true)) }
                return (nil, (nil, false))
            }
            return (nil, state.switcher.handle(event))
        }
        if let recorder, case .keyDown(let key, let modifiers) = event {
            DispatchQueue.main.async { recorder(Shortcut(keyCode: key, modifiers: modifiers)) }
        } else if let action = result.action {
            DispatchQueue.main.async { [onAction] in onAction(action) }
        }
        return result.swallow
    }

    /// The key under Escape differs per keyboard, and a different one can be attached at any time.
    private func noteKeyboard(_ type: Int64) {
        state.withLock {
            guard type != $0.keyboardType else { return }
            $0.keyboardType = type
            $0.isISO = Self.isISO(type)
            $0.switcher.shortcuts = $0.settings.shortcuts(isISO: $0.isISO)
        }
    }

    private static func isISO(_ keyboardType: Int64) -> Bool {
        KBGetLayoutType(Int16(truncatingIfNeeded: keyboardType)) == PhysicalKeyboardLayoutType(kKeyboardISO)
    }
}

nonisolated extension Modifiers {
    init(_ flags: CGEventFlags) {
        self = []
        if flags.contains(.maskCommand) { insert(.command) }
        if flags.contains(.maskAlternate) { insert(.option) }
        if flags.contains(.maskControl) { insert(.control) }
        if flags.contains(.maskShift) { insert(.shift) }
    }
}
