/// Keeps the newest images within a fixed number of bytes.
public struct ThumbnailCache<Image> {
    public let byteLimit: Int
    public private(set) var byteCount = 0
    private var entries: [UInt32: (image: Image, bytes: Int)] = [:]
    /// Oldest first.
    private var order: [UInt32] = []

    public init(byteLimit: Int) {
        self.byteLimit = byteLimit
    }

    public subscript(id: UInt32) -> Image? { entries[id]?.image }

    public mutating func insert(_ image: Image, for id: UInt32, bytes: Int) {
        remove(id)
        guard bytes <= byteLimit else { return }
        entries[id] = (image, bytes)
        order.append(id)
        byteCount += bytes
        while byteCount > byteLimit { remove(order[0]) }
    }

    public mutating func remove(_ id: UInt32) {
        guard let entry = entries.removeValue(forKey: id) else { return }
        byteCount -= entry.bytes
        order.removeAll { $0 == id }
    }
}
