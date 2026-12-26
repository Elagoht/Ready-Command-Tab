import AppKit
import CommandTabCore
import ScreenCaptureKit
import VideoToolbox

/// Takes one still image per window while the switcher is open, and never at any other time.
final class WindowCapture {
    private(set) var cache = ThumbnailCache<CGImage>(byteLimit: 20 * 1024 * 1024)
    var onImage: (CGWindowID, CGImage) -> Void = { _, _ in }
    private var task: Task<Void, Never>?
    /// The system's capture service can take many seconds to answer, and cancelling does not end such a call.
    private var flight = SingleFlight<Request>(timeout: 10)

    private nonisolated struct Request {
        let ids: [CGWindowID]
        let size: CGSize
    }

    static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

    /// `size` is the largest image wanted, in pixels. The selected window comes first.
    func start(ids: [CGWindowID], selected: CGWindowID?, size: CGSize) {
        cancel()
        guard Self.isAllowed, !ids.isEmpty else { return }
        let ordered = ids.filter { $0 == selected } + ids.filter { $0 != selected }
        begin(flight.submit(Request(ids: ordered, size: size), at: ProcessInfo.processInfo.systemUptime))
    }

    /// Stops captures that have not started. One already running ends by itself, usually within moments.
    func cancel() {
        task?.cancel()
        task = nil
        flight.dropWaiting()
    }

    private func begin(_ run: SingleFlight<Request>.Run?) {
        guard let run else { return }
        task = Task.detached(priority: .userInitiated) {
            await Self.captureAll(run.request) { await self.received($1, for: $0) }
            await self.ended(run.id)
        }
    }

    private func received(_ image: CGImage, for id: CGWindowID) {
        guard !Task.isCancelled else { return }
        cache.insert(image, for: id, bytes: image.bytesPerRow * image.height)
        onImage(id, image)
    }

    private func ended(_ id: Int) {
        begin(flight.finish(id, at: ProcessInfo.processInfo.systemUptime))
    }

    func forget(_ id: CGWindowID) {
        cache.remove(id)
    }

    /// Screen capture windows are immutable descriptions, which the compiler cannot know.
    private nonisolated struct Target: @unchecked Sendable {
        let window: SCWindow
    }

    /// Returns only when every call to the system has ended.
    private nonisolated static func captureAll(_ request: Request, deliver: @escaping @Sendable (CGWindowID, CGImage) async -> Void) async {
        guard let content = try? await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false) else { return }
        let windows = Dictionary(content.windows.map { ($0.windowID, Target(window: $0)) }, uniquingKeysWith: { first, _ in first })
        var waiting = request.ids.compactMap { windows[$0] }[...]
        await withTaskGroup(of: Void.self) { group in
            func startNext() {
                guard !Task.isCancelled, let target = waiting.popFirst() else { return }
                group.addTask {
                    guard !Task.isCancelled, let image = await capture(target, request.size) else { return }
                    await deliver(target.window.windowID, image)
                }
            }
            for _ in 0..<4 { startNext() }
            while await group.next() != nil { startNext() }
        }
    }

    private nonisolated static func capture(_ target: Target, _ size: CGSize) async -> CGImage? {
        let frame = target.window.frame
        guard frame.width > 0, frame.height > 0 else { return nil }
        let filter = SCContentFilter(desktopIndependentWindow: target.window)
        let native = CGFloat(filter.pointPixelScale)
        let ratio = min(native, size.width / frame.width, size.height / frame.height)
        let configuration = SCStreamConfiguration()
        configuration.width = max(1, Int(frame.width * ratio))
        configuration.height = max(1, Int(frame.height * ratio))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        if let image = try? await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration) { return image }
        // The call above refuses full-screen windows whose Space is not showing; this one does not.
        guard !Task.isCancelled,
              let sample = try? await SCScreenshotManager.captureSampleBuffer(contentFilter: filter, configuration: configuration),
              let pixels = sample.imageBuffer else { return nil }
        var image: CGImage?
        VTCreateCGImageFromCVPixelBuffer(pixels, options: nil, imageOut: &image)
        return image
    }
}
