# Phase 3 — Overview, Timeline, Multi-select, Drag Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The owner sees everything open at a glance (Overview → Now), looks back at real progress (Overview → History, weekly summary card), reads Upcoming as a timeline, and changes many tasks at once by multi-select or drag.

**Architecture:** Every rule is in `TrackerCore`: day statuses with historic freezes, period statistics, Upcoming grouping, selection logic and bulk mutations. A new `StatsService` sits next to the existing services on the same `ModelContext`. The app adds an Overview page, a summary card, a selection bar and drag sources/targets, and loads value snapshots in `.task(id: model.revision)` as today.

**Tech Stack:** Swift 6, SwiftUI, Swift Charts (system framework), SwiftData, Swift Testing, XcodeGen. No new packages.

**Spec:** `docs/superpowers/specs/2026-12-21-task-tracker-design.md` — sections 8 (Overview row), 9.5 (Upcoming), 9.9, 10.2 (drag), 12.6, 12.7, 14, 15. Mockup: `docs/design/mockups/v3-projects-overview.html` screens 1 and 3.

## Roadmap position

| Order | Plan | Status |
|---|---|---|
| 1 | Core, tasks, projects, views, New Task panel, note log | Done |
| 2 | Habits + gamification | Done |
| **3 (this plan)** | Overview, Upcoming timeline, multi-select, drag, weekly summary | — |
| 4 | [MCP for AI agents](2026-12-21-mcp-agents.md) (was phase 5; owner asked for it next) | Planned; needs Tasks 1 and 2 of this plan |
| 5 | Mac extras, full Settings, dark palette, keyboard (was phase 4) | Later |

## Global Constraints

The Global Constraints of the Phase 1 and Phase 2 plans still bind (macOS 15.0, Swift 6, Monday-first weeks, `yyyymmdd` day keys, CloudKit model rules, injected `Clock`/`Calendar`, no `Date()` outside `TaskTrackerApp`, no `try?`, light palette). In addition:

- **No synced model changes.** Nothing in this phase adds a stored field. Everything shown is derived.
- **Guiding rule: reward action, never punish a miss.** A missed goal day, a lower number than last period and a missed habit cell use neutral grey (`Theme.muted` / `Theme.line`), never red or orange. Orange stays reserved for Late counts.
- **Statistics agree with the player card.** XP over all time equals `GameService.totalXP()`; the current streak's freezes equal `GameService.streak().frozenDays`.
- **Archived tasks** count in XP, completions and goal results (the past is frozen), but never appear in any list or open count.
- **Gamification off** hides, on the new screens: goal dots, the XP and Daily goal KPI cards, the met / missed / freeze colours and legend (bars use the accent colour), the rescue hint, XP and streak lines in the weekly summary, and the combined "+N XP" float.
- **Reduce motion** replaces the combined float with a fade.
- A bulk action is **one commit**: it all succeeds or it all rolls back.

## Builder calls in this plan (add each to spec §22 in Task 1)

1. **"Planned"** for a period = tasks whose schedule window *ends* inside the period, done or not. It is computed from current schedules, so rescheduling a task moves it to its new period.
2. **Change vs previous period** compares the same number of elapsed days (Wednesday compares Mon–Wed with last Mon–Wed). A finished period compares whole with whole.
3. **History has ‹ › arrows** to step to earlier periods. Without them, History is empty every Monday morning. There is no future period.
4. **Historic freezes** use the same walk as the current streak, repeated for each earlier streak. A calendar week still has only one freeze in total.
5. **Weekly summary** shows from the first app open in a new week, even when that is not Monday, as a card at the top of Overview and Today until it is closed. It is skipped when last week had no completions.
6. **Bulk Move** skips tasks already in the target project, and moves a selected parent with its subtasks still nested.
7. **Multi-select covers open tasks only.** Completed rows keep single selection.
8. **Rescued KPI** counts tasks completed for +15 XP (late when completed, or rescued earlier).

## Review Focus

1. **Two streaks inside one calendar week:** Mon met, Tue missed, Wed met, Thu missed, Fri met, Sat missed, Sun met → only one freeze in the week (Sat); Tue and Thu are missed. → test in Task 1.
2. **Parent and its subtask both selected, then Move or Delete:** the subtask stays nested under the moved parent; delete does not touch a deleted object twice. → tests in Task 4.
3. **A selected task disappears** (completed, deleted, or rescheduled out of the list) while the bar shows: it leaves the selection, and the bar hides at zero. → test in Task 4.
4. **Monthly habit in a weekly period:** its check-in XP lands on the day it was earned and the ring bonus on the day the target was reached, so weekly XP adds up to the total. → test in Task 2.
5. **⌘A while typing** in a title, notes or project-notes field selects the text, not the tasks. → on-screen check in Task 7.

---

### Task 1: Day statuses with historic freezes

**Files:**
- Modify: `Packages/TrackerCore/Sources/TrackerCore/Gamification/Streak.swift`, `.../Services/GameService.swift`, `docs/superpowers/specs/2026-12-21-task-tracker-design.md`
- Test: `Packages/TrackerCore/Tests/TrackerCoreTests/StreakTests.swift`

**Interfaces:**
- Produces:
  - `public enum DayStatus: String, Sendable { case met, frozen, missed, open, inactive }` — `open` = today while not met; `inactive` = before the first active day, or after today.
  - `streak(today:firstActiveDay:met:calendar:usedWeeks:)` — new last parameter `usedWeeks: Set<Int> = []` (Monday keys whose freeze is already spent). Existing callers do not change.
  - `public func dayStatuses(from: Day, to: Day, today: Day, firstActiveDay: Day?, met: (Day) -> Bool, calendar: Calendar) -> [(day: Day, status: DayStatus)]`, oldest first, both ends included.
  - `GameService.dayStatuses(from: Day, to: Day) throws -> [(day: Day, status: DayStatus)]`
  - `GameService.completionCounts() throws -> [Int: Int]` — day key → tasks completed + habits checked in (each habit once). Extract it from `streak()`, which now calls it.

**Algorithm for `dayStatuses`:** set `cursor = today`, `used = []`. Call `streak(today: cursor, …, usedWeeks: used)`. Mark its `frozenDays` as frozen and add their Monday keys to `used`. If `length > 0`, the segment's oldest day is found by walking back from the segment's start day over `length + frozenDays.count` days; the start day is `cursor` if met, else the day before. Continue with `cursor` = the newest **met** day before the segment. If `length == 0`, continue with the newest met day before `cursor`. Stop when no met day is left. Then every met day is `met`, frozen days are `frozen`, today is `open` if not met, and the other days from `firstActiveDay` on are `missed`.

- [ ] **Step 1: Write the failing tests** (UTC calendar, December 2026; Monday is the 21st)
  - `oneFreezePerWeekAcrossStreaks`: met 21, 23, 25, 27; today = 27 → statuses 21…27 are `met, missed, met, missed, met, frozen, met`.
  - `earlierStreakKeepsItsFreeze`: met 7, 8, 10, 11 (9 missed); 12…20 missed; met 21; today = 21 → 9 is `frozen`, 12…20 are `missed`, 21 is `met`.
  - `todayNotMetIsOpen`: met 21, today = 22 → 22 is `open`; 23 is `inactive`; 20 is `inactive`.
  - `currentFreezesMatchStreak`: for the first two inputs, the frozen days inside the current streak equal `streak(...).frozenDays`.
  - `goalHistoryUsedPerDay` (GameService): 3 completions on the 21st with goal 3, `setDailyGoal(5)` on the 22nd → the 21st stays `met`.
- [ ] **Step 2: Run** `swift test --filter StreakTests` in `Packages/TrackerCore`. Expected: FAIL (`dayStatuses` not found).
- [ ] **Step 3: Implement** the interfaces above.
- [ ] **Step 4: Run** `swift test`. Expected: all pass, including every Phase 2 streak test unchanged.
- [ ] **Step 5: Update the spec:** add the eight builder calls to §22; change §12.6 and §14 to match calls 2, 3 and 5; add the Gamification-off list to §12.7.
- [ ] **Step 6: Commit** `"Add day statuses with historic freezes"`.

---

### Task 2: Period statistics and Overview data

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerCore/Gamification/HabitDailyXP.swift`, `.../Services/StatsService.swift`
- Test: `Packages/TrackerCore/Tests/TrackerCoreTests/StatsTests.swift`

**Interfaces:**
- Consumes: `GameService.dayStatuses`, `completionCounts`; `HabitService.results`; `TaskService.openTasks(in:)`, `lateCount(for:)`.
- Produces:
  - `public func habitXPByDay(result: PeriodResult, counts: [Int: Int], calendar: Calendar) -> [Int: Int]` — +5 per check-in up to the target, +20 on the day the count reaches the target. Its sum equals `habitXP(for: result)`.
  - `HabitService.xpByDay(_ h: Habit) -> [Int: Int]` over all periods.
  - `public enum StatsPeriod: String, CaseIterable, Sendable { case week, month, year }`
  - `public struct PeriodStats: Sendable` with `first: Day`, `last: Day`, `done: Int`, `planned: Int`, `xp: Int`, `goalDaysMet: Int`, `goalDaysElapsed: Int`, `freezesUsed: Int`, `rescued: Int`, `ringsFilled: Int`, `bars: [StatsBar]`.
  - `public struct StatsBar: Sendable { first: Day; last: Day; count: Int; status: DayStatus? }` — one per day for week and month; one per Monday-week for year, clipped to the year, with `status` nil.
  - `public struct StatsReport: Sendable { current: PeriodStats; previous: PeriodStats }` — `previous` covers the same number of elapsed days (builder call 2).
  - `public struct OverviewCard { view: TimeView; open: [TaskItem]; doneCount: Int }`
  - `public struct OverviewNow { cards: [OverviewCard]; lateByProject: [(project: Project, late: Int)] }` — cards for today, thisWeek, thisMonth. `doneCount` = non-archived tasks completed inside the day, week or month. `lateByProject` lists every open project in sidebar order, zeros included.
  - `@MainActor public final class StatsService`, `init(context:clock:calendar:tasks:habits:game:)`, with `report(_ p: StatsPeriod, offset: Int = 0) throws -> StatsReport` (0 = current, −1 = one earlier; a positive offset is treated as 0) and `overviewNow() throws -> OverviewNow`.

Field rules: `done` = tasks completed in the period. `goalDaysElapsed` = days from the later of the period start and the first active day, to today or the period end; today counts only when met. `ringsFilled` = non-paused habit periods filled whose last day is in the period, plus a current habit period already filled.

- [ ] **Step 1: Write the failing tests**
  - `habitXPByDaySplitsAcrossWeeks`: monthly habit, target 3, check-ins on Dec 4, 11 and 18 → `[20261204: 5, 20261211: 5, 20261218: 25]`.
  - `habitXPByDayCaps`: weekly target 2, 3 check-ins on one day → 30 on that day.
  - `yearXPEqualsTotal`: top-level task, subtask, late task, completed project and a filled weekly ring, all in 2026 → `report(.year).current.xp == game.totalXP()`.
  - `plannedCountsWindowEnd`: a `date` Dec 23, `week` of Dec 21, `month` December → week report `planned == 2`; month report `planned == 3`.
  - `previousUsesSameElapsedDays`: today Wed Dec 23; tasks completed last week Mon, Wed and Fri → `previous.done == 2`.
  - `pastPeriodComparesWhole`: same data plus one task completed Dec 9, `report(.week, offset: -1)` → `current.done == 3`, `previous.done == 1`.
  - `archivedCompletedStillCounts`: complete a task, delete it (archives) → `done` and `xp` unchanged; `overviewNow()` today `doneCount == 0`.
  - `emptyStore`: `report(.week)` returns zeros and 7 bars; no crash.
  - `yearBarsAreClipped`: first bar starts Jan 1 2026; last bar ends Dec 31 2026.
  - `overviewCards`: one task due today → it is in all three cards; a late task is in none, and its project shows late 1.
- [ ] **Step 2: Run** `swift test --filter StatsTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** Fetch tasks once per `report` call; build day-keyed dictionaries once.
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Commit** `"Add period statistics and Overview data"`.

---

### Task 3: Upcoming timeline

**Files:**
- Modify: `Packages/TrackerCore/Sources/TrackerCore/Schedule/Views.swift`, `App/Sources/Lists/TimeListView.swift`
- Test: `Packages/TrackerCore/Tests/TrackerCoreTests/ViewsTests.swift`

**Interfaces:**
- Produces:
  - `public enum UpcomingGroup: Hashable, Sendable { case week(Day); case month(Day) }` (Monday; 1st)
  - `public func upcomingGroup(for s: Schedule, today: Day, calendar: Calendar) -> UpcomingGroup?` — nil when the schedule is not in Upcoming. A `date` or `week` that starts in one of the 4 weeks after the current week → `.week`; everything else, and every `month` window → `.month` of its first day.
  - `TaskService.upcomingTimeline() throws -> [(UpcomingGroup, [TaskItem])]` — week groups first, then month groups, each oldest first.

- [ ] **Step 1: Write the failing tests** (today = Mon Dec 21 2026, so the 4 weeks start Dec 28, Jan 4, 11, 18)
  - `date` Jan 2 → `.week(Dec 28)`; `week` of Jan 18 → `.week(Jan 18)`; `date` Jan 25 → `.month(Jan 1)`; `month` January → `.month(Jan 1)`; `date` Dec 30 → nil (it is in This Month); `someday` → nil.
  - `timelineOrder`: with a January month task, a Jan 5 task and a February task → `[.week(Jan 4), .month(Jan 1), .month(Feb 1)]`.
- [ ] **Step 2: Run** `swift test --filter ViewsTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the core, then use the groups in `TimeListView` when `view == .upcoming`. Headers: "28 Dec – 3 Jan" for weeks; "January" for months, with the year added when it is not the current year. A thin vertical line with a dot at each header (Upcoming colour) gives the timeline look. Rows stay `TaskRow`, and rows held after completion stay in their group.
- [ ] **Step 4: Run** `swift test`, then build: `xcodegen generate && xcodebuild -scheme TaskTracker -derivedDataPath build/DerivedData build`. Expected: pass; BUILD SUCCEEDED with no `App/` warnings.
- [ ] **Step 5: Commit** `"Show Upcoming as a timeline"`.

---

### Task 4: Selection logic and bulk actions

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerCore/Selection/TaskSelection.swift`, `.../Services/TaskService+Bulk.swift`
- Modify: `.../Services/TaskService.swift` (make `commit`, `relocate`, `stampComplete` and `descendants` internal)
- Test: `Packages/TrackerCore/Tests/TrackerCoreTests/TaskSelectionTests.swift`, `.../BulkTests.swift`

**Interfaces:**
- Produces:
  - `public struct TaskSelection: Equatable, Sendable` with `ids: Set<UUID>`, `anchor: UUID?`, `var single: UUID?` (the id when exactly one is selected) and:
    - `mutating func click(_ id: UUID)` — select only it; it becomes the anchor.
    - `mutating func toggle(_ id: UUID)` — ⌘-click; the id becomes the anchor.
    - `mutating func extend(to id: UUID, in order: [UUID])` — ⇧-click: the ids from anchor to `id` replace the selection; the anchor stays. No anchor, or an anchor not in `order`, acts as `click`.
    - `mutating func selectAll(_ order: [UUID])`, `mutating func clear()`
    - `mutating func prune(keeping visible: Set<UUID>)` — drops ids not in `visible`; clears a dropped anchor.
  - `public struct BulkCompletion: Sendable { ids: Set<UUID>; xp: Int }`
  - On `TaskService`, each with one commit, each skipping completed and archived tasks (except delete):
    - `bulkReschedule(_ tasks: [TaskItem], to: Schedule) throws` — same rescue rule as `reschedule`.
    - `bulkMove(_ tasks: [TaskItem], to: Project) throws` — builder call 6.
    - `openDescendantsOutside(_ tasks: [TaskItem]) -> Int` — open descendants that are not themselves in `tasks`.
    - `bulkComplete(_ tasks: [TaskItem], by: Author = .owner, includeOpenChildren: Bool) throws -> BulkCompletion`
    - `bulkDelete(_ tasks: [TaskItem]) throws` — same per-task rules as `delete`.
    - `reorderProjects(_ ids: [UUID]) throws` — writes `sortOrder` 1…n in the given order; ignores the default project.

- [ ] **Step 1: Write the failing tests**
  - Selection, order `[a, b, c, d]`: click b then extend to d → `{b, c, d}`; then extend to a → `{a, b}` (anchor stays b); toggle twice → original; extend with no anchor → only that id; prune keeping `{a}` after selecting `{a, b}` with anchor b → `{a}`, anchor nil.
  - `bulkRescheduleRescuesLateOnly`: one late and one on-time task to `.someday` → `rescued` true and false.
  - `bulkMoveKeepsNesting`: parent and child both selected, moved to P2 → child's parent is still the parent; both projects are P2.
  - `bulkMoveDetachesLoneSubtask`: only the child selected, to P2 → parent nil; schedule `.none` becomes Someday.
  - `bulkMoveSameProjectIsNoOp`: child selected, target = its own project → parent unchanged.
  - `bulkCompleteSumsXP`: top-level on time, its selected subtask, one late task → `xp == 10 + 5 + 15`, three ids.
  - `bulkCompleteLateSubtaskOfSelectedParent`: a subtask with no date under a late parent, both selected → 15 + 15, whichever order the array has.
  - `openDescendantsOutside`: parent with two open children, parent and one child selected → 1.
  - `bulkDeleteParentAndChild`: parent, open child and completed child all selected → parent and open child gone; completed child archived with its XP.
  - `reorderProjectsKeepsGeneralFirst`.
- [ ] **Step 2: Run** `swift test --filter "TaskSelectionTests|BulkTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.** For complete, judge lateness and XP for every task before stamping any.
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Commit** `"Add selection logic and bulk task actions"`.

---

### Task 5: Overview — Now tab

**Files:**
- Create: `App/Sources/Overview/OverviewView.swift`, `App/Sources/Overview/OverviewNowView.swift`, `App/Sources/Components/HeatCell.swift` (moved from `HabitView.swift`)
- Modify: `App/Sources/RootView.swift`, `App/Sources/Sidebar/SidebarView.swift`, `App/Sources/AppModel.swift`, `App/Sources/TaskTrackerApp.swift`, `App/Sources/Habits/HabitView.swift`, `App/Sources/Lists/ProjectView.swift`

**Interfaces:**
- Consumes: `StatsService.overviewNow()`, `HabitInfo.make(…, detail: true)`.
- Produces:
  - `AppModel.stats: StatsService`; `SidebarSelection` gains `case overview`; an Overview row (`square.grid.2x2.fill`, `#7c5cff`) above Today.
  - `OverviewView(selectedTask:onOpen:)`: title "Overview", today's date, segmented control **Now | History**. History shows an empty view until Task 6.
  - Now tab, top to bottom:
    1. Cards Today, This Week, This Month in `LazyVGrid(.adaptive(minimum: 200))`: "N open · M done"; the Today card also has goal dots (reuse the player card's dots). Up to 4 rows (checkbox, title, project colour dot + name), then "+N more", which selects that list. The checkbox uses `model.toggleCompletion` with the subtask question; a completed row holds ~1 s. A click on a row selects the task in the detail pane.
    2. **Late, by project**: name and count (orange above 0; green 0). A click opens the project. Hint: "Complete a late task: +15 XP rescue bonus."
    3. **Habits · last 12 weeks**: icon, name, target, 12 `HeatCell`s, "% hit", "best run". A click opens the habit. With no habits, the card is hidden.
  - Content column ideal width is 680 for Overview, 480 for the other pages.
  - Also in `ProjectView.header`: the title wraps at words only. Give it `.layoutPriority(1)` and `.minimumScaleFactor(0.7)` with a 2-line limit, and let the button move below the title when it does not fit (`ViewThatFits`).

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Build** (command in Task 3). Expected: BUILD SUCCEEDED, no `App/` warnings.
- [ ] **Step 3: Check on screen** with sample data: counts match the sidebar; the cards reflow at the minimum window width; "Home Renovation" does not break inside a word; completing a row updates all three cards and the player card.
- [ ] **Step 4: Commit** `"Add Overview page with the Now tab"`.

---

### Task 6: Overview — History tab and weekly summary

**Files:**
- Create: `App/Sources/Overview/OverviewHistoryView.swift`, `App/Sources/Overview/WeeklySummaryCard.swift`
- Modify: `App/Sources/Overview/OverviewView.swift`, `App/Sources/Lists/TimeListView.swift`, `App/Sources/AppModel.swift`
- Create: `Packages/TrackerCore/Sources/TrackerCore/Gamification/WeeklySummary.swift`
- Test: `Packages/TrackerCore/Tests/TrackerCoreTests/StatsTests.swift`

**Interfaces:**
- Consumes: `StatsService.report`, `GameService.streak()`.
- Produces:
  - `public func shouldShowWeeklySummary(thisWeek: Int, lastDismissedWeek: Int?, lastWeekCompletions: Int) -> Bool` — Monday keys; true when `lastDismissedWeek != thisWeek && lastWeekCompletions > 0`.
  - `AppModel.weeklySummary: PeriodStats?`, refreshed with `progress`; `AppModel.dismissWeeklySummary()` writes `UserDefaults` `weeklySummaryDismissedWeek`.
  - History: segmented **Week | Month | Year**, ‹ › arrows (› disabled at the current period), period label ("21 – 27 December", "December 2026", "2026"). KPI cards: **Tasks done** ("12 · 15 planned"), **XP earned**, **Daily goal** ("5 of 6 days · 1 freeze"), **Rescued**. Each has a change line: "+3 vs last week" in green, "same as last week" or "2 fewer than last week" in muted.
  - Bar chart (Swift Charts, `BarMark`): green = met, light purple = freeze, `Theme.line` grey = missed, accent = open day or year weeks. A legend and `.accessibilityLabel` per bar ("Wednesday, 4 completions, goal met").
  - Summary card "Last week": tasks done, XP, rings filled, streak status ("12-day streak"), late tasks rescued. Lines with a value of 0 are left out. A close button dismisses it.

- [ ] **Step 1: Write the failing test** `weeklySummaryRule`: `(20261221, nil, 4)` → true; `(20261221, 20261221, 4)` → false; `(20261221, 20261214, 4)` → true; `(20261221, nil, 0)` → false. Run `swift test --filter StatsTests`. Expected: FAIL.
- [ ] **Step 2: Implement** the rule, the tab and the card.
- [ ] **Step 3: Run** `swift test`, then build. Expected: pass; BUILD SUCCEEDED, no `App/` warnings.
- [ ] **Step 4: Check on screen:** Week, Month and Year, one step back and forward; turn Gamification off and compare with the Global Constraints list; close the summary card, quit and reopen: it stays closed.
- [ ] **Step 5: Commit** `"Add Overview History tab and weekly summary card"`.

---

### Task 7: Multi-select bar

**Files:**
- Create: `App/Sources/Selection/SelectionBar.swift`
- Modify: `App/Sources/RootView.swift`, `App/Sources/AppModel.swift`, `App/Sources/Lists/TimeListView.swift`, `App/Sources/Lists/ProjectView.swift`, `App/Sources/Lists/TaskRow.swift`, `App/Sources/Overview/OverviewNowView.swift`, `App/Sources/Components/TaskActions.swift`

**Interfaces:**
- Consumes: `TaskSelection`, bulk actions.
- Produces:
  - `RootView` replaces `selectedTask: UUID?` with `selection: TaskSelection`. The detail pane shows `selection.single`; with more than one, "3 tasks selected". Lists take `@Binding var selection: TaskSelection` and publish their visible open ids in on-screen order (nested subtasks included).
  - `func handleTap(_ id: UUID, order: [UUID], selection: inout TaskSelection)` reads `NSEvent.modifierFlags`: ⌘ → toggle, ⇧ → extend, else click. Overview cards only use click.
  - After each reload a list calls `prune(keeping:)` with its visible ids, plus the single selected task if it is completed, so the detail pane stays open after a check-off.
  - ⌘A selects all in the list through `.onCommand(#selector(NSResponder.selectAll(_:)))`; Esc clears a multi-selection.
  - `SelectionBar`: dark capsule at the bottom centre when 2 or more are selected: "3 selected" · Today · This week · Date… (calendar popover) · Move (project menu) · Someday · Complete · Delete. The round + button hides while it shows.
  - `AppModel.completeAll(_ tasks:includeOpenChildren:)`: same hold, sound and release as `complete`, one float "+30 XP" above the bar. If `openDescendantsOutside > 0`, ask once: "Complete N open subtasks too?" (Complete all / Cancel). Refactor `complete` and `completeAll` to share one private method.
  - Delete asks once: "Delete 3 tasks?" with "Open subtasks are deleted too. This cannot be undone." Prune the views before the delete, as the single delete does.
  - Right-click on a selected row while 2 or more are selected: the context menu acts on the whole selection (Reschedule, Move to project, Delete; no Rename).

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Build and run** `swift test`. Expected: pass; BUILD SUCCEEDED, no `App/` warnings.
- [ ] **Step 3: Check on screen** in This Week and in a project: ⌘-click, ⇧-click across nested rows, ⌘A, Esc; ⌘A in a notes field selects text only; bulk Complete shows one float with the right total and one sound; bulk Delete does not crash with a parent and its child selected.
- [ ] **Step 4: Commit** `"Add multi-select with a bulk action bar"`.

---

### Task 8: Drag to reschedule, move and reorder

**Files:**
- Create: `App/Sources/Selection/TaskDrag.swift`
- Modify: `App/Sources/Lists/TaskRow.swift`, `App/Sources/Sidebar/SidebarView.swift`, `App/Sources/AppModel.swift`, `project.yml`

**Interfaces:**
- Consumes: `bulkReschedule`, `bulkMove`, `reorderProjects`.
- Produces:
  - `struct TaskDrag: Codable, Transferable { ids: [UUID] }` with an exported type `com.personal.tasktracker.task-ids`, declared under `UTExportedTypeDeclarations` in `project.yml`.
  - Open `TaskRow`s are `.draggable`. Dragging a selected row carries the whole selection; dragging an unselected row carries only that row. The preview shows the title, or "3 tasks".
  - Drop targets in the sidebar, highlighted while a drag is over them: open project → `bulkMove`; Today → `.date(today)`; This Week → `.week`; This Month → `.month`; Someday → `.someday`. Overview, Upcoming, completed projects and habits do not accept drops.
  - Projects reorder by drag (`.onMove`), General stays first. The project context menu also gets "Move up" and "Move down", for keyboard and VoiceOver use.
  - An id that no longer exists at drop time is ignored.

**Known risk:** `.onMove` and `.dropDestination` on rows of the same `List` can compete on macOS. If a task drop onto a project does not arrive, use `.onInsert`/`.onDrop` with the type check on the row, and keep "Move up / Move down" as the way to reorder. Record which one was used in the report.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Build.** Expected: BUILD SUCCEEDED, no `App/` warnings.
- [ ] **Step 3: Check on screen:** drag one task to Someday and back to Today; drag three selected tasks to a project; drag a late task to This Week and complete it (+15 XP); reorder two projects, then quit and reopen.
- [ ] **Step 4: Commit** `"Add drag to reschedule, move and reorder"`.

---

## Done when

- `swift test` passes in `Packages/TrackerCore`, and the app builds with no `App/` warnings.
- The owner can: read Today / This Week / This Month, late work and habits on one page; step through past weeks, months and years; see last week's card once; read Upcoming by week and month; select several tasks and change them in one action; drag tasks onto lists and projects; reorder projects.
- Turning Gamification off hides every item in the Global Constraints list, and nothing else.
- No screen in this phase shows a miss in red or orange.
- Spec §12.6, §12.7, §14 and §22 match this plan.
