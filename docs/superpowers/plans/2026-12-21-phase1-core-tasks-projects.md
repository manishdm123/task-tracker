# Phase 1 — Core, Tasks and Projects Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A working macOS app where the owner adds tasks from one New Task panel, organises them in projects (default "General"), sees Today / This Week / This Month / Upcoming / Someday and project pages with Late and Completed sections, and keeps a newest-first Markdown note log per task, stored in SwiftData with iCloud sync ready.

**Architecture:** All rules (days, schedules, late rule, view membership, quick-entry parsing) live in a pure Swift package `TrackerCore` with no AppKit, tested with `swift test`. SwiftData models and a `TaskService` (the only writer) also live in `TrackerCore`. A thin SwiftUI macOS app, generated with XcodeGen, renders the views and calls `TaskService`.

**Tech Stack:** Swift 6, SwiftUI, SwiftData (+ CloudKit private DB), Swift Testing, XcodeGen, `gonzalezreal/swift-markdown-ui`.

**Spec:** `docs/superpowers/specs/2026-12-21-task-tracker-design.md`

## Roadmap (the spec is split into 5 plans; each ships working software)

| Phase | Plan | Spec sections |
|---|---|---|
| **1 (this plan)** | Core, tasks, projects, views, New Task panel, note log | 8, 9 (except 9.9), 10, 15 (light palette), 18 (Project/TaskItem/NoteEntry) |
| 2 | Habits + gamification: XP, levels, goal history, streak/freezes, badges, check-off effect, player card, complete project (+50 XP) | 10.2 complete, 11, 12, 13 |
| 3 | Overview (Now + History), Upcoming timeline, multi-select bar, drag to sidebar, weekly summary | 9.9, 10.2 drag, 12.6, 14 |
| 4 | Mac extras: menu bar item, global hotkey ⌥Space, search, morning notification, settings, dark palette, keyboard | 15 dark, 16 |
| 5 | MCP: stdio helper, IPC, access modes, tokens, tools, activity log + undo | 17 |

Write each later plan when the previous phase is merged.

## Global Constraints

- macOS deployment target **15.0**. Swift language mode 6.
- Weeks start on **Monday** (`calendar.firstWeekday = 2`). All dates use the Mac's local time zone.
- Calendar days are stored as `Int` keys `yyyymmdd` (e.g. `20261221`), never as timestamps.
- SwiftData + CloudKit rules: every stored property has a default or is optional; every relationship is optional; no `@Attribute(.unique)`.
- "Now" and `Calendar` are injected everywhere in `TrackerCore`; no direct `Date()` calls in core logic.
- Default project name: **"General"**. It can be renamed, never deleted or completed.
- Late tasks never appear in Today / This Week / This Month / Upcoming.
- Note entries are editable until local midnight of the day they were created; shown newest first.
- No event logs in the synced store.
- Light palette hex values exactly as spec section 15.

## Review Focus

1. **Week that spans two months** (e.g. Mon 28 Dec 2026 – Sun 3 Jan 2027): a `week` task shows in This Month in both December and January, and is late only after Sun 3 Jan 23:59. → tests in Task 3.
2. **Two Macs both create "General" on first launch** before sync: after sync, exactly one default project remains and no task is lost. → test in Task 5.
3. **Date phrase inside a real title** ("Plan next month budget review"): the title is kept whole and no schedule is set; only a phrase at the start or end is parsed. → test in Task 4.
4. **Moving a subtask to another project**: it leaves its parent and becomes a top-level task in the new project (a subtask always shares its parent's project). → test in Task 6.
5. **Note edit at the midnight boundary**: an entry created 23:50 is editable at 23:59:59 and locked at 00:00:00 the next day. → test in Task 6.

---

## File Structure

```
task-tracker/
├── project.yml                      # XcodeGen spec (Task 7)
├── Packages/TrackerCore/
│   ├── Package.swift
│   ├── Sources/TrackerCore/
│   │   ├── Time/Day.swift            # Day value type + yyyymmdd key
│   │   ├── Time/TrackerCalendar.swift# Monday-first calendar, week/month bounds
│   │   ├── Time/Clock.swift          # Clock protocol, SystemClock, FixedClock
│   │   ├── Schedule/Schedule.swift   # ScheduleKind, Schedule, bounds, late rule
│   │   ├── Schedule/Views.swift      # TimeView, ProjectSection, membership
│   │   ├── Parsing/QuickEntryParser.swift
│   │   ├── Model/Author.swift
│   │   ├── Model/Project.swift       # @Model
│   │   ├── Model/TaskItem.swift      # @Model
│   │   ├── Model/NoteEntry.swift     # @Model
│   │   ├── Model/TrackerStore.swift  # ModelContainer factory
│   │   └── Services/TaskService.swift
│   └── Tests/TrackerCoreTests/
│       ├── DayTests.swift
│       ├── ScheduleTests.swift
│       ├── ViewsTests.swift
│       ├── QuickEntryParserTests.swift
│       ├── TaskServiceProjectTests.swift
│       └── TaskServiceTaskTests.swift
└── App/
    ├── TaskTracker.entitlements
    ├── Info.plist
    └── Sources/
        ├── TaskTrackerApp.swift      # @main, container, environment
        ├── Theme.swift               # palette, radii, list colours
        ├── RootView.swift            # NavigationSplitView + selection state
        ├── Sidebar/SidebarView.swift
        ├── Lists/TimeListView.swift
        ├── Lists/ProjectView.swift
        ├── Lists/TaskRow.swift
        ├── Detail/TaskDetailView.swift
        ├── Detail/NoteLogView.swift
        └── NewTask/NewTaskPanel.swift
```

---

### Task 1: Repository, TrackerCore package, Day and calendar

**Files:**
- Create: `.git` (init), `Packages/TrackerCore/Package.swift`, `Sources/TrackerCore/Time/Day.swift`, `Time/TrackerCalendar.swift`, `Time/Clock.swift`
- Test: `Tests/TrackerCoreTests/DayTests.swift`

**Interfaces:**
- Produces:
  - `public struct Day: Hashable, Comparable, Codable, Sendable { public let year: Int; public let month: Int; public let day: Int }`
    - `init(year:month:day:)`, `init(_ date: Date, calendar: Calendar)`, `init?(key: Int)`, `var key: Int` (yyyymmdd)
    - `func startDate(in calendar: Calendar) -> Date` (local midnight), `func adding(days: Int, calendar: Calendar) -> Day`
  - `public enum TrackerCalendar { static func make(timeZone: TimeZone = .current) -> Calendar }` — gregorian, `firstWeekday = 2`, `minimumDaysInFirstWeek = 4`.
  - `extension Calendar { func startOfWeek(_ d: Day) -> Day; func endOfWeek(_ d: Day) -> Day; func startOfMonth(_ d: Day) -> Day; func endOfMonth(_ d: Day) -> Day; func today(_ clock: Clock) -> Day }`
  - `public protocol Clock: Sendable { var now: Date { get } }`, `public struct SystemClock: Clock`, `public struct FixedClock: Clock { public var now: Date }`

- [ ] **Step 1: Init repo and package**

```bash
cd /Users/manish/Documents/Projects/utils/task-tracker && git init
mkdir -p Packages/TrackerCore && cd Packages/TrackerCore && swift package init --type library --name TrackerCore
```
Set `Package.swift`: `swift-tools-version: 6.0`, platforms `.macOS(.v15), .iOS(.v18)`, one library + test target. Delete the generated sample source and test.

- [ ] **Step 2: Write failing tests** in `DayTests.swift` (Swift Testing, `@Test`):
  - `keyRoundTrip`: `Day(year: 2026, month: 12, day: 21).key == 20261221`; `Day(key: 20261221) == Day(year: 2026, month: 12, day: 21)`; `Day(key: 20261341) == nil`.
  - `weekIsMondayToSunday`: for Mon 21 Dec 2026, `startOfWeek == Day(2026,12,21)`, `endOfWeek == Day(2026,12,27)`; for Sun 27 Dec, `startOfWeek == Day(2026,12,21)`.
  - `weekAcrossYear`: Thu 31 Dec 2026 → start `2026-12-28`, end `2027-01-03`.
  - `monthBounds`: Feb 2028 → start `2028-02-01`, end `2028-02-29`.
  - `dayFromDateUsesTimeZone`: `2026-12-21T23:30:00Z` in `Asia/Kolkata` → `Day(2026,12,22)`; in `America/New_York` → `Day(2026,12,21)`.
  - `addingDaysAcrossDST`: in `Europe/Berlin`, `Day(2027,3,27).adding(days: 1)` → `Day(2027,3,28)`, and `.adding(days: 2)` → `Day(2027,3,29)`.

- [ ] **Step 3: Run** `swift test` in `Packages/TrackerCore`. Expected: FAIL (types not defined).
- [ ] **Step 4: Implement** `Day`, `TrackerCalendar.make`, the `Calendar` extension, and `Clock` types in the files listed. Use `calendar.dateComponents` / `calendar.date(from:)`; never add 86 400 seconds.
- [ ] **Step 5: Run** `swift test`. Expected: all `DayTests` PASS.
- [ ] **Step 6: Commit**

```bash
git add .gitignore CLAUDE.md docs Packages/TrackerCore
git commit -m "Add TrackerCore package with Day, calendar and clock"
```

---

### Task 2: Schedule and the late rule

**Files:**
- Create: `Sources/TrackerCore/Schedule/Schedule.swift`
- Test: `Tests/TrackerCoreTests/ScheduleTests.swift`

**Interfaces:**
- Consumes: `Day`, `Calendar` extension (Task 1).
- Produces:
  - `public enum ScheduleKind: String, Codable, Sendable, CaseIterable { case date, week, month, someday, none }`
  - `public struct Schedule: Equatable, Hashable, Sendable { public let kind: ScheduleKind; public let anchor: Day? }`
    - factories: `static func date(_ d: Day) -> Schedule`, `static func week(containing d: Day, calendar: Calendar) -> Schedule` (anchor = Monday), `static func month(containing d: Day, calendar: Calendar) -> Schedule` (anchor = 1st), `static let someday`, `static let none`
    - `func firstDay(calendar: Calendar) -> Day?`, `func lastDay(calendar: Calendar) -> Day?` (nil for someday/none)
    - `func isLate(today: Day, calendar: Calendar) -> Bool` — `lastDay < today`
    - `func daysLate(today: Day, calendar: Calendar) -> Int` — 0 if not late
    - `static func effective(own: Schedule, parent: Schedule?) -> Schedule` — `own` unless `own.kind == .none` and parent exists.

- [ ] **Step 1: Write failing tests:**
  - `dateLateAfterDay`: `.date(21 Dec)`: `isLate(today: 21 Dec) == false`, `isLate(today: 22 Dec) == true`, `daysLate(today: 24 Dec) == 3`.
  - `weekLateAfterSunday`: `.week(containing: 23 Dec)` anchor `21 Dec`; not late on Sun 27 Dec; late on Mon 28 Dec.
  - `splitWeekLateOnlyAfterJan3`: `.week(containing: 31 Dec 2026)` not late on 3 Jan 2027, late on 4 Jan 2027.
  - `monthLateAfterLastDay`: `.month(containing: 10 Feb 2028)` not late on 29 Feb, late on 1 Mar.
  - `somedayAndNoneNeverLate`: both `isLate(today: 1 Jan 2099) == false`.
  - `subtaskInheritsParent`: `Schedule.effective(own: .none, parent: .date(x)) == .date(x)`; `effective(own: .someday, parent: .date(x)) == .someday`.
- [ ] **Step 2: Run** `swift test --filter ScheduleTests`. Expected: FAIL.
- [ ] **Step 3: Implement** `Schedule.swift` per the interface.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `git commit -am "Add Schedule and late rule"` (add the new files first).

---

### Task 3: View membership and project sections

**Files:**
- Create: `Sources/TrackerCore/Schedule/Views.swift`
- Test: `Tests/TrackerCoreTests/ViewsTests.swift`

**Interfaces:**
- Consumes: `Schedule`, `Day`, `Calendar` extension.
- Produces:
  - `public enum TimeView: String, CaseIterable, Sendable { case today, thisWeek, thisMonth, upcoming, someday }`
  - `public func belongs(_ s: Schedule, to view: TimeView, today: Day, calendar: Calendar) -> Bool` — always `false` when `s.isLate`.
    - today: `.date == today`
    - thisWeek: `.date` within this week, or `.week` anchor == this week's Monday
    - thisMonth: `.date` within this month, or `.week` whose range overlaps this month, or `.month` == this month
    - upcoming: `firstDay > endOfMonth(today)`
    - someday: `kind == .someday`
  - `public enum ProjectSection: Int, CaseIterable, Sendable { case late, today, thisWeek, thisMonth, later, noDate, someday }` (raw value = display order)
  - `public func projectSection(for s: Schedule, today: Day, calendar: Calendar) -> ProjectSection` — late first; then the first of today / thisWeek / thisMonth that `belongs`; `.later` for upcoming; `.noDate` for `.none`; `.someday`.

- [ ] **Step 1: Write failing tests** (today = Mon 21 Dec 2026 unless noted):
  - `todayView`: `.date(21 Dec)` in today and thisWeek and thisMonth; `.date(22 Dec)` not in today.
  - `lateExcludedEverywhere`: `.date(20 Dec)` belongs to no `TimeView`; `projectSection == .late`.
  - `splitWeekInBothMonths`: `.week(containing: 31 Dec 2026)` belongs to thisMonth for today = 28 Dec 2026 **and** for today = 2 Jan 2027.
  - `upcomingStartsNextMonth`: `.date(1 Jan 2027)` in upcoming, not in thisMonth; `.month(containing: Jan 2027)` in upcoming; `.date(31 Dec)` not in upcoming.
  - `somedayOnlyInSomeday`: `.someday` in `.someday` only; `.none` in no view, section `.noDate`.
  - `sectionsOrder`: `.date(23 Dec)` → `.thisWeek`; `.month(containing: 21 Dec)` → `.thisMonth`; `.date(5 Jan 2027)` → `.later`.
- [ ] **Step 2: Run** `swift test --filter ViewsTests`. Expected: FAIL.
- [ ] **Step 3: Implement** `Views.swift`.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `"Add time views and project sections"`.

---

### Task 4: Quick-entry date phrase parser

**Files:**
- Create: `Sources/TrackerCore/Parsing/QuickEntryParser.swift`
- Test: `Tests/TrackerCoreTests/QuickEntryParserTests.swift`

**Interfaces:**
- Consumes: `Schedule`, `Day`, `Calendar` extension.
- Produces: `public struct QuickEntry: Equatable, Sendable { public let title: String; public let schedule: Schedule? }` and `public func parseQuickEntry(_ text: String, today: Day, calendar: Calendar) -> QuickEntry`.

Rules: case-insensitive; a phrase is parsed only when it is at the **start or end** of the text (after trimming); the phrase is removed and whitespace collapsed. Phrases: `today`, `tomorrow`, `this week`, `next week`, `this month`, `next month`, `someday`, weekday names (`monday`…`sunday`, next occurrence; the same weekday as today means today), explicit dates `12 jan` / `jan 12` / `12 january` (this year; if already past, next year). Optional leading `on`/`by` before a date phrase at the end is removed too. If nothing matches: `schedule == nil`, title unchanged (trimmed).

- [ ] **Step 1: Write failing tests** (today = Mon 21 Dec 2026):
  - `"Pay rent tomorrow"` → title `"Pay rent"`, `.date(22 Dec)`.
  - `"Tomorrow call mom"` → `"call mom"`, `.date(22 Dec)`.
  - `"Fix bike this week"` → `.week(containing: 21 Dec)`.
  - `"Book flights next month"` → `.month(containing: 1 Jan 2027)`.
  - `"Renew passport by 12 Jan"` → `"Renew passport"`, `.date(12 Jan 2027)`.
  - `"Dentist friday"` → `.date(25 Dec)`; `"Standup monday"` → `.date(21 Dec)`.
  - `"Learn piano someday"` → `.someday`.
  - `"Plan next month budget review"` → title unchanged, `schedule == nil` (Review Focus 3).
  - `"   "` → title `""`, `schedule == nil`.
- [ ] **Step 2: Run** `swift test --filter QuickEntryParserTests`. Expected: FAIL.
- [ ] **Step 3: Implement** with a small ordered list of anchored regexes (longest phrases first); do not use `NSDataDetector` for these fixed phrases. `NSDataDetector` may be added later only for formats these rules miss.
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `"Add quick-entry date phrase parser"`.

---

### Task 5: SwiftData models, store, and default project

**Files:**
- Create: `Model/Author.swift`, `Model/Project.swift`, `Model/TaskItem.swift`, `Model/NoteEntry.swift`, `Model/TrackerStore.swift`, `Services/TaskService.swift` (project part)
- Test: `Tests/TrackerCoreTests/TaskServiceProjectTests.swift`

**Interfaces:**
- Consumes: `Schedule`, `Day`, `Clock`.
- Produces:
  - `public enum Author: Equatable, Sendable { case owner; case agent(String) }` with `var raw: String` (`"owner"` / `"agent:<name>"`) and `init(raw: String)`.
  - `@Model public final class Project` — `id: UUID = UUID()`, `name: String = ""`, `icon: String = "folder"`, `colorHex: String = "#958f86"`, `notes: String = ""`, `notesUpdatedAt: Date?`, `deadlineKey: Int?`, `isDefault: Bool = false`, `createdAt: Date = .distantPast`, `completedAt: Date?`, `archived: Bool = false`, `sortOrder: Int = 0`, `@Relationship(deleteRule: .nullify, inverse: \TaskItem.project) tasks: [TaskItem]? = []`.
  - `@Model public final class TaskItem` — `id`, `title: String = ""`, `project: Project?`, `parent: TaskItem?`, `@Relationship(deleteRule: .nullify, inverse: \TaskItem.parent) children: [TaskItem]? = []`, `scheduleKindRaw: String = "none"`, `scheduleDayKey: Int?`, `createdAt`, `completedAt: Date?`, `completedByRaw: String?`, `rescued: Bool = false`, `archived: Bool = false`, `sortOrder: Int = 0`, `@Relationship(deleteRule: .cascade, inverse: \NoteEntry.task) notes: [NoteEntry]? = []`; computed `var schedule: Schedule { get set }`, `var isCompleted: Bool`.
  - `@Model public final class NoteEntry` — `id`, `task: TaskItem?`, `body: String = ""`, `createdAt: Date = .distantPast`, `editedAt: Date?`, `authorRaw: String = "owner"`.
  - `public enum TrackerStore { static let schema: Schema; static func makeContainer(inMemory: Bool, cloudKitContainerID: String?) throws -> ModelContainer }` — `cloudKitDatabase: .private(id)` when an id is given, else `.none`.
  - `@MainActor public final class TaskService { public init(context: ModelContext, clock: Clock, calendar: Calendar) }`
    - `@discardableResult func ensureDefaultProject() throws -> Project`
    - `func createProject(name: String, icon: String, colorHex: String) throws -> Project`
    - `func projects(includeArchived: Bool = false) throws -> [Project]` — default first, then `sortOrder`
    - `func renameProject(_ p: Project, to name: String)`
    - `func deleteProject(_ p: Project) throws` — moves open tasks to default; hard-delete if no completed tasks, else `archived = true`; throws `TaskServiceError.cannotDeleteDefault` for the default.

- [ ] **Step 1: Write failing tests** (in-memory container, `@MainActor`):
  - `createsGeneralOnce`: two calls to `ensureDefaultProject()` → one project, name `"General"`, `isDefault == true`.
  - `mergesDuplicateDefaults` (Review Focus 2): insert two `isDefault` projects created at t1 < t2, each with one task; `ensureDefaultProject()` returns the t1 project, which now has both tasks; the other is deleted; exactly one default remains.
  - `deleteProjectMovesOpenTasks`: project with one open task → after delete, task's project is General, project gone.
  - `deleteProjectWithHistoryArchives`: project with a completed task → `archived == true`, still fetchable with `includeArchived: true`.
  - `cannotDeleteDefault`: throws `.cannotDeleteDefault`.
- [ ] **Step 2: Run** `swift test --filter TaskServiceProjectTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the models, `TrackerStore`, and the project half of `TaskService`. Fetch with `FetchDescriptor` and filter in memory (data is small).
- [ ] **Step 4: Run** `swift test`. Expected: PASS.
- [ ] **Step 5: Commit** `"Add SwiftData models, store and project service"`.

---

### Task 6: Task operations, queries and the note log

**Files:**
- Modify: `Services/TaskService.swift`
- Test: `Tests/TrackerCoreTests/TaskServiceTaskTests.swift`

**Interfaces:**
- Consumes: Task 5 types, `belongs`, `projectSection`, `Schedule.effective`.
- Produces (all on `TaskService`):
  - `func createTask(title: String, schedule: Schedule, project: Project?, parent: TaskItem?, firstNote: String?, author: Author = .owner) throws -> TaskItem` — project = parent's project if parent given, else `project ?? default`.
  - `func effectiveSchedule(_ t: TaskItem) -> Schedule`, `func isLate(_ t: TaskItem) -> Bool`, `func daysLate(_ t: TaskItem) -> Int`
  - `func complete(_ t: TaskItem, by: Author = .owner, includeOpenChildren: Bool = false)`, `func uncomplete(_ t: TaskItem)`
  - `func reschedule(_ t: TaskItem, to s: Schedule)` — sets `rescued = true` if the task is late before the change.
  - `func move(_ t: TaskItem, to p: Project)` — moves the task and all descendants; if `t` has a parent, sets `parent = nil` first.
  - `func delete(_ t: TaskItem)` — open: delete (open descendants deleted, completed descendants archived); completed: `archived = true`.
  - `func openTasks(in view: TimeView) throws -> [TaskItem]` — open, not archived, top-level and subtasks, sorted by first day then `sortOrder`.
  - `func sections(for p: Project) -> [(ProjectSection, [TaskItem])]` — open top-level tasks only (subtasks render under their parent), non-empty sections in `ProjectSection` order.
  - `func completedHistory(for p: Project, limit: Int?) -> [(Day, [TaskItem])]` — newest day first, archived included.
  - `func lateCount(for p: Project) -> Int`, `func progress(for p: Project) -> (done: Int, total: Int)` (non-archived, all levels).
  - `func addNote(to t: TaskItem, body: String, author: Author = .owner) -> NoteEntry`
  - `func noteLog(for t: TaskItem) -> [NoteEntry]` — newest first.
  - `func isEditable(_ e: NoteEntry) -> Bool` — now < start of the day after `createdAt`'s day.
  - `func editNote(_ e: NoteEntry, body: String) throws` — throws `TaskServiceError.noteLocked`; sets `editedAt`.

- [ ] **Step 1: Write failing tests** (FixedClock at Mon 21 Dec 2026 10:00 local unless noted):
  - `subtaskTakesParentProject`: parent in "Home"; `createTask(... project: General, parent: parent)` → project "Home".
  - `todayListExcludesLate`: tasks `.date(21 Dec)`, `.date(20 Dec)` → `openTasks(in: .today)` has only the first; `lateCount(for: General) == 1`.
  - `rescheduleLateSetsRescued`: late task → `reschedule(to: .date(22 Dec))` → `rescued == true`; on-time task → stays `false`.
  - `moveSubtaskDetaches` (Review Focus 4): subtask moved to "Work" → `parent == nil`, `project == Work`, old parent's children no longer include it.
  - `moveParentMovesSubtree`: parent with 2 children moved → all 3 in new project.
  - `deleteCompletedArchives`: completed task → `archived == true`, still counted in `completedHistory`, not in `openTasks`.
  - `completeWithChildren`: `complete(parent, includeOpenChildren: true)` completes open children with the same `completedAt`.
  - `noteLogNewestFirst`: notes added at 09:00, 10:00, 11:00 → order 11:00, 10:00, 09:00.
  - `noteLocksAtMidnight` (Review Focus 5): entry created 21 Dec 23:50; clock 23:59:59 → `isEditable == true`; clock 22 Dec 00:00:00 → `false`, `editNote` throws `.noteLocked`.
  - `sectionsForProject`: one task each `.date(20 Dec)`, `.date(21 Dec)`, `.date(23 Dec)`, `.none`, `.someday` → sections `[.late, .today, .thisWeek, .noDate, .someday]`.
- [ ] **Step 2: Run** `swift test --filter TaskServiceTaskTests`. Expected: FAIL.
- [ ] **Step 3: Implement** the methods above in `TaskService.swift`. Save the context after each write.
- [ ] **Step 4: Run** `swift test`. Expected: all tests PASS.
- [ ] **Step 5: Commit** `"Add task operations, views and note log"`.

---

### Task 7: macOS app shell (XcodeGen, container, sidebar, time lists)

**Files:**
- Create: `project.yml`, `App/Info.plist`, `App/TaskTracker.entitlements`, `App/Sources/TaskTrackerApp.swift`, `Theme.swift`, `RootView.swift`, `Sidebar/SidebarView.swift`, `Lists/TimeListView.swift`, `Lists/TaskRow.swift`

**Interfaces:**
- Consumes: `TrackerStore.makeContainer`, `TaskService`, `TimeView`, `Project`.
- Produces:
  - `enum SidebarSelection: Hashable { case time(TimeView); case project(UUID) }` (in `RootView.swift`)
  - `struct Theme` with static colours: `bg #faf8f5`, `sidebar #f3efe9`, `line #ebe5dc`, `text #2b2a33`, `muted #958f86`, `accent #7c5cff`, `accentSoft #f1ecff`, `late #f2994a`, `success #2fbf71`; `static func color(for: TimeView) -> Color` (Today `#f2b01e`, This Week `#ef5da8`, This Month `#3b8cff`, Upcoming `#a06cd5`, Someday `#b8a27a`); radii `card 12`, `row 10`, `checkbox 5`.
  - `TaskService` provided to views via `@Environment` (an `@Observable` wrapper `AppModel` holding the service and a `refreshToken`).
  - `TaskRow(task:)` — rounded-square checkbox, title, chips (note count, subtask progress), right-side date text ("Wed", "This week", "January", "12 Jan", "3 days late" in `Theme.late`).

- [ ] **Step 1: Install XcodeGen** — `brew install xcodegen`. Expected: `xcodegen --version` prints a version.
- [ ] **Step 2: Write `project.yml`**: app target `TaskTracker`, platform macOS, deployment `15.0`, bundle id `com.personal.tasktracker` (placeholder; owner may change), local package `Packages/TrackerCore`, remote package `swift-markdown-ui` (`from: 2.4.0`), entitlements with App Sandbox and iCloud CloudKit container `iCloud.com.personal.tasktracker`. Add build setting `TRACKER_CLOUDKIT_CONTAINER` → Info.plist key `TrackerCloudKitContainer`; empty by default so the app runs without a signing team.
- [ ] **Step 3: Implement** `TaskTrackerApp` (reads the Info.plist key; passes it or `nil` to `makeContainer`; calls `ensureDefaultProject()` on launch), `RootView` (3-column `NavigationSplitView`), `SidebarView` (Today, This Week, This Month, Upcoming, Someday with counts and coloured SF Symbols `sun.max.fill`, `calendar`, `calendar.badge.clock`, `calendar.badge.plus`, `archivebox`; then a "Projects" section with progress pie and orange "N late"), `TimeListView` (28 pt bold title with coloured icon, date subtitle, rows), `TaskRow`.
- [ ] **Step 4: Build** — `xcodegen generate && xcodebuild -scheme TaskTracker -destination 'platform=macOS' build`. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 5: Run and check** — launch the built app; sidebar shows the five lists and "General"; empty lists render without errors. Take a screenshot for the owner.
- [ ] **Step 6: Document iCloud setup** in `docs/README.md`: set a signing team and `TRACKER_CLOUDKIT_CONTAINER = iCloud.com.personal.tasktracker` in `project.yml`, then regenerate.
- [ ] **Step 7: Commit** `"Add macOS app shell with sidebar and time lists"` (include `project.yml`, not the generated `.xcodeproj`; add `*.xcodeproj` to `.gitignore`).

---

### Task 8: Project page and task detail with note log

**Files:**
- Create: `App/Sources/Lists/ProjectView.swift`, `Detail/TaskDetailView.swift`, `Detail/NoteLogView.swift`
- Modify: `RootView.swift` (route `.project`, selected task → detail column)

**Interfaces:**
- Consumes: `TaskService.sections(for:)`, `completedHistory`, `progress`, `noteLog`, `addNote`, `isEditable`, `editNote`, `complete`, `uncomplete`; `MarkdownUI.Markdown`.

- [ ] **Step 1: Implement `ProjectView`** per spec 9.7, plus a "New project" sheet from the sidebar footer + (name, SF Symbol, colour from the list colours, optional deadline) and rename/delete in the project's context menu (delete calls `deleteProject`; hidden for General): title with large progress pie; pills "N of M done" and optional deadline; project notes card rendered with `Markdown`, Edit button toggles a `TextEditor` and saves `notes` + `notesUpdatedAt`; sections from `sections(for:)` with headers (Late in `Theme.late`); subtasks indented under their parent; Completed section showing the last 10 by day with "show all".
- [ ] **Step 2: Implement `TaskDetailView` + `NoteLogView`** per spec 9.4: title with checkbox; pills (schedule / "Was due … · N days late", project); "Add follow-up… (Markdown)" editor at the top, ⌘↩ saves via `addNote`; entries newest first, each with timestamp, "edited HH:MM" tag, lock icon when `!isEditable`, pencil to edit when editable; the oldest entry tagged "original note"; agent author shown as "via <name>".
- [ ] **Step 3: Build** — `xcodebuild -scheme TaskTracker build`. Expected: `** BUILD SUCCEEDED **`.
- [ ] **Step 4: Run and check** with seeded data (a debug-only "Load sample data" menu item that creates the mockup's Home Renovation project): project page matches `docs/design/mockups/v3-projects-overview.html` screens 1–2 in structure; adding a follow-up puts it at the top; an entry from yesterday shows the lock. Screenshot for the owner.
- [ ] **Step 5: Commit** `"Add project page and task detail note log"`.

---

### Task 9: New Task panel (the one place to add)

**Files:**
- Create: `App/Sources/NewTask/NewTaskPanel.swift`
- Modify: `RootView.swift` (round + button bottom-right, ⌘N command, sheet presentation)

**Interfaces:**
- Consumes: `parseQuickEntry`, `Schedule` factories, `TaskService.createTask`, `projects()`.

- [ ] **Step 1: Implement `NewTaskPanel`** per spec 9.2 and `docs/design/mockups/v2-new-task-panel.html` screen 1: title field (live-parses with `parseQuickEntry`; a parsed phrase updates the When chip), Markdown notes field, chips When / Project (preset to the open project, else General) / Inside (preset to the selected task when one is selected, with a clear button); When picker with quick choices Today, Tomorrow, This week, Next week, This month, Next month, Someday, No date, plus a `DatePicker(.graphical)` for an exact day; footer "⌘↩ save · esc cancel" and "Add task". On save: `createTask(title: parsed title, schedule: picked or parsed or .none, project:, parent:, firstNote: notes.isEmpty ? nil : notes)`.
- [ ] **Step 2: Wire entry points**: + button (46 pt accent circle, bottom-right of list column) and ⌘N (`CommandGroup(replacing: .newItem)`) both present the same panel.
- [ ] **Step 3: Build** — expected `** BUILD SUCCEEDED **`.
- [ ] **Step 4: Run and check**: typing "Fix bike this week" and ⌘↩ creates "Fix bike" in This Week under General; adding while a project is open presets that project; "Plan next month budget review" keeps the full title with When = No date. Screenshot for the owner.
- [ ] **Step 5: Run** `swift test` in `Packages/TrackerCore`. Expected: all PASS (no regressions).
- [ ] **Step 6: Commit** `"Add New Task panel with When picker and quick-entry parsing"`.

---

## Done when

- `swift test` passes in `Packages/TrackerCore`.
- `xcodebuild -scheme TaskTracker build` succeeds.
- The owner can add tasks (panel, ⌘N, +), see them in the five time lists and project pages, see late tasks only in projects, and keep a newest-first note log.
- iCloud sync is enabled by setting `TRACKER_CLOUDKIT_CONTAINER` and a signing team (owner step; documented in `docs/README.md` by Task 7).
