import AppKit

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let tracker = WindowTracker()
tracker.start()
app.run()
