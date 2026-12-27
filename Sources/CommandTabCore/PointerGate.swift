import CoreGraphics

/// Ignores the pointer until it has clearly moved since the switcher opened, so that a hand resting on
/// the mouse does not change the selection.
public struct PointerGate {
    private let start: CGPoint
    private var isOpen = false

    public init(at start: CGPoint) {
        self.start = start
    }

    public mutating func allows(_ point: CGPoint) -> Bool {
        if hypot(point.x - start.x, point.y - start.y) > 12 { isOpen = true }
        return isOpen
    }
}
