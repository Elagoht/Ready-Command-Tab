import AppKit
import CommandTabCore

/// What one tile shows.
struct Tile {
    let item: Item
    let title: String
    let icon: CGImage?
    var preview: CGImage?
    /// Size of the preview area, or of the icon in app mode.
    let contentSize: CGSize

    var windowID: CGWindowID? {
        if case .window(let window) = item { return window.id }
        return nil
    }
}

final class ItemView: NSView {
    static let padding: CGFloat = 10
    static let titleHeight: CGFloat = 26

    static func size(for content: CGSize) -> CGSize {
        CGSize(width: content.width + 2 * padding, height: content.height + 2 * padding + titleHeight)
    }

    private let highlight = CALayer()
    private let picture = CALayer()
    private let badge = CALayer()
    private let label = NSTextField(labelWithString: "")
    private var tile: Tile?

    var isSelected = false {
        didSet { highlight.isHidden = !isSelected }
    }

    override var isFlipped: Bool { true }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        highlight.cornerRadius = 14
        highlight.cornerCurve = .continuous
        highlight.isHidden = true
        picture.contentsGravity = .resizeAspect
        picture.cornerRadius = 8
        picture.cornerCurve = .continuous
        badge.contentsGravity = .resizeAspect
        for part in [highlight, picture, badge] {
            // Tiles must follow the keys at once, not fade.
            part.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull(), "backgroundColor": NSNull()]
            layer?.addSublayer(part)
        }
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.lineBreakMode = .byTruncatingTail
        label.maximumNumberOfLines = 1
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("not used") }

    func show(_ tile: Tile) {
        self.tile = tile
        label.stringValue = tile.title
        setAccessibilityLabel(tile.title)
        updateColors()
        layoutParts()
    }

    func setPreview(_ image: CGImage) {
        tile?.preview = image
        layoutParts()
    }

    /// Lets go of the images while the panel is closed.
    func clear() {
        tile = nil
        picture.contents = nil
        badge.contents = nil
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateColors()
    }

    private func updateColors() {
        effectiveAppearance.performAsCurrentDrawingAppearance {
            highlight.backgroundColor = NSColor.controlAccentColor.withAlphaComponent(0.45).cgColor
        }
    }

    private func layoutParts() {
        guard let tile else { return }
        let scale = window?.backingScaleFactor ?? 2
        let area = CGRect(x: Self.padding, y: Self.padding, width: bounds.width - 2 * Self.padding, height: tile.contentSize.height)
        highlight.frame = bounds
        for part in [picture, badge] { part.contentsScale = scale }

        let isWindow = tile.windowID != nil
        if isWindow, let preview = tile.preview {
            picture.contents = preview
            // Fit the frame to the image, so the rounded corners land on the window itself.
            let ratio = min(area.width / CGFloat(preview.width), area.height / CGFloat(preview.height))
            let size = CGSize(width: CGFloat(preview.width) * ratio, height: CGFloat(preview.height) * ratio)
            picture.frame = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
            picture.masksToBounds = true
        } else {
            picture.contents = tile.icon
            let side = isWindow ? min(area.width, area.height, 96) : min(area.width, area.height)
            picture.frame = CGRect(x: area.midX - side / 2, y: area.midY - side / 2, width: side, height: side)
            picture.masksToBounds = false
        }

        badge.isHidden = !isWindow
        badge.contents = isWindow ? tile.icon : nil
        let badgeSide: CGFloat = 18, gap: CGFloat = isWindow ? 6 : 0
        let lead = isWindow ? badgeSide + gap : 0
        let textSize = label.attributedStringValue.size()
        let textWidth = min(ceil(textSize.width) + 6, area.width - lead) // The cell insets its text.
        let height = ceil(textSize.height)
        let x = area.midX - (textWidth + lead) / 2
        let middle = area.maxY + 4 + Self.titleHeight / 2
        badge.frame = CGRect(x: x, y: middle - badgeSide / 2, width: badgeSide, height: badgeSide)
        label.frame = CGRect(x: x + lead, y: middle - height / 2, width: textWidth, height: height)
    }
}
