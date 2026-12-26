import AppKit
import Carbon.HIToolbox
import CommandTabCore
import Synchronization

/// Session-wide key listener. It runs on its own thread, so a busy main thread never delays typing,
/// and it dies with the process, which gives the system shortcuts back even after a crash.
nonisolated final class EventTap: Sendable {
    private struct State {
        var switcher: SwitcherState
        var recorder: (@MainActor @Sendable (Shortcut) -> Void)?
    }

    /// Core Foundation ports may be used from any thread, which the compiler cannot know.
    private struct Port: @unchecked Sendable {
        let tap: CFMachPort
    }

    private let state: Mutex<State>
    private let port = Mutex<Port?>(nil)
    private let onAction: @MainActor @Sendable (SwitcherAction) -> Void

    init(shortcuts: [Mode: Shortcut], onAction: @escaping @MainActor @Sendable (SwitcherAction) -> Void) {
        state = Mutex(State(switcher: SwitcherState(shortcuts: shortcuts)))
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

    func setShortcuts(_ shortcuts: [Mode: Shortcut]) {
        state.withLock { $0.switcher.shortcuts = shortcuts }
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
            if let port = port.withLock({ $0 }) { CGEvent.tapEnable(tap: port.tap, enable: true) }
            // The key release may have been missed meanwhile; without this the panel could stay open.
            _ = send(.flagsChanged(Modifiers(CGEventSource.flagsState(.combinedSessionState))))
            return false
        case .flagsChanged:
            return send(.flagsChanged(Modifiers(event.flags)))
        case .keyDown:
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

    static var keyboardIsISO: Bool {
        KBGetLayoutType(Int16(LMGetKbdType())) == PhysicalKeyboardLayoutType(kKeyboardISO)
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
