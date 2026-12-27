import Testing
@testable import CommandTabCore

@Suite struct FocusRecordTests {
    private func number(_ record: [UInt8], at offset: Int) -> Double {
        record.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: offset, as: Double.self) }
    }

    @Test func pressAndReleaseNameTheWindow() {
        let records = focusRecords(for: 0x0102_0304)
        #expect(records.map { $0[0x08] } == [1, 2])
        for record in records {
            #expect(record[0x04] == 0xf8)
            #expect(record.count >= 0xf8)
            #expect(Array(record[0x3c..<0x40]) == [4, 3, 2, 1])
        }
    }

    /// Telegram Desktop crashes on a location that is not a number, and web apps from Chrome
    /// close when the press lands on their close button.
    @Test func pressIsAtARealPointOutsideAnyWindow() {
        for record in focusRecords(for: 7) {
            for offset in [0x10, 0x18, 0x20, 0x28] {
                let value = number(record, at: offset)
                #expect(value.isFinite)
                #expect(value < -1000)
            }
        }
    }
}
