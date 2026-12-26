public struct Selection: Equatable, Sendable {
    public private(set) var index: Int?
    public private(set) var count: Int

    /// Assumes the first item is the current one, so the selection starts on the second.
    public init(count: Int) {
        self.count = count
        index = count == 0 ? nil : min(1, count - 1)
    }

    /// Starts on the first item when that item is not what the user is looking at now.
    public init(items: [Item], frontmost: Int32?) {
        self.init(count: items.count)
        guard let first = items.first else { return }
        var isCurrent = first.pid == frontmost
        if case .window(let window) = first, window.isMinimized { isCurrent = false }
        if !isCurrent { index = 0 }
    }

    public mutating func next() { move(by: 1) }

    public mutating func previous() { move(by: -1) }

    public mutating func select(_ newIndex: Int) {
        if (0..<count).contains(newIndex) { index = newIndex }
    }

    public mutating func remove(at removed: Int) {
        guard let current = index, (0..<count).contains(removed) else { return }
        count -= 1
        let shifted = removed < current ? current - 1 : current
        index = count == 0 ? nil : min(shifted, count - 1)
    }

    private mutating func move(by step: Int) {
        guard let current = index else { return }
        index = (current + step + count) % count
    }
}
