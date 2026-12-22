import Testing
import Foundation
@testable import TrackerCore

struct TaskSelectionTests {
    let a = UUID(), b = UUID(), c = UUID(), d = UUID()
    var order: [UUID] { [a, b, c, d] }

    @Test func clickSelectsOnlyThatTask() {
        var s = TaskSelection()
        s.click(a)
        s.click(b)
        #expect(s.ids == [b])
        #expect(s.anchor == b)
        #expect(s.single == b)
    }

    @Test func extendReplacesSelectionAndKeepsAnchor() {
        var s = TaskSelection()
        s.click(b)
        s.extend(to: d, in: order)
        #expect(s.ids == [b, c, d])
        #expect(s.single == nil)
        s.extend(to: a, in: order)
        #expect(s.ids == [a, b])
        #expect(s.anchor == b)
    }

    @Test func toggleTwiceRestores() {
        var s = TaskSelection()
        s.click(a)
        s.toggle(c)
        #expect(s.ids == [a, c])
        #expect(s.anchor == c)
        s.toggle(c)
        #expect(s.ids == [a])
    }

    @Test func extendWithoutUsableAnchorActsAsClick() {
        var s = TaskSelection()
        s.extend(to: c, in: order)
        #expect(s.ids == [c])
        #expect(s.anchor == c)
        s.click(UUID())
        s.extend(to: b, in: order)
        #expect(s.ids == [b])
        #expect(s.anchor == b)
    }

    @Test func selectAllAndClear() {
        var s = TaskSelection()
        s.selectAll(order)
        #expect(s.ids == Set(order))
        s.clear()
        #expect(s.ids.isEmpty)
        #expect(s.anchor == nil)
    }

    @Test func pruneDropsHiddenTasksAndTheirAnchor() {
        var s = TaskSelection()
        s.click(a)
        s.toggle(b)
        s.prune(keeping: [a])
        #expect(s.ids == [a])
        #expect(s.anchor == nil)
        s.prune(keeping: [])
        #expect(s.ids.isEmpty)
    }
}
