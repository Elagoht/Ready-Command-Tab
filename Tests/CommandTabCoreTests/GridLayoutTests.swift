import CoreGraphics
import Testing
@testable import CommandTabCore

@Suite struct GridLayoutTests {
    private let tile = CGSize(width: 100, height: 80)

    @Test func oneRowRunsLeftToRight() {
        let frames = gridLayout(sizes: [tile, tile, tile], maxWidth: 400, spacing: 10)
        #expect(frames.map(\.origin) == [CGPoint(x: 0, y: 0), CGPoint(x: 110, y: 0), CGPoint(x: 220, y: 0)])
    }

    @Test func wrapsToANewRowAndCentresTheShortOne() {
        let frames = gridLayout(sizes: [tile, tile, tile], maxWidth: 210, spacing: 10)
        #expect(frames[1].origin == CGPoint(x: 110, y: 0))
        #expect(frames[2].origin == CGPoint(x: 55, y: 90))
    }

    @Test func tooWideItemIsLimitedToTheWidth() {
        let frames = gridLayout(sizes: [CGSize(width: 900, height: 80), tile], maxWidth: 300, spacing: 10)
        #expect(frames[0] == CGRect(x: 0, y: 0, width: 300, height: 80))
        #expect(frames[1].origin == CGPoint(x: 100, y: 90))
    }

    @Test func emptyListHasNoFrames() {
        #expect(gridLayout(sizes: [], maxWidth: 300, spacing: 10) == [])
    }
}
