// Draws Resources/AppIcon.icns. Run: swift Scripts/make-icon.swift
import AppKit

func draw(_ side: Int) -> CGImage {
    let context = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    context.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)

    func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius) }
    func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat, _ alpha: CGFloat = 1) -> NSColor { NSColor(srgbRed: red, green: green, blue: blue, alpha: alpha) }
    func shadow(_ alpha: CGFloat, _ blur: CGFloat, _ drop: CGFloat) {
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(alpha)
        shadow.shadowBlurRadius = blur * CGFloat(side) / 1024
        shadow.shadowOffset = NSSize(width: 0, height: -drop * CGFloat(side) / 1024)
        shadow.set()
    }

    let base = rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 186)
    NSGraphicsContext.saveGraphicsState()
    shadow(0.3, 24, 12)
    color(0.2, 0.2, 0.6).setFill()
    base.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [color(0.24, 0.16, 0.62), color(0.27, 0.36, 0.95), color(0.30, 0.74, 0.98)])!.draw(in: base, angle: 60)

    func card(_ rect: NSRect, fill: [NSColor], edge: CGFloat) {
        let path = rounded(rect, 62)
        NSGraphicsContext.saveGraphicsState()
        shadow(0.28, 44, 18)
        fill[1].withAlphaComponent(1).setFill()
        if edge == 1 { path.fill() }
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(colors: fill)!.draw(in: path, angle: 90)
        NSColor.white.withAlphaComponent(edge == 1 ? 0.9 : 0.55).setStroke()
        let border = rounded(rect.insetBy(dx: 4, dy: 4), 58)
        border.lineWidth = 8
        border.stroke()
    }
    card(NSRect(x: 212, y: 430, width: 430, height: 330), fill: [color(1, 1, 1, 0.18), color(1, 1, 1, 0.38)], edge: 0)
    let front = NSRect(x: 362, y: 264, width: 450, height: 346)
    card(front, fill: [color(0.90, 0.94, 1), color(1, 1, 1)], edge: 1)
    for (index, dot) in [color(1, 0.37, 0.34), color(1, 0.74, 0.18), color(0.16, 0.79, 0.25)].enumerated() {
        dot.setFill()
        NSBezierPath(ovalIn: NSRect(x: front.minX + 44 + CGFloat(index) * 52, y: front.maxY - 76, width: 34, height: 34)).fill()
    }
    // The Tab arrow.
    let arrow = NSBezierPath()
    arrow.lineWidth = 34
    arrow.lineCapStyle = .round
    arrow.lineJoinStyle = .round
    arrow.move(to: NSPoint(x: 462, y: 388)); arrow.line(to: NSPoint(x: 662, y: 388))
    arrow.move(to: NSPoint(x: 598, y: 452)); arrow.line(to: NSPoint(x: 662, y: 388)); arrow.line(to: NSPoint(x: 598, y: 324))
    arrow.move(to: NSPoint(x: 718, y: 460)); arrow.line(to: NSPoint(x: 718, y: 316))
    color(0.27, 0.33, 0.93).setStroke()
    arrow.stroke()
    return context.makeImage()!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("CommandTab-\(getpid()).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try NSBitmapImageRep(cgImage: draw(size * scale)).representation(using: .png, properties: [:])!.write(to: set.appendingPathComponent(name))
    }
}
let tool = Process()
tool.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
tool.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try tool.run()
tool.waitUntilExit()
try FileManager.default.removeItem(at: set)
exit(tool.terminationStatus)
