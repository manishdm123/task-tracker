import Testing
import Foundation
import SwiftData
@testable import TrackerCore

@MainActor
struct ModelTests {
    func makeContext() throws -> ModelContext {
        ModelContext(try TrackerStore.makeContainer(inMemory: true, cloudKitContainerID: nil))
    }

    @Test func habitCodableFieldsRoundTrip() throws {
        let ctx = try makeContext()
        let habit = Habit()
        #expect(habit.period == .week)
        habit.targetChanges = [TargetChange(effectiveDayKey: 20261221, target: 3)]
        habit.pauseRanges = [PauseRange(startKey: 20261223, endKey: nil)]
        ctx.insert(habit)
        try ctx.save()
        let fetched = try ctx.fetch(FetchDescriptor<Habit>())
        #expect(fetched.count == 1)
        #expect(fetched[0].targetChanges == [TargetChange(effectiveDayKey: 20261221, target: 3)])
        #expect(fetched[0].pauseRanges == [PauseRange(startKey: 20261223, endKey: nil)])
        #expect(fetched[0].period == .week)
    }

    @Test func badBlobDecodesToEmpty() throws {
        let habit = Habit()
        habit.targetChangesData = Data("not json".utf8)
        habit.pauseRangesData = Data("{".utf8)
        #expect(habit.targetChanges.isEmpty)
        #expect(habit.pauseRanges.isEmpty)
    }

    @Test func habitDaysCascadeOnDelete() throws {
        let ctx = try makeContext()
        let habit = Habit()
        ctx.insert(habit)
        for key in [20261221, 20261222] {
            let day = HabitDay()
            day.dayKey = key
            day.count = 1
            ctx.insert(day)
            day.habit = habit
        }
        try ctx.save()
        #expect(try ctx.fetch(FetchDescriptor<HabitDay>()).count == 2)
        ctx.delete(habit)
        try ctx.save()
        #expect(try ctx.fetch(FetchDescriptor<HabitDay>()).isEmpty)
    }

    @Test func newFieldsDefaultToZero() {
        #expect(TaskItem().earnedXP == 0)
        #expect(Project().earnedXP == 0)
    }

    @Test func goalChangeAndBadgeDefaults() throws {
        let ctx = try makeContext()
        ctx.insert(GoalChange())
        ctx.insert(EarnedBadge())
        try ctx.save()
        #expect(try ctx.fetch(FetchDescriptor<GoalChange>())[0].goal == 3)
        #expect(try ctx.fetch(FetchDescriptor<EarnedBadge>())[0].badgeId == "")
    }
}
