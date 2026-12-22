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

    @Test func tapWithModifiers() {
        var s = TaskSelection()
        s.tap(a, in: order, command: false, shift: false)
        s.tap(c, in: order, command: true, shift: false)
        #expect(s.ids == [a, c])
        #expect(s.isMultiple)
        s.tap(d, in: order, command: false, shift: true)
        #expect(s.ids == [c, d])
        s.tap(b, in: order, command: false, shift: false)
        #expect(s.ids == [b])
        #expect(!s.isMultiple)
    }

    @Test func completedTaskNeverJoinsAMultiSelection() {
        let done = UUID()
        for (command, shift) in [(true, false), (false, true), (true, true)] {
            var s = TaskSelection()
            s.selectAll(order)
            s.tap(done, in: order, command: command, shift: shift)
            #expect(s.ids == [done])
            s.tap(b, in: order, command: command, shift: shift)
            #expect(s.ids == [b])
        }
    }

    @Test func reloadPrunesOnlyAMultiSelection() {
        var s = TaskSelection()
        s.click(a)
        s.listReloaded(visible: [b])
        #expect(s.single == a)
        s.toggle(b)
        s.toggle(c)
        s.listReloaded(visible: [b, c, d])
        #expect(s.ids == [b, c])
        s.listReloaded(visible: [d])
        #expect(s.ids.isEmpty)
    }

    @Test func removeDropsDeletedTasksAndKeepsAnotherAnchor() {
        var s = TaskSelection()
        s.selectAll([a, b])
        s.toggle(c)
        s.toggle(c)
        s.remove([a])
        #expect(s.ids == [b])
        #expect(s.anchor == c)
        s.remove([b, c])
        #expect(s.ids.isEmpty)
        #expect(s.anchor == nil)
    }

    @Test func selectAllGivesShiftClickAnAnchor() {
        var s = TaskSelection()
        s.selectAll(order)
        #expect(s.anchor == a)
        s.extend(to: b, in: order)
        #expect(s.ids == [a, b])

        s.click(c)
        s.selectAll(order)
        #expect(s.anchor == c)

        s.click(UUID())
        s.selectAll(order)
        #expect(s.anchor == a)
    }
}
