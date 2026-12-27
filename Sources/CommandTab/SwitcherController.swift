import AppKit
import CommandTabCore

/// Connects keys, lists, panel and captures.
final class SwitcherController {
    private struct Session {
        let mode: Mode
        var tiles: [Tile]
        var selection: Selection
    }

    let panel = SwitcherPanel()
    var settings = SwitcherSettings() {
        didSet { panel.glassFrost = settings.glassFrost }
    }
    /// The switcher closed without a key press.
    var onClosedWithoutKey: () -> Void = {}
    /// Asks for the modifier keys to be read again, in case their release was missed.
    var onCheckModifiers: () -> Void = {}

    private let tracker: WindowTracker
    private let activator: Activator
    private let capture = WindowCapture()
    private var session: Session?
    private var pendingShow: DispatchWorkItem?
    private var pendingCapture: DispatchWorkItem?
    private var releaseCheck: Timer?
    private var icons: [pid_t: CGImage] = [:]

    init(tracker: WindowTracker) {
        self.tracker = tracker
        activator = Activator(tracker: tracker)
        tracker.onWindowClosed = { [weak self] in self?.windowClosed($0) }
        capture.onImage = { [weak self] id, image in self?.captured(id, image) }
        panel.onHover = { [weak self] index in
            self?.session?.selection.select(index)
            self?.panel.select(index)
        }
        panel.onClick = { [weak self] index in
            guard let self, self.session != nil else { return }
            self.session?.selection.select(index)
            self.onClosedWithoutKey()
            self.confirm()
        }
    }

    func handle(_ action: SwitcherAction) {
        switch action {
        case .open(let mode, let reversed): open(mode, reversed: reversed)
        case .next: move { $0.next() }
        case .previous: move { $0.previous() }
        case .confirm: confirm()
        case .cancel: close()
        }
    }

    /// Draws icons and the panel ahead of the first use.
    func prewarm() {
        guard session == nil else { return }
        let snapshot = tracker.snapshot()
        for mode in [Mode.windows, .apps] {
            let items = buildList(mode: mode, windows: snapshot.windows, apps: snapshot.apps, frontmost: nil, settings: settings)
            if !items.isEmpty { panel.prewarm(items.map { tile(for: $0, mode: mode, windowSizes: snapshot.sizes) }) }
        }
    }

    private func open(_ mode: Mode, reversed: Bool) {
        close()
        let snapshot = tracker.snapshot()
        let front = tracker.frontmostPid
        let items = buildList(mode: mode, windows: snapshot.windows, apps: snapshot.apps, frontmost: front, settings: settings)
        guard !items.isEmpty else { return }
        icons = icons.filter { tracker.running($0.key) != nil }
        let tiles = items.map { tile(for: $0, mode: mode, windowSizes: snapshot.sizes) }
        var selection = Selection(items: items, frontmost: front)
        if reversed { selection.select(items.count - 1) }
        session = Session(mode: mode, tiles: tiles, selection: selection)
        startReleaseCheck()
        // A press released sooner than this switches without drawing the panel.
        pendingShow = schedule(after: 0.015) { $0.show() }
    }

    private func show() {
        guard let session, !session.tiles.isEmpty else { return }
        panel.present(session.tiles, selected: session.selection.index)
        guard session.mode != .apps else { return }
        // Quick switches end before this, so they never light the recording indicator.
        pendingCapture = schedule(after: 0.1) { $0.startCapture() }
    }

    private func startCapture() {
        guard let session, panel.isVisible else { return }
        // Minimised windows and windows of hidden apps have nothing new to show; keep their last image.
        let ids = session.tiles.compactMap { tile -> CGWindowID? in
            guard case .window(let window) = tile.item, !window.isMinimized, tracker.running(window.pid)?.isHidden != true else { return nil }
            return window.id
        }
        let height = Self.previewHeight(settings.previewSize)
        capture.start(ids: ids, selected: session.selection.index.flatMap { session.tiles[$0].windowID },
                      size: CGSize(width: height * Self.widestRatio * 2, height: height * 2))
    }

    private func move(_ change: (inout Selection) -> Void) {
        guard session != nil else { return }
        change(&session!.selection)
        if panel.isVisible { panel.select(session?.selection.index) }
    }

    private func confirm() {
        guard let session else { return }
        close()
        if let index = session.selection.index { activator.activate(session.tiles[index].item, mode: session.mode) }
    }

    /// Closes without switching, for example when the screen locks.
    func dismiss() {
        guard session != nil else { return }
        onClosedWithoutKey()
        close()
    }

    /// Runs only while the switcher is open, so the app stays idle otherwise.
    private func startReleaseCheck() {
        releaseCheck = Timer.scheduledTimer(withTimeInterval: 0.3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.onCheckModifiers() }
        }
    }

    private func close() {
        releaseCheck?.invalidate()
        releaseCheck = nil
        pendingShow?.cancel()
        pendingCapture?.cancel()
        capture.cancel()
        session = nil
        if panel.isVisible { panel.hide() }
    }

    private func windowClosed(_ id: CGWindowID) {
        capture.forget(id)
        guard let index = session?.tiles.firstIndex(where: { $0.windowID == id }) else { return }
        session?.tiles.remove(at: index)
        session?.selection.remove(at: index)
        guard let session else { return }
        if session.tiles.isEmpty { return dismiss() }
        if panel.isVisible { panel.present(session.tiles, selected: session.selection.index) }
    }

    private func captured(_ id: CGWindowID, _ image: CGImage) {
        guard let index = session?.tiles.firstIndex(where: { $0.windowID == id }) else { return }
        session?.tiles[index].preview = image
        panel.setPreview(image, at: index)
    }

    private func schedule(after delay: Double, _ work: @escaping (SwitcherController) -> Void) -> DispatchWorkItem {
        let item = DispatchWorkItem { [weak self] in
            if let self { work(self) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: item)
        return item
    }

    // MARK: - Tiles

    private static let widestRatio: CGFloat = 1.8

    private static func previewHeight(_ size: PreviewSize) -> CGFloat {
        switch size {
        case .small: 110
        case .medium: 160
        case .large: 220
        }
    }

    private func tile(for item: Item, mode: Mode, windowSizes: [CGWindowID: CGSize]) -> Tile {
        let name = tracker.face(of: item.pid)?.localizedName ?? ""
        let height = Self.previewHeight(settings.previewSize)
        switch item {
        case .window(let window):
            let size = windowSizes[window.id] ?? CGSize(width: 16, height: 10)
            let ratio = min(max(size.width / max(size.height, 1), 0.8), Self.widestRatio)
            let title = oneLine(window.title)
            return Tile(item: item, title: title.isEmpty ? name : title, icon: icon(item.pid),
                        preview: capture.cache[window.id], contentSize: CGSize(width: (height * ratio).rounded(), height: height))
        case .app:
            let side: CGFloat = mode == .apps ? 96 : height
            return Tile(item: item, title: name, icon: icon(item.pid), preview: nil, contentSize: CGSize(width: side, height: side))
        }
    }

    /// One small bitmap per app; the system's icon objects hold every size and cost far more.
    private func icon(_ pid: pid_t) -> CGImage? {
        if let icon = icons[pid] { return icon }
        let side = 192
        guard let image = tracker.face(of: pid)?.icon,
              let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        icons[pid] = context.makeImage()
        return icons[pid]
    }
}
