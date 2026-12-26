import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let tap = EventTap(shortcuts: [:]) { action in print(action) }
print("iso=\(EventTap.keyboardIsISO) tap=\(tap.start())")
app.run()
