/// The two window server event records, press and release, that make `window` the key window of its app.
/// Apps see them as a real click, so they carry a real point far outside every window: one that is not a
/// number crashes Telegram Desktop, and one inside the window can press a button, such as close.
public func focusRecords(for window: UInt32) -> [[UInt8]] {
    let length: UInt8 = 0xf8
    let away = -10_000.0
    let press: UInt8 = 1, release: UInt8 = 2
    return [press, release].map { type in
        var record = [UInt8](repeating: 0, count: Int(length))
        record[0x04] = length
        record[0x08] = type
        // The point on the screen, then the point in the window.
        for offset in [0x10, 0x18, 0x20, 0x28] {
            withUnsafeBytes(of: away) { record.replaceSubrange(offset..<offset + 8, with: $0) }
        }
        record[0x3a] = 0x10
        withUnsafeBytes(of: window) { record.replaceSubrange(0x3c..<0x40, with: $0) }
        return record
    }
}
