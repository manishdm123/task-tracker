import AppKit
import Foundation
import Observation
import SwiftData
import TrackerCore

/// Value snapshot of gamification state, recomputed in one place when `revision` changes.
struct ProgressSnapshot: Equatable {
    var level = 1
    var xp = 0
    var floor = 0
    var next = 0
    var streak = 0
    var freezeUsedYesterday = false
    var todayCount = 0
    var todayGoal = 3
}

@Observable @MainActor
final class AppModel {
    let service: TaskService
    let habits: HabitService
    let game: GameService
    let stats: StatsService
    let calendar: Calendar
    let clock: any TrackerCore.Clock
    /// Views read this so they re-query after each mutation.
    var revision: Int = 0 {
        didSet { refreshProgress() }
    }
    /// Level, XP, streak and daily-goal snapshot for the player card and Settings.
    private(set) var progress = ProgressSnapshot()
    /// Last week's figures while the summary card shows (spec 12.6), else nil.
    private(set) var weeklySummary: PeriodStats?
    /// Badges earned since the last toast; Task 9 shows and clears them.
    var newBadges: [BadgeID] = []
    /// Mirrors the `gamificationEnabled` setting. Every gamified view reads this one value.
    private(set) var gamificationEnabled = AppModel.storedGamificationEnabled
    var lastError: String?
    /// Presents the New Task panel (+ button and ⌘N).
    var showNewTask = false
    /// The one sidebar row highlighted under a task drag.
    var dropTarget: SidebarSelection?
    /// Presents the Badges sheet.
    var showBadges = false
    /// Tasks completed in the last ~1 s. Lists keep these rows in place (shown as completed)
    /// until a delayed `revision` bump moves them to Completed (spec 13, step 6).
    private(set) var recentlyCompleted: Set<UUID> = []
    /// The level the overlay is showing; nil when none. `LevelUpOverlay` clears it.
    var levelUp: Int?
    /// The last habit check-in and the XP it gained; habit rings float that XP.
    private(set) var lastCheckIn: CheckInGain?

    struct CheckInGain: Equatable {
        let habitID: UUID
        let xp: Int
        /// Distinguishes two check-ins with the same habit and XP.
        let serial: Int
    }

    /// The last bulk Complete and its total XP; `BulkXPFloat` floats it.
    private(set) var lastBulkGain: BulkGain?
    /// The `revision` at which the last bulk Complete started. A checkbox armed at or
    /// before it stays quiet, because the bulk action has one combined effect.
    private(set) var lastBulkRevision = -1

    struct BulkGain: Equatable {
        let xp: Int
        let serial: Int
    }

    private static let lastCelebratedLevelKey = "lastCelebratedLevel"
    private static let summaryDismissedKey = "weeklySummaryDismissedWeek"
    /// How long a completed row stays in place before it moves.
    private static let completedHold: Duration = .seconds(1)

    private static var storedGamificationEnabled: Bool {
        UserDefaults.standard.object(forKey: "gamificationEnabled") as? Bool ?? true
    }

    init(service: TaskService, habits: HabitService, game: GameService, stats: StatsService,
         calendar: Calendar, clock: any TrackerCore.Clock) {
        self.service = service
        self.habits = habits
        self.game = game
        self.stats = stats
        self.calendar = calendar
        self.clock = clock
        observeClockChanges()
        observeGamificationSetting()
        refreshProgress()
        // Badges whose condition holds at launch (for example a streak) are stored now,
        // without a toast. Their earned date is the launch time.
        evaluateBadgesSilently()
        // No overlay on first launch with existing XP.
        if UserDefaults.standard.object(forKey: Self.lastCelebratedLevelKey) == nil {
            UserDefaults.standard.set(progress.level, forKey: Self.lastCelebratedLevelKey)
        }
    }

    /// The one place `progress` is recomputed.
    private func refreshProgress() {
        do {
            let level = try game.levelProgress()
            let streak = try game.streak()
            let today = self.today
            let yesterday = today.adding(days: -1, calendar: calendar)
            progress = ProgressSnapshot(
                level: level.level, xp: level.xp, floor: level.floor, next: level.next,
                streak: streak.length,
                freezeUsedYesterday: streak.frozenDays.contains(yesterday),
                todayCount: try game.completions(on: today),
                todayGoal: try game.dailyGoal(on: today))
            weeklySummary = try currentWeeklySummary()
        } catch {
            lastError = String(describing: error)
        }
        checkLevelUp()
    }

    private func currentWeeklySummary() throws -> PeriodStats? {
        let thisWeek = calendar.startOfWeek(today).key
        let dismissed = UserDefaults.standard.object(forKey: Self.summaryDismissedKey) as? Int
        // A closed card needs no report until the next week.
        guard dismissed != thisWeek else { return nil }
        let lastWeek = try stats.report(.week, offset: -1).current
        // The bar counts include habit check-ins, so a habits-only week still counts.
        let completions = lastWeek.bars.reduce(0) { $0 + $1.count }
        return shouldShowWeeklySummary(thisWeek: thisWeek, lastDismissedWeek: dismissed,
                                       lastWeekCompletions: completions) ? lastWeek : nil
    }

    /// Closes the summary card until the next week.
    func dismissWeeklySummary() {
        UserDefaults.standard.set(calendar.startOfWeek(today).key, forKey: Self.summaryDismissedKey)
        weeklySummary = nil
    }

    /// Shows the level-up overlay once per new level. A level lost by un-completing
    /// is not celebrated again when it is regained.
    private func checkLevelUp() {
        let defaults = UserDefaults.standard
        // Unset only during init; init stores the current level right after.
        guard gamificationEnabled, defaults.object(forKey: Self.lastCelebratedLevelKey) != nil else { return }
        let celebrated = defaults.integer(forKey: Self.lastCelebratedLevelKey)
        guard progress.level > celebrated else { return }
        defaults.set(progress.level, forKey: Self.lastCelebratedLevelKey)
        levelUp = progress.level
    }

    private func observeGamificationSetting() {
        NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.syncGamificationSetting() }
        }
    }

    private func syncGamificationSetting() {
        let enabled = Self.storedGamificationEnabled
        guard enabled != gamificationEnabled else { return }
        gamificationEnabled = enabled
        // Nothing earned while off should burst at once, and nothing queued stays on screen.
        newBadges = []
        levelUp = nil
        if enabled {
            UserDefaults.standard.set(progress.level, forKey: Self.lastCelebratedLevelKey)
        } else {
            showBadges = false
        }
    }

    /// Stores badges earned without a write (launch, a new day, a clock change, wake).
    /// No toast: only writes the owner made show badges.
    private func evaluateBadgesSilently() {
        do {
            try game.evaluateBadges()
        } catch {
            lastError = String(describing: error)
        }
    }

    /// Bumps `revision` when the day rolls over, the system clock changes, or the Mac wakes,
    /// so "today" and late states refresh without a timer. It also runs the cheap,
    /// idempotent XP backfill and stores any badge found, silently.
    private func observeClockChanges() {
        let bump: @Sendable (Notification) -> Void = { [weak self] _ in
            MainActor.assumeIsolated { self?.dayOrClockChanged() }
        }
        let center = NotificationCenter.default
        for name in [Notification.Name.NSCalendarDayChanged, .NSSystemClockDidChange] {
            center.addObserver(forName: name, object: nil, queue: .main, using: bump)
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main, using: bump)
    }

    private func dayOrClockChanged() {
        do {
            try service.backfillEarnedXP()
        } catch {
            lastError = String(describing: error)
        }
        evaluateBadgesSilently()
        revision += 1
    }

    var today: Day { calendar.today(clock) }

    /// Formats a date with the app calendar and time zone.
    func format(_ date: Date, _ style: (Date.FormatStyle) -> Date.FormatStyle) -> String {
        date.formatted(style(Date.FormatStyle(calendar: calendar, timeZone: calendar.timeZone)))
    }

    /// A day range in the locale's order, such as "December 21 – 27" or "21 – 27 December".
    /// The years also show, without `withYear`, when the two days are in different years.
    func formatRange(_ first: Day, _ last: Day, withYear: Bool = false) -> String {
        let style = Date.IntervalFormatStyle(calendar: calendar, timeZone: calendar.timeZone)
            .day().month(.wide)
        return (withYear ? style.year() : style)
            .format(first.startDate(in: calendar)..<last.startDate(in: calendar))
    }

    /// Runs a throwing mutation, bumps `revision`, and surfaces any error.
    /// Returns true on success so callers can keep drafts and sheets open on failure.
    @discardableResult
    func perform(_ work: () throws -> Void) -> Bool {
        defer { revision += 1 }
        do {
            try work()
        } catch {
            lastError = String(describing: error)
            return false
        }
        // The write succeeded; a badge-evaluation failure must not report it as failed.
        do {
            let earned = try game.evaluateBadges()
            if gamificationEnabled { newBadges += earned }
        } catch {
            lastError = String(describing: error)
        }
        return true
    }

    // MARK: Shared choices

    /// Project names for the Move menu; refreshed by `RootView` on each revision.
    var projectChoices: [(id: UUID, name: String)] = []

    func refreshProjectChoices() {
        do {
            projectChoices = try service.projects().map { ($0.id, $0.name) }
        } catch {
            lastError = String(describing: error)
        }
    }

    /// Quick schedule choices shared by the When picker and the task context menu.
    /// With `hasParent`, the first choice is "Same as parent" (a subtask follows its parent).
    func quickScheduleChoices(hasParent: Bool = false) -> [(label: String, schedule: Schedule)] {
        let cal = calendar, today = today
        let sameAsParent: [(label: String, schedule: Schedule)] = hasParent ? [("Same as parent", Schedule.none)] : []
        return sameAsParent + [
            ("Today", .date(today)),
            ("Tomorrow", .date(today.adding(days: 1, calendar: cal))),
            ("This week", .week(containing: today, calendar: cal)),
            ("Next week", .week(containing: cal.startOfWeek(today).adding(days: 7, calendar: cal), calendar: cal)),
            ("This month", .month(containing: today, calendar: cal)),
            ("Next month", .month(containing: cal.endOfMonth(today).adding(days: 1, calendar: cal), calendar: cal)),
            ("Someday", Schedule.someday),
        ]
    }

    /// The live tasks with these ids, in the same order.
    func tasks(_ ids: [UUID]) -> [TaskItem] {
        do {
            return try ids.compactMap { try service.task(id: $0) }.filter { !$0.isGone }
        } catch {
            lastError = String(describing: error)
            return []
        }
    }

    /// Runs a mutation with the open project `id` as one `perform`.
    func perform(withProject id: UUID, _ work: (Project) throws -> Void) {
        perform {
            if let p = try service.projects().first(where: { $0.id == id }) { try work(p) }
        }
    }

    /// Completes a task, or asks first (through `confirm`) when it has open subtasks.
    func toggleCompletion(of task: TaskItem, confirm: (Int) -> Void) {
        if task.isCompleted {
            perform { try service.uncomplete(task) }
            return
        }
        let open = service.openDescendantCount(of: task)
        if open > 0 { confirm(open) } else { complete(task) }
    }

    /// Completes a task and, if asked, its open subtasks. Every checkbox ends here.
    func complete(_ task: TaskItem, includeOpenChildren: Bool = false) {
        var held: Set<UUID> = [task.id]
        // Only rows that were open before the write; completed ones are already in Completed.
        if includeOpenChildren { held.formUnion(service.openDescendantIDs(of: task)) }
        completeHolding(held) { try service.complete(task, includeOpenChildren: includeOpenChildren) }
    }

    /// Completes several tasks as one action: one sound and one float with the total XP.
    func completeAll(_ tasks: [TaskItem], includeOpenChildren: Bool) {
        let open = tasks.filter { !$0.isCompleted }
        guard !open.isEmpty else { return }
        var held = Set(open.map(\.id))
        if includeOpenChildren {
            for task in open { held.formUnion(service.openDescendantIDs(of: task)) }
        }
        var xp = 0
        lastBulkRevision = revision
        let saved = completeHolding(held) {
            xp = try service.bulkComplete(open, includeOpenChildren: includeOpenChildren).xp
        }
        guard saved, gamificationEnabled, xp > 0 else { return }
        lastBulkGain = BulkGain(xp: xp, serial: (lastBulkGain?.serial ?? 0) + 1)
    }

    /// Runs a completing write, plays the sound, and keeps the `held` rows in place for
    /// ~1 s before they move to Completed. Returns false when the write failed.
    @discardableResult
    private func completeHolding(_ held: Set<UUID>, _ write: () throws -> Void) -> Bool {
        let added = held.subtracting(recentlyCompleted)
        // Insert before the write: the revision bump reloads the lists, which read this set.
        recentlyCompleted.formUnion(added)
        guard perform(write) else {
            recentlyCompleted.subtract(added)
            return false
        }
        playCheckOffSound()
        Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: Self.completedHold)
            } catch {
                // Cancelled: release the rows at once rather than hold them forever.
            }
            guard let self else { return }
            recentlyCompleted.subtract(added)
            revision += 1
        }
        return true
    }

    private func playCheckOffSound() {
        let on = UserDefaults.standard.object(forKey: "checkOffSound") as? Bool ?? true
        guard on, let sound = NSSound(named: "Pop") else { return }
        sound.stop()
        sound.play()
    }

    /// Adds one check-in and records the XP it gained, so the ring can float it.
    func checkIn(_ habit: Habit) {
        let before = habitXP(for: habits.currentResult(habit))
        let saved = perform { try habits.checkIn(habit) }
        guard saved, gamificationEnabled else { return }
        let gained = habitXP(for: habits.currentResult(habit)) - before
        guard gained > 0 else { return }
        lastCheckIn = CheckInGain(habitID: habit.id, xp: gained, serial: (lastCheckIn?.serial ?? 0) + 1)
    }
}
