# Phase 2 — Habits and Gamification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** "No date" and "Someday" become one thing (owner request). Then the owner tracks habits ("do X, Y times per day / week / month") from the sidebar, earns XP and levels for tasks, habits and completed projects, keeps a daily-goal streak protected by weekly freezes, collects badges, and sees a satisfying check-off — all derived from small stored records, with the past frozen.

**Architecture:** All rules (XP table, level curve, habit periods, goal history, streak and freezes, badge triggers) are pure functions in `TrackerCore`, tested with `swift test`. Two new services sit next to `TaskService` on the same `ModelContext`: `HabitService` (habit records and check-ins) and `GameService` (XP totals, levels, daily goal, streak, badges). The SwiftUI app adds the player card, a Habits sidebar section and page, project completion, a Badges view, a minimal Settings window, and the check-off effect.

**Tech Stack:** Swift 6, SwiftUI, SwiftData (+ CloudKit private DB), Swift Testing, XcodeGen. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-21-task-tracker-design.md` — sections 8 (player card, Habits section, footer), 10.2 (complete project), 11, 12 (except 12.6), 13, 18 (Habit, HabitDay, GoalChange, EarnedBadge).

## Roadmap position

| Phase | Plan | Status |
|---|---|---|
| 1 | Core, tasks, projects, views, New Task panel, note log | Done (on `main`) |
| **2 (this plan)** | Habits + gamification, check-off effect, player card, complete project | — |
| 3 | Overview (Now + History), Upcoming timeline, multi-select, drag, weekly summary (12.6) | Later |
| 4 | Mac extras, full Settings, dark palette, keyboard | Later |
| 5 | MCP | Later |

## Global Constraints

Everything in the Phase 1 plan's Global Constraints still binds (macOS 15.0, Swift 6, Monday-first weeks, `yyyymmdd` day keys, CloudKit model rules, injected `Clock`/`Calendar`, no event logs, light palette). In addition:

- **XP table (spec 12.2), exact values:** top-level task **+10**; subtask **+5**; late or rescued task **+15** (instead of +10/+5); habit check-in **+5**, capped at the habit's target per period; habit ring filled for a period **+20**; project completed **+50**.
- **No action subtracts XP**, except undoing the action that gave it (un-complete a task, remove a check-in, reopen a project).
- **The past is frozen.** A settings change (daily goal, habit target) or a delete never changes XP, levels, goal results, streaks or badges already earned for past days or periods.
- **Level curve (spec 12.3):** threshold `T(N) = 50 × N × (N + 1) / 2` → 50, 150, 300, 500, 750 … Displayed level = 1 + the number of thresholds reached. 0 XP = Level 1 (bar 0 / 50); 340 XP = Level 4 (bar "340 / 500 XP").
- **Daily goal:** default **3**. A day's count = tasks completed that day (archived ones included) + habits with at least one check-in that day (each habit counts at most 1).
- **Freezes:** at most **one per calendar week (Mon–Sun)**, used automatically on a missed day inside a streak. Computed, never stored.
- **Habit periods:** day periods reset at local midnight; week periods on Monday; month periods on the 1st.
- **Badges** are stored once earned (`badgeId`, `earnedAt`) and never removed.
- **Duplicates from two devices** (`HabitDay` for the same habit and day, `GoalChange` for the same day, `EarnedBadge` with the same id) are merged on read and compacted on the next write.
- **Reduce motion:** the check-off burst and the floating XP text become a simple fade.
- At most one notification per day (none are added in this phase).

## Owner decision in this plan

- **2026-12-21 — No date is Someday.** A task without a date is a Someday task: it shows in the Someday list and in its project's Someday section. There is no separate "No date" choice or section. A subtask can still have no date of its own: it then follows its parent ("Same as parent"), as before. (Task 0; add to spec §22.)

- **2026-12-21 — Gamification can be turned off.** Settings has a **Gamification** switch (default on). When off, the app hides XP, levels, the XP bar, streak, daily-goal dots, badges (trophy button, toasts, Badges view), the level-up overlay, XP labels in completed lists, and the check-off burst and "+N XP" float. Tasks, projects, habits, habit rings and stats, and the plain check-off (fill, strikethrough, ~1 s before the row moves) stay. Progress keeps counting while off (XP is stored or derived as usual, badges are still evaluated and stored silently), so turning it back on shows everything earned, with no level-up or badge burst for what happened while off. (Tasks 6, 7, 9; add to spec §12 and §22.)

## Builder calls in this plan (add each to spec §22 in Task 1)

1. **Frozen task and project XP:** `TaskItem.earnedXP` and `Project.earnedXP` (Int, default 0) are set at completion and set to 0 on un-complete or reopen. XP total = their sum (archived included) + habit XP. This keeps the XP of a completed subtask stable if it is later moved or its parent rescheduled. One-time backfill on launch for tasks completed in Phase 1.
2. **Frozen habit targets:** editing a habit's target appends a target change `(effectiveDay, target)`. A period uses the newest change whose effective day is on or before the period's **last** day (so the current period gets the new target; past periods keep theirs). The period kind (day / week / month) cannot be changed after creation; the owner creates a new habit for that.
3. **Paused periods:** a period that contains any paused day is "paused": it is shown hatched and excluded from % hit, best run and ring badges. Check-ins are disabled in the UI while paused. XP already earned in it stays.
4. **"Zero late" badge precondition:** a hidden badge `late5Seen` is stored the first time the total late count across projects is 5 or more. `zeroLate` is earned when `late5Seen` exists and the total late count is 0.
5. **Level-up overlay shows once:** the last level shown is kept in local `UserDefaults` (`lastCelebratedLevel`), not in the synced store.
6. **Minimal Settings window in Phase 2:** Gamification (toggle, default on), Daily goal (stepper 1–10, hidden when Gamification is off) and Check-off sound (toggle, default on). The full Settings window is Phase 4.
7. **The Gamification switch is stored per Mac** (`UserDefaults` key `gamificationEnabled`), not synced. Phase 4 may move settings to the synced store when the iPhone app comes.

## Review Focus

0. **Subtask with no date of its own under a Someday parent, then moved to another project:** before the move it follows the parent (Someday); after the move it is top-level and still shows in Someday, never in a time view and never late. → test in Task 0.

1. **Two misses in one calendar week:** goal met Mon–Wed, missed Thu and Fri, met Sat → only one freeze in that week, so the streak breaks on Fri and the current streak is 1 (Sat). Missed Sun and the next Mon instead → each uses its own week's freeze; the streak survives. → tests in Task 4.
2. **Goal raised today:** goal 3 until yesterday, owner sets 5 today; yesterday had 3 completions → yesterday stays "met", the streak is unchanged. → test in Task 4.
3. **Check-ins from two Macs on one day:** two `HabitDay` rows (count 1 each) for one habit and day, target 1/day → day count 2, XP +5 (capped) +20 ring, not +10. After the next check-in write, one row remains with count 3. → tests in Task 3.
4. **Un-complete then re-complete on the same day:** XP returns to the same total (no double count), today's goal count goes down and back up, a badge earned by the first completion stays earned. → tests in Tasks 2 and 5.
5. **Weekly habit across a month boundary with a pause:** a week Mon 28 Dec – Sun 3 Jan counts as one period; pausing Wed 30 Dec makes that period paused (excluded from % hit and best run) but check-ins already made keep their XP. → tests in Task 3.

---

## File Structure

```
Packages/TrackerCore/Sources/TrackerCore/
├── Model/Habit.swift              # Habit, HabitPeriod, TargetChange, PauseRange (Task 1)
├── Model/HabitDay.swift           # HabitDay (Task 1)
├── Model/GoalChange.swift         # GoalChange (Task 1)
├── Model/EarnedBadge.swift        # EarnedBadge (Task 1)
├── Model/TaskItem.swift           # + earnedXP (Task 1)
├── Model/Project.swift            # + earnedXP (Task 1)
├── Model/TrackerStore.swift       # schema + 4 models (Task 1)
├── Gamification/XPRules.swift     # XP table (Task 2)
├── Gamification/Levels.swift      # level curve (Task 2)
├── Gamification/HabitPeriods.swift# period bounds, ring math, runs (Task 3)
├── Gamification/Streak.swift      # goal-met days, freezes, streak (Task 4)
├── Gamification/Badges.swift      # Badge catalogue + trigger rules (Task 5)
├── Services/TaskService.swift     # earnedXP on complete, project completion (Task 2)
├── Services/HabitService.swift    # habits and check-ins (Task 3)
└── Services/GameService.swift     # XP total, goal history, streak, badges (Tasks 4–5)
Packages/TrackerCore/Tests/TrackerCoreTests/
├── XPAndLevelTests.swift          # Task 2
├── HabitTests.swift               # Task 3
├── StreakTests.swift              # Task 4
└── BadgeTests.swift               # Task 5
App/Sources/
├── AppModel.swift                 # + habits, game, celebration state (Tasks 6–9)
├── Sidebar/PlayerCard.swift       # Task 6
├── Sidebar/SidebarView.swift      # player card, Habits section, footer (Tasks 6, 8)
├── Settings/SettingsView.swift    # daily goal + sound (Task 6)
├── Lists/ProjectView.swift        # Complete project, XP in Completed rows (Task 7)
├── Sidebar/CompleteProjectSheet.swift # Task 7
├── Habits/HabitRing.swift         # Task 8
├── Habits/HabitSheet.swift        # new / edit habit (Task 8)
├── Habits/HabitView.swift         # habit page: ring, heatmap, stats, pause (Task 8)
├── Effects/CheckOffEffect.swift   # burst, float, sound (Task 9)
├── Effects/LevelUpOverlay.swift   # Task 9
├── Badges/BadgesView.swift        # Task 9
└── Debug/SampleData.swift         # + habits with history (Task 8)
```

---

### Task 0: No date is Someday (owner request)

**Files:**
- Modify: `Packages/TrackerCore/Sources/TrackerCore/Services/TaskService.swift`, `Schedule/Views.swift`, `Schedule/ScheduleLabel.swift`
- Modify: `App/Sources/AppModel.swift` (quick choices), `App/Sources/NewTask/NewTaskPanel.swift`, `App/Sources/NewTask/WhenPicker.swift`, `App/Sources/Components/TaskActions.swift` (Reschedule menu), `App/Sources/Lists/ProjectView.swift`, `App/Sources/ScheduleLabel.swift`, `App/Sources/Lists/TimeListView.swift`, `App/Sources/Debug/SampleData.swift`
- Modify: spec §2 (goal 1), §9.1, §9.2, §9.5, §9.6, §9.7, §17.4 (`create_task` schedule note), §22
- Test: `Tests/TrackerCoreTests/TaskServiceTaskTests.swift`, `Tests/TrackerCoreTests/ViewsTests.swift`

**Interfaces:**
- Stored `ScheduleKind.none` stays, but only means "same as parent" on a subtask.
- `TaskService.effectiveSchedule(_:)`: a task with `.none` and no parent (or a parent it no longer nests under, per the Phase 1 top-level rule) is `.someday`. Every view, section, label and late check already goes through `effectiveSchedule`, so this is the single rule.
- `TaskService.createTask` and `reschedule`: a top-level task given `.none` is stored as `.someday`. `move` (which detaches a subtask) converts a detached `.none` task to `.someday`.
- `func normalizeNoDate() throws -> Int` — one-time on launch: top-level open or completed tasks stored as `.none` become `.someday`; returns the count; idempotent.
- `ProjectSection.noDate` is removed; such tasks are in `.someday`.
- App: the When picker and the Reschedule menu drop "No date". When the New Task panel has an Inside parent, the first quick choice is "Same as parent" (`.none`) and it is the default; otherwise the default is **Someday**. Labels: a top-level task never shows "No date"; Someday shows "Someday". The Someday list's empty text: "Nothing parked here."
- Sample data: "Choose bathroom fixtures" becomes Someday.

- [ ] **Step 1: Write failing tests** (FixedClock Mon 21 Dec 2026 10:00):
  - `topLevelNoneIsSomeday`: `createTask(... schedule: .none, parent: nil)` → stored kind `.someday`; it is in `openTasks(in: .someday)`; `sections(for:)` lists it under `.someday`.
  - `subtaskNoneFollowsParent`: parent `.date(23 Dec)`, child `.none` → child stored `.none`, `effectiveSchedule(child) == .date(23 Dec)`.
  - `movedSubtaskBecomesSomeday` (Review Focus 0): parent `.someday` with child `.none`; `move(child, to: Work)` → child kind `.someday`, in `openTasks(in: .someday)`, `isLate == false`.
  - `normalizeIsIdempotent`: two top-level tasks stored `.none` directly (bypass the service) → `normalizeNoDate() == 2`, then `== 0`; a subtask with `.none` is untouched.
  - `noNoDateSection`: `ProjectSection.allCases` has no `noDate`.
- [ ] **Step 2: Run** `swift test`. Expected: FAIL on the new tests.
- [ ] **Step 3: Implement** core, then app. Call `normalizeNoDate()` on launch after `ensureDefaultProject()`.
- [ ] **Step 4: Run** `swift test` and build. Expected: all PASS, `** BUILD SUCCEEDED **`, no App warnings. Launch check.
- [ ] **Step 5: Update the spec** sections listed above and add the owner decision to §22.
- [ ] **Step 6: Commit** `"Treat no date as Someday"`.

---

### Task 1: Data model for habits and progress

**Files:**
- Create: `Model/Habit.swift`, `Model/HabitDay.swift`, `Model/GoalChange.swift`, `Model/EarnedBadge.swift`
- Modify: `Model/TaskItem.swift`, `Model/Project.swift`, `Model/TrackerStore.swift`, spec §18 and §22
- Test: `Tests/TrackerCoreTests/ModelTests.swift` (existing suite file for model round-trips; create if absent)

**Interfaces:**
- Produces:
  - `public enum HabitPeriod: String, Codable, Sendable { case day, week, month }`
  - `public struct TargetChange: Codable, Hashable, Sendable { public var effectiveDayKey: Int; public var target: Int }`
  - `public struct PauseRange: Codable, Hashable, Sendable { public var startKey: Int; public var endKey: Int? }` — `endKey == nil` while paused; both ends inclusive.
  - `@Model Habit`: `id: UUID`, `name: String = ""`, `icon: String = "checkmark.circle"`, `colorHex: String = "#7c5cff"`, `periodRaw: String = "week"`, `targetChangesData: Data?`, `pauseRangesData: Data?`, `archived: Bool = false`, `createdAt: Date = .distantPast`, `sortOrder: Int = 0`, `days: [HabitDay]? = []` (cascade, inverse `HabitDay.habit`). Computed: `period: HabitPeriod`, `targetChanges: [TargetChange]` (get/set via JSON), `pauseRanges: [PauseRange]`.
  - `@Model HabitDay`: `id: UUID`, `habit: Habit?`, `dayKey: Int = 0`, `count: Int = 0`.
  - `@Model GoalChange`: `id: UUID`, `effectiveDayKey: Int = 0`, `goal: Int = 3`, `createdAt: Date = .distantPast`.
  - `@Model EarnedBadge`: `id: UUID`, `badgeId: String = ""`, `earnedAt: Date = .distantPast`.
  - `TaskItem.earnedXP: Int = 0`, `Project.earnedXP: Int = 0`.
  - `TrackerStore.schema` includes all seven models.

- [ ] **Step 1: Write failing tests** (in-memory container):
  - `habitCodableFieldsRoundTrip`: set `targetChanges = [TargetChange(effectiveDayKey: 20261221, target: 3)]`, `pauseRanges = [PauseRange(startKey: 20261223, endKey: nil)]`, save, fetch → equal values; `period == .week` by default.
  - `habitDaysCascadeOnDelete`: habit with 2 `HabitDay` → delete habit, save → 0 `HabitDay` rows.
  - `newFieldsDefaultToZero`: a fresh `TaskItem` and `Project` have `earnedXP == 0`.
- [ ] **Step 2: Run** `swift test --filter ModelTests`. Expected: FAIL (types missing).
- [ ] **Step 3: Implement** the models. Decode errors in the JSON getters return `[]` (the store must never crash on a bad blob).
- [ ] **Step 4: Run** `swift test`. Expected: all PASS (Phase 1 tests unchanged).
- [ ] **Step 5: Update the spec:** §18 adds `earnedXP` to Project and TaskItem and `targetChanges` to Habit; §22 adds the six "Builder calls" above, dated 2026-12-21, "Builder, Phase 2 plan".
- [ ] **Step 6: Commit** `"Add habit, goal and badge models; earned XP fields"`.

---

### Task 2: XP table, levels, frozen task XP and project completion

**Files:**
- Create: `Gamification/XPRules.swift`, `Gamification/Levels.swift`
- Modify: `Services/TaskService.swift`
- Test: `Tests/TrackerCoreTests/XPAndLevelTests.swift`

**Interfaces:**
- Consumes: Task 1 fields; `TaskService.isLate`.
- Produces:
  - `public enum XPRules { static let topLevelTask = 10, subtask = 5, lateOrRescued = 15, checkIn = 5, ringBonus = 20, project = 50; static func taskXP(isSubtask: Bool, wasLate: Bool, rescued: Bool) -> Int }`
  - `public struct LevelProgress: Equatable, Sendable { public let level: Int; public let xp: Int; public let floor: Int; public let next: Int }` (`floor`/`next` = thresholds around `xp`; floor is 0 at Level 1)
  - `public enum Levels { static func threshold(_ n: Int) -> Int; static func progress(forXP: Int) -> LevelProgress }`
  - `TaskService.complete` sets `earnedXP` for every task it completes (each child judged on its own); it no longer touches a task that is already completed (fixes Phase 1 deferred minor). `uncomplete` sets `earnedXP = 0`.
  - `TaskService.reschedule` sets `rescued` only for open tasks (fixes Phase 1 deferred minor).
  - `func backfillEarnedXP() throws -> Int` — for completed tasks with `earnedXP == 0`, set XP from current rules; returns how many changed. Idempotent.
  - `enum OpenTaskChoice { case complete; case move(to: Project) }`
  - `func completeProject(_ p: Project, openTasks: OpenTaskChoice) throws` — throws `TaskServiceError.cannotCompleteDefault` for General; handles open tasks first; sets `completedAt`, `earnedXP = 50`.
  - `func reopenProject(_ p: Project) throws` — `completedAt = nil`, `earnedXP = 0`.
  - `func projects(includeArchived:)` excludes completed projects; new `func completedProjects() throws -> [Project]` newest first.

- [ ] **Step 1: Write failing tests** (FixedClock Mon 21 Dec 2026 10:00):
  - `xpTable`: `taskXP(isSubtask: false, wasLate: false, rescued: false) == 10`; subtask `== 5`; `wasLate: true` → 15 for both levels; `rescued: true` → 15.
  - `levelCurve`: thresholds 1…5 → `[50, 150, 300, 500, 750]`; `progress(forXP: 0)` → level 1, floor 0, next 50; `progress(forXP: 50)` → level 2, floor 50, next 150; `progress(forXP: 340)` → level 4, floor 300, next 500.
  - `completeStoresXP`: top-level on time → 10; subtask → 5; task dated 18 Dec (late) → 15; rescued task completed on time → 15.
  - `uncompleteRemovesXP` (Review Focus 4): complete → 10; uncomplete → 0; complete again → 10.
  - `completeSkipsAlreadyDone`: complete a child at 09:00, then complete the parent with `includeOpenChildren: true` at 10:00 → the child keeps its 09:00 `completedAt` and its XP.
  - `rescheduleCompletedKeepsRescued`: a completed late task rescheduled → `rescued` unchanged.
  - `backfillIsIdempotent`: two completed tasks with `earnedXP == 0` → `backfillEarnedXP() == 2`; second call `== 0`.
  - `completeProjectEarly`: project with 1 done + 2 open; `.complete` → all 3 done, project `earnedXP == 50`, `completedProjects()` contains it, `projects()` does not. `.move(to: General)` variant → open tasks in General, open.
  - `defaultProjectCannotComplete`: completing General throws `.cannotCompleteDefault`.
  - `reopenProjectRemovesXP`: reopen → `earnedXP == 0`, back in `projects()`.
- [ ] **Step 2: Run** `swift test --filter XPAndLevelTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** `wasLate` = `isLate(task)` evaluated before `completedAt` is set. Use the existing `commit()` helper for every save.
- [ ] **Step 4: Run** `swift test`. Expected: all PASS. Update the Phase 1 tests that assumed `complete` re-stamps a completed task, if any, and note it in the report.
- [ ] **Step 5: Commit** `"Add XP table, level curve, frozen task XP and project completion"`.

---

### Task 3: Habits, periods and check-ins

**Files:**
- Create: `Gamification/HabitPeriods.swift`, `Services/HabitService.swift`
- Test: `Tests/TrackerCoreTests/HabitTests.swift`

**Interfaces:**
- Consumes: Task 1 models; `TrackerCalendar` week/month bounds.
- Produces:
  - `public struct HabitPeriodWindow: Hashable, Sendable { public let first: Day; public let last: Day }`
  - `public func periodWindow(containing d: Day, period: HabitPeriod, calendar: Calendar) -> HabitPeriodWindow`
  - `public struct PeriodResult: Hashable, Sendable { public let window: HabitPeriodWindow; public let count: Int; public let target: Int; public let paused: Bool; public var filled: Bool { count >= target } }`
  - `public func target(for window: HabitPeriodWindow, changes: [TargetChange]) -> Int` — newest change with `effectiveDayKey <= window.last.key`; if none, the oldest change's target; if no changes, 1.
  - `public func habitXP(for r: PeriodResult) -> Int` — `5 × min(count, target) + (filled ? 20 : 0)`.
  - `public func bestRun(_ results: [PeriodResult]) -> Int` — longest run of filled, non-paused periods; paused periods neither break nor extend a run.
  - `HabitService(context:clock:calendar:)` with: `createHabit(name:icon:colorHex:target:period:) throws -> Habit` (writes the first `TargetChange` effective today), `updateHabit(_:name:icon:colorHex:) throws`, `setTarget(_:_:) throws` (appends a change effective today; a second change the same day replaces it), `archive(_:) throws`, `pause(_:) throws`, `resume(_:) throws`, `habits(includeArchived: Bool = false) throws -> [Habit]` (by sortOrder), `checkIn(_:) throws` (today +1; merges duplicate rows for that day into one first), `removeCheckIn(_:) throws` (today −1, never below 0; deletes the row at 0), `count(_:on:) -> Int` (sums duplicate rows), `isPaused(_:on:) -> Bool`, `currentResult(_:) -> PeriodResult`, `results(_:lastPeriods: Int) -> [PeriodResult]` (oldest first, ending with the current period, not before the habit's creation day), `percentHit(_:lastPeriods:) -> Double` (filled ÷ non-paused, 0 when none), `totalXP(_:) -> Int` (all periods since creation), `checkedInHabitCount(on: Day) -> Int` (archived habits included, so past days stay frozen).

- [ ] **Step 1: Write failing tests** (FixedClock Mon 21 Dec 2026 10:00):
  - `periodWindows`: day → same day; week of Wed 30 Dec 2026 → Mon 28 Dec – Sun 3 Jan 2027; month of 15 Feb 2027 → 1–28 Feb.
  - `checkInCapsXP`: weekly target 3; 4 check-ins → count 4, `habitXP == 3×5 + 20 == 35`.
  - `duplicateRowsMerge` (Review Focus 3): insert two `HabitDay` rows (count 1 each) for today directly, daily target 1 → `count == 2`, `habitXP == 25`; then `checkIn` → one row remains with count 3.
  - `removeCheckInFloorsAtZero`: check in once, remove twice → count 0, no row left.
  - `targetChangeFreezesPast`: weekly target 2 created 1 Dec; 2 check-ins in week of 7 Dec (filled); on 21 Dec `setTarget(4)` → week of 7 Dec still target 2 and filled; current week target 4.
  - `pausedPeriodExcluded` (Review Focus 5; clock Wed 30 Dec 2026): weekly habit created 21 Dec; check-in Mon 28 Dec; pause Wed 30 Dec → that week's result `paused == true`, `percentHit` ignores it, XP for the Mon check-in still counted in `totalXP`.
  - `bestRunSkipsPaused`: results filled, paused, filled, missed, filled → `bestRun == 2`.
  - `resultsStartAtCreation`: habit created Wed 16 Dec, `results(lastPeriods: 12)` for a weekly habit → 2 periods.
  - `checkedInHabitCount`: two habits checked in today, one twice → 2.
- [ ] **Step 2: Run** `swift test --filter HabitTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** `HabitDay` rows are read by `dayKey` range per habit; compaction happens only inside `checkIn` / `removeCheckIn`.
- [ ] **Step 4: Run** `swift test`. Expected: all PASS.
- [ ] **Step 5: Commit** `"Add habits, periods, check-ins and habit XP"`.

---

### Task 4: Daily goal history, streak and freezes

**Files:**
- Create: `Gamification/Streak.swift`, `Services/GameService.swift`
- Test: `Tests/TrackerCoreTests/StreakTests.swift`

**Interfaces:**
- Consumes: Task 2 `earnedXP`, Task 3 `HabitService`.
- Produces:
  - `public func goal(on d: Day, changes: [(day: Day, goal: Int, createdAt: Date)], defaultGoal: Int = 3) -> Int` — newest change with day ≤ d (ties: newest `createdAt`).
  - `public struct StreakResult: Equatable, Sendable { public let length: Int; public let frozenDays: [Day]; public let todayMet: Bool }`
  - `public func streak(today: Day, firstActiveDay: Day?, met: (Day) -> Bool, calendar: Calendar) -> StreakResult` — start at today if met, else yesterday; walk back; a met day adds 1; a missed day uses the freeze of its calendar week if unused, else the walk stops; stop before `firstActiveDay`; frozen days add 0. Today not met never uses a freeze and never breaks the streak.
  - `GameService(context:clock:calendar:habits:)` with: `dailyGoal(on:) -> Int`, `setDailyGoal(_:) throws` (inserts a `GoalChange` effective today; same-day changes compact to one), `completions(on: Day) -> Int` (tasks with `completedAt` on that day, archived included, + `habits.checkedInHabitCount(on:)`), `isGoalMet(on:) -> Bool`, `streak() -> StreakResult`, `totalXP() -> Int` (Σ task `earnedXP` incl. archived + Σ project `earnedXP` + Σ `habits.totalXP` over `habits(includeArchived: true)`), `levelProgress() -> LevelProgress`.

- [ ] **Step 1: Write failing tests** (FixedClock varies per test; create completions with explicit `completedAt`):
  - `goalHistoryFreezesPast` (Review Focus 2): goal 3 (default), 3 completions on Sun 20 Dec; on Mon 21 Dec `setDailyGoal(5)` → `isGoalMet(on: 20 Dec) == true`, `dailyGoal(on: 21 Dec) == 5`.
  - `habitCountsOncePerDay`: one habit checked in 3× today + 1 task → `completions(on: today) == 2`.
  - `oneFreezePerWeek` (Review Focus 1): met Mon 14 – Wed 16 Dec, missed Thu 17 and Fri 18, met Sat 19 Dec, today Sat 19 → `length == 1`.
  - `freezesInTwoWeeks` (Review Focus 1): met Wed 9 – Sat 12 Dec, missed Sun 13 (week A) and Mon 14 (week B), met Tue 15 – Thu 17; today Thu 17 → `length == 7`, `frozenDays == [14 Dec, 13 Dec]`.
  - `todayNotMetKeepsStreak`: met Thu 17 – Sat 19, nothing yet on Sun 20 at 10:00 → `length == 3`, `todayMet == false`, no freeze used.
  - `streakStopsAtFirstActivity`: first completion ever Sat 19, met Sat 19 and Sun 20 → `length == 2` (no freezes spent before the first day).
  - `uncompleteLowersToday` (Review Focus 4): 3 completions today → met; uncomplete one → not met; re-complete → met; `totalXP` returns to the same value.
  - `totalXPSums`: one task 10, one archived completed task 15, one completed project 50, one habit with 1 check-in, target 1/day → 10 + 15 + 50 + 25 = 100; `levelProgress().level == 2`.
- [ ] **Step 2: Run** `swift test --filter StreakTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** The walk is bounded by `firstActiveDay` (earliest completion or check-in); `nil` means streak 0.
- [ ] **Step 4: Run** `swift test`. Expected: all PASS.
- [ ] **Step 5: Commit** `"Add daily goal history, streak with weekly freezes, and XP totals"`.

---

### Task 5: Badges

**Files:**
- Create: `Gamification/Badges.swift`
- Modify: `Services/GameService.swift`
- Test: `Tests/TrackerCoreTests/BadgeTests.swift`

**Interfaces:**
- Consumes: Tasks 2–4.
- Produces:
  - `public enum BadgeID: String, CaseIterable, Sendable { case firstTask, tasks100, tasks500, tasks1000, firstProject, projects5, streak7, streak30, streak100, zeroLate, firstRing, ringRun4, late5Seen }` with `isHidden` (`late5Seen` only).
  - `public struct BadgeInfo: Sendable { public let id: BadgeID; public let title: String; public let hint: String; public let symbol: String }` and `public static let catalogue: [BadgeInfo]` (visible badges only, in the order above). Titles and hints are the builder's wording (spec 21).
  - `public struct BadgeStats: Sendable { completedTasks, completedProjects, currentStreak, totalLate: Int; anyRingFilled: Bool; longestRingRun: Int; earned: Set<BadgeID> }`
  - `public func newlyEarned(_ s: BadgeStats) -> [BadgeID]` — pure; thresholds: firstTask ≥1, tasks100/500/1000, firstProject ≥1, projects5 ≥5, streak7/30/100 (current streak), late5Seen when totalLate ≥5, zeroLate when `late5Seen ∈ earned` and totalLate == 0, firstRing, ringRun4 (longest run ≥4, non-paused).
  - `GameService.earnedBadges() -> [(BadgeID, Date)]` (merges duplicate ids: earliest `earnedAt`), `GameService.evaluateBadges() throws -> [BadgeID]` (computes stats, stores the new ones, returns visible new ones; deletes duplicate rows it finds).

- [ ] **Step 1: Write failing tests:**
  - `thresholds`: stats with completedTasks 1 → `[.firstTask]`; 100 with firstTask earned → `[.tasks100]`; currentStreak 7 → contains `.streak7`.
  - `zeroLateNeedsPrecondition`: totalLate 0, nothing earned → no `.zeroLate`; totalLate 5 → `.late5Seen`; then totalLate 0 with `late5Seen` earned → `.zeroLate`.
  - `badgesNeverRemoved` (Review Focus 4): complete a task → `evaluateBadges()` stores `firstTask`; uncomplete → `earnedBadges()` still contains it.
  - `duplicateBadgesMerge`: two `EarnedBadge(firstTask)` rows with different dates → `earnedBadges()` lists one with the earlier date; after `evaluateBadges()` one row remains.
  - `hiddenBadgeNotReturned`: reaching totalLate 5 → `evaluateBadges()` returns `[]` but `late5Seen` is stored.
  - `ringBadges`: a habit with 4 consecutive filled weeks → `.firstRing` and `.ringRun4`.
- [ ] **Step 2: Run** `swift test --filter BadgeTests`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift test`. Expected: all PASS.
- [ ] **Step 5: Commit** `"Add badge catalogue and evaluation"`.

---

### Task 6: Player card and minimal Settings

**Files:**
- Create: `App/Sources/Sidebar/PlayerCard.swift`, `App/Sources/Settings/SettingsView.swift`
- Modify: `App/Sources/AppModel.swift`, `App/Sources/Sidebar/SidebarView.swift`, `App/Sources/TaskTrackerApp.swift`

**Interfaces:**
- Consumes: `GameService`, `HabitService`, `Levels`.
- Produces:
  - `AppModel` gains `habits: HabitService`, `game: GameService`, and a value snapshot `progress: ProgressSnapshot { level, xp, floor, next, streak, todayCount, todayGoal }` refreshed on every `revision` bump (one place, not per view). `AppModel.perform` also calls `game.evaluateBadges()` after a successful write and stores new badges in `newBadges: [BadgeID]` (shown by Task 9).
  - On launch, after `ensureDefaultProject()`, call `backfillEarnedXP()`.
  - `PlayerCard`: top of the sidebar (spec 8.1): "Level 4", XP bar with "340 / 500 XP", flame + "12-day streak" (hide the streak line at 0; show a snowflake caption "Freeze used" when yesterday is in `frozenDays`), and goal dots (filled = done today, up to the goal; extra completions show "+2").
  - `SettingsView` in a `Settings { }` scene: **Gamification** toggle (`@AppStorage("gamificationEnabled")`, default true) with the caption "Hides XP, levels, streaks and badges. Your progress keeps counting."; Daily goal stepper 1–10 (writes `setDailyGoal`; hidden when Gamification is off); Check-off sound toggle (`@AppStorage("checkOffSound")`, default true).
  - `AppModel.gamificationEnabled: Bool` mirrors the setting; every gamified view reads this one value.
  - When Gamification is off: no player card (the sidebar starts with Overview/Today), and `newBadges` is cleared without showing toasts.
  - When Gamification is switched on: set `lastCelebratedLevel` (Task 9) to the current level and clear `newBadges`, so nothing earned while off bursts at once.

- [ ] **Step 1: Implement** the above. Data loads in `.task(id: model.revision)`; no `try?`.
- [ ] **Step 2: Build** `xcodegen generate && xcodebuild -scheme TaskTracker -derivedDataPath build/DerivedData build`. Expected: `** BUILD SUCCEEDED **`, no warnings from `App/`.
- [ ] **Step 3: Launch check** (alive after 5 s, then quit). The controller takes screenshots.
- [ ] **Step 4: Commit** `"Add player card and Settings with daily goal"`.

---

### Task 7: Complete project and XP in the Completed list

**Files:**
- Create: `App/Sources/Sidebar/CompleteProjectSheet.swift`
- Modify: `App/Sources/Lists/ProjectView.swift`, `App/Sources/Sidebar/SidebarView.swift`, `App/Sources/Lists/TaskRow.swift`

**Interfaces:**
- Consumes: `completeProject`, `reopenProject`, `completedProjects`.
- Produces:
  - Project page header: "Complete project" button (not for General). All tasks done → confirm dialog "Complete <name>? +50 XP". Open tasks → `CompleteProjectSheet`: "N open tasks" with two choices: "Complete them too" and "Move them to [project picker, default General]".
  - Sidebar: completed projects leave the Projects list and appear in a collapsed "Completed projects" disclosure group at the end of the Projects section (spec 10.2). A completed project's page shows a "Completed <date>" pill and a "Reopen" button.
  - Completed rows (project page Completed section) show their XP on the right in `Theme.success` ("+10"); rescued or late ones show "+15 rescued".
  - Context menu on sidebar project rows gains "Complete project…" (hidden for General).
  - When Gamification is off: "+50 XP" is dropped from the confirm text and completed rows show no XP labels.

- [ ] **Step 1: Implement.** All buttons with clear fills use `.contentShape(Rectangle())`.
- [ ] **Step 2: Build** (as Task 6). Expected: success, no App warnings.
- [ ] **Step 3: Launch check.**
- [ ] **Step 4: Commit** `"Add project completion and XP in completed lists"`.

---

### Task 8: Habits in the sidebar, habit page, and sample habits

**Files:**
- Create: `App/Sources/Habits/HabitRing.swift`, `App/Sources/Habits/HabitSheet.swift`, `App/Sources/Habits/HabitView.swift`
- Modify: `App/Sources/Sidebar/SidebarView.swift`, `App/Sources/RootView.swift`, `App/Sources/Debug/SampleData.swift`

**Interfaces:**
- Consumes: `HabitService`.
- Produces:
  - `SidebarSelection` gains `case habit(UUID)`.
  - Sidebar "Habits" section after Projects (spec 8.5): each row = `HabitRing` (progress of the current period, habit colour; hatched/grey when paused), name, "1/3 wk" ("d" / "wk" / "mo"). Clicking the **ring** checks in (+5 XP float from Task 9 later; for now just refresh); clicking the name opens the habit page. Right-click: "Remove one check-in", "Edit…", "Pause"/"Resume", "Archive…" (confirm).
  - Footer (spec 8.6): "+" becomes a menu: "New project", "New habit"; plus a trophy button (opens Badges, Task 9) and a gear button (opens Settings via `SettingsLink`).
  - `HabitSheet`: name (required, trimmed), SF Symbol from a fixed list, colour from `Theme.projectColors`, target stepper 1–20, period segmented Day / Week / Month (period only when creating).
  - `HabitView`: large ring with "2 / 3 this week", "Check in" and "Remove one" buttons (disabled while paused), a 12-period heatmap (cell shade = count ÷ target, capped at 1; paused cells hatched; future cells empty), "% of periods hit", "Best run", "Pause"/"Resume".
  - Sample data (DEBUG): two habits — "Run" 3/week and "Read" 1/day — with check-ins over the past 6 weeks (one paused week for "Run"), created through `HabitService` with a `FixedClock` per past day.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Build.** Expected: success, no App warnings.
- [ ] **Step 3: Launch check.**
- [ ] **Step 4: Commit** `"Add habits sidebar section, habit page and sample habits"`.

---

### Task 9: Check-off effect, level-up overlay and Badges view

**Files:**
- Create: `App/Sources/Effects/CheckOffEffect.swift`, `App/Sources/Effects/LevelUpOverlay.swift`, `App/Sources/Badges/BadgesView.swift`
- Modify: `App/Sources/AppModel.swift`, `App/Sources/Lists/TaskRow.swift`, `App/Sources/Detail/SubtaskRow.swift`, `App/Sources/Detail/TaskDetailView.swift`, `App/Sources/Sidebar/PlayerCard.swift`, `App/Sources/Habits/HabitRing.swift`, `App/Sources/RootView.swift`

**Interfaces:**
- Consumes: `earnedXP` after `complete`, `habitXP`, `Levels`, `newBadges`.
- Produces:
  - Check-off sequence (spec 13) on completing a task from any checkbox:
    1. checkbox fills with the accent colour and scales to ~1.25 and back (~180 ms);
    2. six small dots in the view colours burst outward (~600 ms);
    3. "+N XP" (the task's stored `earnedXP`) floats up ~24 pt and fades (~1.1 s);
    4. a soft sound (`NSSound(named: "Pop")`) when the `checkOffSound` setting is on;
    5. the player card XP bar animates to its new width;
    6. the title gets a strikethrough; the row stays in place ~1 s, then the list reloads and it moves to Completed.
  - Implementation rule for step 6: `AppModel` keeps `recentlyCompleted: Set<UUID>`; lists keep those rows visible (as completed) until a 1 s delayed `revision` bump removes them. The XP bar updates at once.
  - Habit check-in from a ring: the ring animates to its new value and "+5 XP" floats (or "+25 XP" when the check-in fills the ring).
  - Reduce motion (`@Environment(\.accessibilityReduceMotion)`): no burst or float; the checkbox and text fade.
  - `LevelUpOverlay`: when `progress.level` exceeds `lastCelebratedLevel` (UserDefaults), show one line "Level 5!" over the main area for ~2 s, then store the level. Never on first launch with existing XP (initialise `lastCelebratedLevel` to the current level if unset).
  - New badge toast: for each id in `newBadges`, a small banner "Badge earned: <title>" for ~3 s; then clear.
  - `BadgesView` (sheet from the trophy button): grid of `catalogue`; earned ones in colour with the earned date; locked ones grey with the hint.
  - When Gamification is off: no burst, no "+N XP" float (tasks or habit rings), no level-up overlay, no badge toasts, and no trophy button. The checkbox fill, strikethrough, sound (if on) and the ~1 s delay before the row moves stay.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Build.** Expected: success, no App warnings.
- [ ] **Step 3: Launch check.**
- [ ] **Step 4: Commit** `"Add check-off effect, level-up overlay, badge toasts and Badges view"`.

---

## Done when

- `swift test` passes in `Packages/TrackerCore` (Phase 1 tests and the new suites).
- Turning Gamification off in Settings hides every XP, level, streak, goal and badge element and the burst/float; turning it back on shows the same totals, with no level-up or badge burst for what happened while off.
- No "No date" choice or section remains; tasks without a date show in Someday.
- `xcodebuild -scheme TaskTracker build` succeeds with no warnings from `App/`.
- The owner can: create a habit and check in from the sidebar ring; see the ring, "1/3 wk", the habit page heatmap and stats; complete a task and see the check-off effect with the right XP; see level, XP bar, streak and goal dots in the player card; change the daily goal in Settings without changing past days; complete and reopen a project (+50 XP); open the Badges view and earn "First task".
- Spec §18 and §22 reflect the builder calls in this plan.
