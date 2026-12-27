import AppKit
import CommandTabCore

/// The floating Liquid Glass panel, built once and reused. macOS draws glass clear only in the key
/// window, so the panel becomes key while open; the current app stays active behind it.
final class SwitcherPanel {
    var onHover: (Int) -> Void = { _ in }
    var onClick: (Int) -> Void = { _ in }

    private final class KeyPanel: NSPanel {
        override var canBecomeKey: Bool { true }
    }

    private let panel: KeyPanel
    private let selection = NSGlassEffectView()
    /// A blurred layer over the clear glass; its opacity sets how matte the panel looks.
    private let frost = NSVisualEffectView()
    private static let cornerRadius: CGFloat = 36
    private let scroll = NSScrollView()
    private let content = ContentView()
    private var views: [ItemView] = []
    private var count = 0
    private var selected: Int?
    private var pointer = PointerGate(at: .zero)
    private static let margin: CGFloat = 22

    var isVisible: Bool { panel.isVisible }

    var glassFrost: Double = 0.5 {
        didSet {
            frost.alphaValue = glassFrost
            frost.isHidden = glassFrost == 0
        }
    }

    var windowNumber: Int { panel.windowNumber }

    init() {
        panel = KeyPanel(contentRect: NSRect(x: 0, y: 0, width: 600, height: 240), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .popUpMenu
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.animationBehavior = .none
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.acceptsMouseMovedEvents = true
        // Not .canJoinAllSpaces: macOS can leave such a panel on a single Space, where it then opens unseen.
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        panel.setAccessibilityLabel("CommandTab")

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.verticalScrollElasticity = .none
        scroll.documentView = content
        frost.material = .hudWindow
        frost.blendingMode = .behindWindow
        frost.state = .active
        frost.alphaValue = glassFrost
        frost.wantsLayer = true
        frost.layer?.cornerRadius = Self.cornerRadius
        frost.layer?.cornerCurve = .continuous
        frost.layer?.masksToBounds = true
        let holder = NSView()
        holder.addSubview(frost)
        holder.addSubview(scroll)
        let glass = NSGlassEffectView()
        glass.style = .clear
        glass.tintColor = NSColor.black.withAlphaComponent(0.18)
        glass.cornerRadius = Self.cornerRadius
        glass.contentView = holder
        panel.contentView = glass

        selection.cornerRadius = 22
        content.addSubview(selection)

        content.onMove = { [weak self] point in
            if let self, self.pointer.allows(NSEvent.mouseLocation), let index = self.index(at: point), index != self.selected { self.onHover(index) }
        }
        content.onClick = { [weak self] point in
            if let self, let index = self.index(at: point) { self.onClick(index) }
        }
    }

    func present(_ tiles: [Tile], selected: Int?) {
        if !panel.isVisible { pointer = PointerGate(at: NSEvent.mouseLocation) }
        layOut(tiles, selected: selected)
        if panel.isVisible { panel.displayIfNeeded() } else { panel.makeKeyAndOrderFront(nil) }
        CATransaction.flush()
    }

    private func layOut(_ tiles: [Tile], selected: Int?) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else { return }
        let area = screen.visibleFrame.insetBy(dx: 40, dy: 40)
        let frames = gridLayout(sizes: tiles.map { ItemView.size(for: $0.contentSize) }, maxWidth: area.width - 2 * Self.margin, spacing: 6)
        let grid = frames.reduce(CGRect.zero) { $0.union($1) }.size
        let size = CGSize(width: grid.width + 2 * Self.margin, height: min(grid.height + 2 * Self.margin, area.height))

        while views.count < tiles.count {
            let view = ItemView(frame: .zero)
            views.append(view)
            content.addSubview(view)
        }
        for (index, view) in views.enumerated() {
            view.isHidden = index >= tiles.count
            guard index < tiles.count else {
                view.clear()
                continue
            }
            view.frame = frames[index].offsetBy(dx: Self.margin, dy: Self.margin)
            view.show(tiles[index])
        }
        count = tiles.count
        // The content reaches the panel's edges, so the selection's shadow is never cut off.
        content.frame = CGRect(x: 0, y: 0, width: size.width, height: grid.height + 2 * Self.margin)
        let origin = CGPoint(x: (screen.visibleFrame.midX - size.width / 2).rounded(), y: (screen.visibleFrame.midY - size.height / 2).rounded())
        panel.setFrame(CGRect(origin: origin, size: size), display: false)
        scroll.frame = CGRect(origin: .zero, size: size)
        frost.frame = CGRect(origin: .zero, size: size)
        self.selected = nil
        select(selected)
    }

    /// Lays the panel out once without showing it, so the first real opening is as fast as the rest.
    func prewarm(_ tiles: [Tile]) {
        guard !panel.isVisible else { return }
        panel.alphaValue = 0
        panel.ignoresMouseEvents = true
        layOut(tiles, selected: 0)
        panel.orderFrontRegardless()
        CATransaction.flush()
        hide()
        panel.alphaValue = 1
        panel.ignoresMouseEvents = false
    }

    func select(_ index: Int?) {
        selected = index
        guard let index, index < count else {
            selection.isHidden = true
            return
        }
        selection.isHidden = false
        selection.frame = views[index].frame
        content.scrollToVisible(views[index].frame.insetBy(dx: 0, dy: -Self.margin))
    }

    func setPreview(_ image: CGImage, at index: Int) {
        if index < count { views[index].setPreview(image) }
    }

    func hide() {
        panel.orderOut(nil)
        for view in views { view.clear() }
    }

    private func index(at point: CGPoint) -> Int? {
        views.prefix(count).firstIndex { $0.frame.contains(point) }
    }

    /// Reacts to real mouse movement only: a panel that opens under a resting pointer keeps its selection.
    private final class ContentView: NSView {
        var onMove: (CGPoint) -> Void = { _ in }
        var onClick: (CGPoint) -> Void = { _ in }

        override var isFlipped: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { super.hitTest(point) == nil ? nil : self }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .activeAlways, .inVisibleRect], owner: self))
        }

        override func mouseMoved(with event: NSEvent) { onMove(convert(event.locationInWindow, from: nil)) }
        override func mouseUp(with event: NSEvent) { onClick(convert(event.locationInWindow, from: nil)) }
    }
}
