import CoreGraphics
import Testing
@testable import CommandTabCore

@Suite struct PointerGateTests {
    @Test func smallMovementAfterOpeningIsIgnored() {
        var gate = PointerGate(at: CGPoint(x: 100, y: 100))
        #expect(gate.allows(CGPoint(x: 106, y: 104)) == false)
        #expect(gate.allows(CGPoint(x: 95, y: 97)) == false)
    }

    @Test func realMovementOpensTheGateForGood() {
        var gate = PointerGate(at: CGPoint(x: 100, y: 100))
        #expect(gate.allows(CGPoint(x: 130, y: 100)) == true)
        #expect(gate.allows(CGPoint(x: 101, y: 100)) == true)
    }
}
