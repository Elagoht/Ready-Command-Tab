import Testing
@testable import CommandTabCore

@Suite struct SelectionTests {
    @Test func startsOnThePreviousItem() {
        #expect(Selection(count: 3).index == 1)
    }

    @Test func singleItemAndEmptyList() {
        var one = Selection(count: 1)
        one.next()
        #expect(one.index == 0)
        var none = Selection(count: 0)
        none.next()
        none.previous()
        #expect(none.index == nil)
    }

    @Test func wrapsAtBothEnds() {
        var selection = Selection(count: 3)
        selection.next()
        selection.next()
        #expect(selection.index == 0)
        selection.previous()
        #expect(selection.index == 2)
    }

    @Test func removingTheSelectedItemSelectsItsNeighbour() {
        var middle = Selection(count: 3)
        middle.remove(at: 1)
        #expect(middle.index == 1)
        middle.remove(at: 1)
        #expect(middle.index == 0)
        middle.remove(at: 0)
        #expect(middle.index == nil)
    }

    @Test func removingAnEarlierItemKeepsTheSameItemSelected() {
        var selection = Selection(count: 3)
        selection.next()
        selection.remove(at: 0)
        #expect(selection.index == 1)
    }

    private let focused = Item.window(WindowInfo(id: 1, pid: 1, title: "", isMinimized: false, isOnVisibleSpace: true, lastFocus: 9))
    private let other = Item.app(AppInfo(pid: 2, name: "", isHidden: false, lastActive: 5))

    @Test func startsOnTheFirstItemWhenTheFrontmostAppIsNotListed() {
        #expect(Selection(items: [focused, other], frontmost: 1).index == 1)
        #expect(Selection(items: [focused, other], frontmost: 7).index == 0)
    }

    @Test func startsOnTheFirstItemWhenItIsMinimized() {
        let minimized = Item.window(WindowInfo(id: 3, pid: 1, title: "", isMinimized: true, isOnVisibleSpace: true, lastFocus: 9))
        #expect(Selection(items: [minimized, other], frontmost: 1).index == 0)
    }
}
