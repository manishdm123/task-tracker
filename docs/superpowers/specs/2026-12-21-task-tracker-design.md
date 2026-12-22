# Task Tracker — Design

Date: 2026-12-21
Status: Approved by owner ("lets build"), 2026-12-21
Mockups: `docs/design/mockups/` (open the HTML files in a browser). The final reference is `v3-projects-overview.html`.

## 1. Intent

A personal productivity app for one person (the owner). It runs on macOS now and on iPhone later.

The owner wants one place for tasks, projects and habits, with a gentle game layer that pulls them back each day. The app must make consistency feel rewarding. It must never make the owner avoid it. External AI agents can connect through MCP to read and change the data, if the owner allows it.

**Guiding rule: reward action, never punish a miss.** A miss already costs the owner something. The app does not add guilt on top.

## 2. Goals

1. Add tasks from one place (the New Task panel) with an exact date, a week, a month, or Someday. A task with no date is Someday.
2. Group tasks in **Projects**. Every task belongs to a project; the default project is **General**.
3. Nest tasks to any depth (subtasks).
4. Attach a timestamped Markdown log to a task: a first note, then follow-ups. Newest entry shows first.
5. Show tasks in Today, This Week, This Month, Upcoming, Someday, and per-project views.
6. Missed tasks leave the time views and show as **Late** in their project.
7. Track habits: "do X, Y times per day / week / month."
8. Gamify progress with XP, levels, a daily goal, streaks with freezes, habit rings, badges, and a satisfying check-off.
9. An **Overview** page: open tasks for today / week / month, late tasks by project, habit history; a History tab with stats.
10. Multi-select tasks for bulk actions.
11. MCP server so external AI agents can connect, with an access setting: Off / Read-only / Read & modify.
12. Sync all data through the owner's private iCloud, with a small data footprint.

## 3. Non-goals (v1)

- iPhone app. The code must make it easy later, but v1 ships macOS only.
- Sharing, collaboration, or multiple users.
- Repeating tasks (habits cover repeated behavior).
- Tags, Areas, headings inside lists.
- Per-task reminders at a set time. Only one morning notification exists.
- Calendar integration.
- Attachments or images in notes.
- A Trash with recovery.
- MCP access from other machines.

## 4. Anti-goals (failure even if it works)

- Late tasks feel like a shame pile.
- The app nags: more than one notification per day.
- Points are lost, or a single bad day erases long progress.
- Changing a setting rewrites past results.
- Leaderboards or comparison with others.
- iCloud data grows large because of logs, events, or duplicated derived data.
- An agent's change is impossible to tell apart from the owner's, or impossible to undo.

## 5. Constraints

- Platform: macOS 15 or later. iPhone later.
- Storage and sync: iCloud private database. Free for the owner. Data is visible only to the owner's Apple ID.
- Data must stay lean. Target: 10,000 tasks with notes use about 10–20 MB.
- Most code must be reusable on iPhone. Mac-only parts (menu bar, global hotkey, MCP server) stay in a separate layer.

## 6. Approaches considered

### 6.1 Data and sync

| Option | Summary | Trade-off |
|---|---|---|
| **A. SwiftUI + SwiftData + automatic CloudKit sync** | Apple's newest data layer. Sync is automatic. | Least code. Sync timing is automatic. Model limits: all fields need defaults or must be optional, no unique constraints, relationships must be optional. |
| B. SwiftUI + Core Data + NSPersistentCloudKitContainer | Mature version of A. | More control and debug tools. More boilerplate. Same model limits. |
| C. SwiftUI + SQLite (GRDB) + CKSyncEngine | Own database and sync logic. | Full control. About 2–3× the work. Conflicts handled by hand. |

Dropped early: Electron/Tauri (no direct iCloud sync, no code sharing with a native iPhone app).

**Decision: A (SwiftData).** Chosen by the owner. If sync limits become a problem, migrate to C.

### 6.2 MCP hosting

| Option | Trade-off |
|---|---|
| **App hosts the MCP logic; a bundled stdio helper forwards to it** | One process writes the data, so sync stays safe. Works with stdio clients (Claude Desktop, Claude Code). Needs the app running. |
| Helper opens the SwiftData store directly | Works with the app closed, but two processes write a CloudKit-mirrored store. Risk of corruption and sync conflicts. |
| App serves Streamable HTTP on localhost only | No helper, but some clients support only stdio, and an open port needs more hardening. |

**Decision: app hosts, stdio helper forwards** (builder's call, stated to the owner). The menu bar item keeps the app running in the background. A localhost HTTP transport can be added later.

## 7. Tech stack

- UI: SwiftUI. Icons: SF Symbols.
- Data: SwiftData. Synced store: `ModelConfiguration` with `cloudKitDatabase: .private(<container id>)`. Local-only store (agent activity log): a second `ModelConfiguration` with `cloudKitDatabase: .none`.
- Markdown display: `swift-markdown-ui` (gonzalezreal/swift-markdown-ui).
- Global hotkey: `KeyboardShortcuts` (sindresorhus/KeyboardShortcuts).
- MCP: official Swift SDK `modelcontextprotocol/swift-sdk`.
- Date parsing in quick-add: `NSDataDetector` plus custom rules (see 9.2).
- Small synced settings (hotkey, notification time, sound on/off): `NSUbiquitousKeyValueStore`. The daily goal is NOT stored here (see 12.4).
- Notifications: `UserNotifications`, local only.

## 8. Information architecture

Sidebar, top to bottom:

1. **Player card**: level, XP bar (e.g. 340 / 500 XP), streak (flame icon, "12-day streak"), today's goal dots (●●○).
2. **Overview**
3. **Today**, **This Week**, **This Month**, **Upcoming**, **Someday** — each with an open-task count.
4. **Projects** header, then each project: progress pie (done ÷ total), name, late count in orange if > 0 ("1 late"). General is first.
5. **Habits** header, then each habit: ring, name, "1/3 wk".
6. Footer icons: New project / habit (+), Badges (trophy), Settings (gear).

Main area: the selected list. Detail pane (right): the selected task.

## 9. Tasks

### 9.1 Task fields

- Title (plain text).
- Project (required; defaults to General).
- Parent task (optional, for nesting). A subtask always has its parent's project.
- Schedule kind and value:
  - `date` — a calendar day.
  - `week` — a week window (stored as the Monday of that week).
  - `month` — a month window (stored as the 1st of that month).
  - `someday` — parked by choice. Never late.
  - `none` — only means "same as parent" on a subtask. A top-level task given no date is stored as `someday`; so is a subtask detached by a move. A one-time launch step converts older top-level `none` tasks to `someday`.
- Created date.
- Completed date (empty if open).
- Completed-by: `owner` or an agent client name.
- `rescued` flag (see 9.6).
- Archived flag (see 9.8).
- Sort order among siblings.

### 9.2 The New Task panel (the one place to add)

Opened by: the round **+** button (bottom right of any list), **⌘N**, and the global hotkey **⌥Space** (configurable; works when the app is in the background). All three open the same panel.

Panel contents:
- Title field. Typing a date phrase sets **When** automatically: "today", "tomorrow", "this week", "next week", "this month", "next month", "someday", weekday names, and explicit dates ("12 Jan"). The phrase is removed from the saved title.
- Notes field (Markdown). Becomes the first note entry.
- Chips: **When** (current value), **Project** (preset to the open project, else General), **Add subtask**.
- **When picker**: left column of quick choices — Today, Tomorrow, This week, Next week, This month, Next month, Someday. On a subtask, the first choice is "Same as parent". Right column: a month calendar; click a day for an exact date.
- Footer: "⌘↩ save · esc cancel", **Add task** button.

If the panel is opened while a task is selected, an "Inside: <task>" option makes the new task a subtask.

### 9.3 Nesting

- No depth limit. The UI indents each level.
- A subtask can have its own schedule. If it has `none`, it inherits the parent's schedule for display and late rules.
- Completing all subtasks does **not** complete the parent.
- Completing a parent with open subtasks: ask once ("Complete 2 open subtasks too?").

### 9.4 Note log (first note + follow-ups)

- A task has zero or more note entries. Each has Markdown text, a created timestamp, an author (`owner` or agent client name), and an optional edited timestamp.
- **Newest first.** The "Add follow-up… (Markdown)" box sits at the top of the detail pane. Below it, entries in reverse time order. The first entry ever written sits at the bottom and is tagged "original note".
- **Editing:** an entry stays editable until local midnight of the day it was created (owner's decision). After that it locks (lock icon). An edited entry shows "edited HH:MM".
- Agent-written entries show a tag with the client name (e.g. "via Claude").

### 9.5 Views

All dates use the Mac's local time zone. Weeks start on Monday. Archived and completed tasks are excluded from open-task views.

| View | Shows open, non-late tasks where… |
|---|---|
| Today | schedule = `date` today |
| This Week | `date` in this week, or `week` = this week |
| This Month | `date` in this month, or a `week` window that overlaps this month (a week spanning two months shows in both), or `month` = this month |
| Upcoming | `date` / `week` / `month` starting after the current month. Shown as a timeline grouped by week for the rest of this week and the next 4 weeks, then by month. |
| Someday | schedule = `someday` (all projects), which includes tasks with no date |
| Project | all tasks of that project, in sections (9.7) |

Late tasks never show in Today / This Week / This Month / Upcoming.

### 9.6 The late rule

- `date`: late after midnight at the end of that day.
- `week`: late after Sunday 23:59 of that week.
- `month`: late after the last day of the month, 23:59.
- `someday` and `none`: never late.
- Subtask with `none`: uses the parent's schedule.

Late is **computed**, never stored. The app writes nothing at midnight.

Late tasks appear:
- in their project's **Late** section (top, orange, "3 days late");
- as a count next to the project in the sidebar ("1 late");
- in Overview → "Late, by project".

**Rescue bonus:** completing a task that is late gives +15 XP instead of +10/+5. Rescheduling a late task (to any date/window or Someday) sets `rescued = true`, so it still earns +15 when completed later.

### 9.7 Project page

Top to bottom:
1. Title with large progress pie and the project icon/colour.
2. Pills: "4 of 9 done", optional "Deadline 31 Jan".
3. **Project notes card**: one Markdown document about the project (goal, budget, contacts, links). Editable at any time via an Edit button. This is not a log; it is one living text.
4. Sections of open tasks: **Late** · **Today** · **This week** · **This month** · **Later** (dates/windows after this month) · **Someday** (includes tasks with no date). Empty sections are hidden. Each task row shows its date on the right ("Wed", "This week", "January", "12 Jan", "3 days late").
5. **Completed**: history of closed tasks in this project, grouped by completion day (Yesterday, 15 December…), each with XP earned and "rescued", "late" or "via <agent>" marks. Shows the last 10 by default; "show all" expands.

### 9.8 Completing, un-completing, deleting

- Completing plays the check-off effect (section 13) and moves the task to Completed after about 1 second.
- Un-completing is allowed. Its XP is removed.
- Deleting an open task: hard delete, with confirmation.
- Deleting a completed task: archive (hidden) so earned XP stays. Every query filters archived items.
- Deleting a parent: open subtasks hard-deleted, completed ones archived.

### 9.9 Multi-select

- ⌘-click and ⇧-click select several tasks in any list. ⌘A selects all in the list.
- A dark floating bar appears at the bottom: "3 selected" · Today · This week · Date… · Move (to project) · Someday · Complete · Delete.
- Bulk Complete plays one combined effect and shows the total XP ("+30 XP").
- The bar shows only icons, with tooltips, when the labels do not fit. This includes the default column width.
- A confirmation (or the Date… picker) acts on the tasks that were selected when it opened.
- After a list reload, a single selection stays. A multi-selection drops the tasks that left the list.
- Overview cards take single clicks only; multi-select works in the task lists.

## 10. Projects

### 10.1 Fields

- Name, SF Symbol icon, colour (from a fixed palette).
- Notes (one Markdown text, with last-edited timestamp).
- Optional deadline (a date). Shown as a pill. Informational only in v1: it does not drive the late rule.
- Created date, completed date, archived flag, sort order.
- `isDefault` flag. Exactly one default project: **General**. It can be renamed, not deleted or completed.

### 10.2 Behavior

- Projects appear in the sidebar in sort order; drag to reorder, or right-click → Move up / Move down. General stays first.
- Dragging a task onto a project in the sidebar moves it there. Dragging onto Today / This Week / This Month / Someday reschedules it.
- **Complete project**: allowed when all tasks are done, or early — then the owner chooses to complete or move the open tasks (to General or another project). Earns +50 XP. Completed projects leave the main list and appear under a collapsed "Completed projects" group at the end of the Projects section.
- **Delete project**: allowed only for projects with no completed tasks; otherwise archive (hide). Open tasks are moved to General first.

## 11. Habits

### 11.1 Fields

- Name, SF Symbol icon, colour.
- Target count and period: per **day**, **week**, or **month**.
- Editing the target applies from the **next** period (tomorrow, next week, next month). The current period keeps its target, so an edit never lowers XP already earned. The edit sheet says when it applies. The period kind cannot change after creation.
- Pause ranges: list of (start, end) day pairs; end empty while paused.
- Archived flag (deleting a habit archives it so XP stays).
- Created date, sort order.

### 11.2 Check-ins

- One click on the habit's ring in the sidebar (or its row) adds one check-in for today. Multiple per day allowed.
- Storage: one record per habit per day, with a count.
- Undo: right-click → "Remove one check-in".

### 11.3 Periods

- Day periods reset at midnight. Week periods reset Monday. Month periods reset on the 1st.
- A missed period does not create anything. The ring stays unfilled; the next period starts fresh.
- Paused days/periods do not count in rings, scores, or badges.

### 11.4 Display

- Sidebar: ring + "1/3 wk".
- Habit detail: ring, 12-week heatmap, % of periods hit, best run, pause/resume button.
- Overview: per-habit 12-period heatmap row (see 14).

## 12. Gamification

### 12.1 Principles

- XP, levels, streaks, freezes, and late status are **derived** at read time from tasks, check-ins, and the small stored records below.
- **The past is frozen.** Settings changes and deletes never rewrite earned progress.

### 12.2 XP

| Action | XP |
|---|---|
| Complete a top-level task | +10 |
| Complete a subtask | +5 |
| Complete a late or rescued task | +15 (instead of the above) |
| One habit check-in | +5 (capped at the habit's target per period) |
| Fill a habit ring for a period | +20 bonus |
| Complete a project | +50 |

- Agent completions earn XP the same as the owner's (owner's decision). They are marked "via <agent>".
- No action subtracts XP, except undoing the action that gave it.

### 12.3 Levels

- Level N needs `50 × N × (N + 1) / 2` total XP (50, 150, 300, 500 …).
- A level-up shows a short celebration overlay (one line, dismisses itself).

### 12.4 Daily goal and streak

- Daily goal: N completions per day. Default 3. Set in Settings.
- What counts: each completed task = 1. Each habit counts at most 1 per day, however many check-ins (owner's decision).
- **Goal history** is stored in the synced store: each change stores (effective day, goal). Each past day uses the goal in force that day.
- A day with the goal met extends the streak.
- **Freezes:** one per calendar week, used automatically on a missed day. Computed, not stored.
- Sidebar shows today's progress as dots.

### 12.5 Badges

Stored once earned (id, earned date). Never removed. Initial set:
- First task completed. First project completed. 5 projects completed.
- 7-, 30-, 100-day streak.
- 100, 500, 1,000 tasks completed.
- Zero late tasks across all projects (after having 5+ late at once).
- First habit ring filled; 4 rings in a row for one habit.

Badges view: grid of earned (colour) and locked (grey, with hint) badges.

### 12.6 Weekly summary

From the first app open in a new week (even when that is not Monday), a card at the top of Overview and Today shows last week until it is closed: tasks done, XP earned, rings filled, streak status, late tasks rescued. No card when last week had no completions. With Gamification off, the card is also hidden when last week had no completed tasks and no rescued ones.

### 12.7 Gamification switch

- Settings has a **Gamification** switch (default on). When off, the app hides the player card, XP, levels, streaks, badges, toasts and the level-up overlay. Progress keeps counting and is stored, so nothing is lost.
- When the switch turns on again, the last celebrated level is set to the current level and pending badge toasts are cleared, so nothing earned while off bursts at once.
- The switch is stored per Mac in `UserDefaults` (`gamificationEnabled`).
- When off, the Overview, weekly summary and bulk actions also hide: goal dots, the XP and Daily goal KPI cards, the met / missed / freeze colours and legend (bars use the accent colour), the rescue hint, XP, "rings filled" and streak lines in the weekly summary, and the combined "+N XP" float.

## 13. Satisfying check-off

On completing a task:
1. The checkbox fills with the accent colour and scales up briefly (~180 ms).
2. Six small coloured dots burst outward from the checkbox (~600 ms).
3. "+10 XP" (or the actual amount) floats up and fades (~1.1 s).
4. A soft click sound plays (toggle in Settings; default on).
5. The sidebar XP bar animates to its new width.
6. The title gets a strikethrough; after ~1 s the row slides into Completed.

Respect "Reduce motion": replace burst and float with a simple fade.

## 14. Overview page

Title: Overview, with today's date. A segmented control: **Now** | **History**.

**Now tab:**
- Three cards side by side: **Today**, **This Week**, **This Month**. Each shows "N open · M done"; today's card also shows goal dots. Lists open tasks (checkbox, title, project dot + name). Shows up to 4, then "+N more" (opens that view). Tasks can be completed from here.
- **Late, by project** card: each project with its late count (orange; green 0). Hint: "Complete a late task: +15 XP rescue bonus."
- **Habits · last 12 periods** card: one row per habit — icon, name, target, 12-cell heatmap (darker = closer to target; hatched = paused), % of periods hit, best run.

**History tab:**
- Period switch: Week | Month | Year.
- ‹ › arrows step to earlier periods. There is no future period.
- KPI cards: Tasks done (vs planned), XP earned, Daily goal hit (days, freezes used), Rescued (late tasks completed). Each with change vs previous period.
- "Planned" = tasks whose schedule window ends inside the period, done or not. It uses current schedules, so a rescheduled task moves to its new period.
- Change vs previous period compares the same number of elapsed days (Wednesday compares Mon–Wed with last Mon–Wed). A finished period compares whole with whole.
- Completions-per-day bar chart (per week for Year), with goal met / missed / freeze legend. A freeze day with no completions shows a short bar in the freeze colour; a missed day with none shows no bar.

## 15. Visual design

Reference: `docs/design/mockups/v3-projects-overview.html` (and `v2-new-task-panel.html` for the New Task panel). Inspired by Things 3's calm, spacious layout; not a copy of its look.

- Style: **soft cards**. Warm off-white background, white rounded cards with soft shadows.
- Palette (light):
  - Background `#faf8f5`, sidebar `#f3efe9`, lines `#ebe5dc`, text `#2b2a33`, muted `#958f86`.
  - Accent purple `#7c5cff`, accent soft `#f1ecff`, XP gradient `#7c5cff → #c86bff`.
  - Late / warm `#f2994a`, success `#2fbf71`.
  - List colours: Today `#f2b01e`, This Week `#ef5da8`, This Month `#3b8cff`, Upcoming `#a06cd5`, Someday `#b8a27a`, Overview `#7c5cff`.
- Dark mode: supported. Builder derives the dark palette (same hues; dark warm greys). Until that palette exists, the whole app uses the light appearance, also when macOS is in Dark mode.
- Corner radius: cards 12 pt, task rows 10 pt, checkboxes 5 pt (rounded square).
- Typography: SF Pro. List titles 28 pt bold; task rows 13 pt.
- Spacing: generous; main content padding about 48 pt.
- Icons: SF Symbols, coloured per list/project.

## 16. Mac-specific features

- **Menu bar item**: today's open count; click shows Today's tasks and a quick-add field. Keeps the app running when the main window is closed (needed for MCP).
- **Global hotkey** ⌥Space → New Task panel.
- **Search** (⌘F): titles, note entries, project notes.
- **One morning notification** at a configurable time listing Today's tasks. No other notifications.
- **Keyboard**: ⌘N new task, ⌘1…⌘6 switch lists, Space complete selected, ⌘↩ save in panels, ⌫ delete (with confirm). Builder may add more.

## 17. MCP for external AI agents

### 17.1 Setting

Settings → **AI Agents** → Access:
- **Off** (default): the IPC listener does not run; the helper returns "access is off".
- **Read-only**: read tools only.
- **Read & modify**: read and write tools.

### 17.2 Architecture

```
AI client (Claude Desktop / Claude Code)
   │ stdio (MCP)
   ▼
tasktracker-mcp  (helper binary inside the .app bundle)
   │ local IPC (Unix domain socket in the app's container, or XPC)
   ▼
Task Tracker.app  → MCP tool handlers → SwiftData (single writer) → iCloud
```

- The app owns all reads and writes. The helper only forwards.
- If the app is not running, the helper launches it (hidden) and waits up to 5 s.
- Only local connections. No network port in v1.

### 17.3 Clients and tokens

- Each client is registered in Settings with a name (e.g. "Claude Desktop") and gets a token.
- The setup snippet shown in Settings includes the helper path and token (passed as an env var in the client's config).
- Tokens can be revoked. A revoked or unknown token gets an error.
- Client list is stored locally; tokens in the Keychain. Not synced.

### 17.4 Tools

Read (Read-only and Read & modify):
- `list_projects` — projects with counts (open, late, done) and progress.
- `get_project` — project notes and its tasks by section.
- `list_tasks` — filter by view (today, this_week, this_month, upcoming, someday, late), project, text, include_completed.
- `get_task` — task with subtasks and note log.
- `search` — titles, notes, project notes.
- `list_habits` — habits with current-period progress.
- `get_overview` — the Overview "Now" data.
- `get_stats` — the History data for week / month / year, XP, level, streak.

Write (Read & modify only):
- `create_task` — title, project, parent, schedule (date / week / month / someday; none on a top-level task means someday), first note.
- `update_task` — title, schedule, project, parent.
- `complete_task`, `uncomplete_task` — earns/removes XP like the owner's action.
- `add_follow_up` — appends a note entry authored by the client.
- `create_project`, `update_project_notes`.
- `check_in_habit`.

Not available to agents in v1: deleting tasks, projects or habits; editing existing note entries; changing settings.

### 17.5 Activity log and undo

- Every write by an agent is recorded locally: time, client, tool, target, a short summary, and the data needed to undo it.
- Settings → AI Agents shows the recent log with an **Undo** button per entry.
- The log is local only (non-synced store), and keeps 90 days.
- Agent-authored content is marked in the UI ("via <client>").

## 18. Data model (synced)

All entities follow SwiftData + CloudKit rules: every attribute optional or defaulted, relationships optional, no unique constraints.

- **Project**: id (UUID), name, icon, colour, notes, notesUpdatedAt, deadline?, isDefault, createdAt, completedAt?, archived, sortOrder, earnedXP (frozen at completion), tasks.
- **TaskItem**: id, title, project, parent?, children, scheduleKind, scheduleDay?, createdAt, completedAt?, completedBy?, rescued, archived, sortOrder, earnedXP (frozen at completion), notes.
- **NoteEntry**: id, task, body, createdAt, editedAt?, author.
- **Habit**: id, name, icon, colour, period, targetChanges (encoded list of effective day + target), pauseRanges (encoded), archived, createdAt, sortOrder, days.
- **HabitDay**: habit, day, count.
- **GoalChange**: effectiveDay, goal.
- **EarnedBadge**: badgeId, earnedAt.

Local-only store: **AgentActivity** (time, client, tool, targetId, summary, undoPayload).

Rules:
- Calendar days are stored as day values (year, month, day), not timestamps, so they do not shift with time zone.
- Duplicate records from two devices (e.g. two HabitDay rows for one day, two default projects, duplicate GoalChange or EarnedBadge) are merged on read and compacted on write.
- No event logs in the synced store.

## 19. Code structure

- **TrackerCore** (Swift package, no AppKit/UIKit): models, schedule and late logic, view queries, gamification calculations, date-phrase parser, MCP tool handlers (pure functions over the model). Fully unit-tested. Inject "now" and calendar everywhere.
- **TrackerUI** (SwiftUI, shared): lists, detail, Overview, New Task panel, effects.
- **macOS app target**: window, sidebar layout, menu bar item, global hotkey, IPC listener for MCP, settings.
- **tasktracker-mcp** (command-line target, bundled in the app): stdio MCP server that forwards to the app.
- Later: **iOS app target** reusing TrackerCore and TrackerUI.

## 20. Testing

- Unit tests (TrackerCore): late rule at edges (Sunday 23:59, month end, DST), view membership incl. split weeks, Upcoming grouping, XP table, rescue logic, level curve, streak + freeze + goal history, habit periods + pause, badge triggers, date-phrase parser, MCP tool handlers per access mode.
- UI checks: New Task panel flow, multi-select bar, check-off effect with Reduce motion.
- Integration: helper ↔ app IPC; access mode Off / Read-only / Read & modify; token revoke.
- Manual: iCloud sync between two Macs (or two user accounts) before release.

## 21. Left to the builder

- Dark palette details, exact animation curves, sound asset.
- Extra keyboard shortcuts.
- Exact wording of badges, weekly summary, and empty states.
- Upcoming timeline exact grouping thresholds.
- IPC mechanism choice (Unix socket vs XPC).
- App name and bundle id (working name: "Task Tracker").

## 22. Decision log

| Decision | By |
|---|---|
| SwiftData + iCloud | Owner |
| Time windows (week / month) as well as dates | Owner |
| Habit check-ins count once per habit per day toward the goal | Owner |
| Note entries editable until end of day | Owner |
| Soft-cards style, Things 3 as inspiration | Owner |
| One New Task panel for all adding | Owner |
| Overview page (open tasks by period + habit history) | Owner |
| Note log newest first | Owner |
| Projects; default project; project notes; completed history | Owner |
| Missed tasks leave time views, stay in project as Late | Owner |
| Satisfying check-off; multi-select | Owner |
| MCP with Off / Read-only / Read & modify | Owner |
| Agents can complete tasks and earn XP | Owner |
| App hosts MCP, stdio helper forwards | Builder |
| Past results frozen (goal history, badges stored) | Builder, from anti-goals |
| Weeks start Monday; habit per-day period; XP values; level curve | Builder |
| No agent deletes; local activity log with undo | Builder |
| 2026-12-21: Archived tasks never appear in completed history or progress (spec 9.8 wins) | Owner, final review |
| 2026-12-21: Task row context menu in Phase 1: Reschedule, Move to project, Rename, Delete | Owner, final review |
| 2026-12-21: Task detail shows a Subtasks section (below the pills, above the note log) with an "Add subtask" button; the New Task panel has an "Add subtask" chip listing the project's open tasks as a tree | Owner |
| 2026-12-21: No date is Someday. Top-level tasks with no date are stored as `someday`; `none` only means "same as parent" on a subtask. The "No date" section, picker choice and label are removed | Owner |
| 2026-12-21: Frozen task and project XP: `earnedXP` is set at completion and reset to 0 on un-complete or reopen; XP total is their sum (archived included) plus habit XP; one-time backfill for Phase 1 tasks | Builder, Phase 2 plan |
| 2026-12-21: Frozen habit targets: a target edit appends a target change effective on the first day of the next period (edits in the same period replace it); a period uses the newest change effective on or before its **first** day (none: the oldest change); period kind cannot change after creation | Builder, Phase 2 plan; amended at final review |
| 2026-12-21: Paused periods: a period containing any paused day is shown hatched and excluded from % hit, best run and ring badges; check-ins disabled while paused; earned XP stays | Builder, Phase 2 plan |
| 2026-12-21: "Zero late" badge needs a hidden `late5Seen` badge, stored the first time total late count is 5 or more; `zeroLate` is earned when `late5Seen` exists and late count is 0 | Builder, Phase 2 plan |
| 2026-12-21: Level-up overlay shows once: last level shown is kept in local `UserDefaults` (`lastCelebratedLevel`), not in the synced store | Builder, Phase 2 plan |
| 2026-12-21: Minimal Settings window in Phase 2: Gamification toggle (default on), Daily goal stepper 1-10 (hidden when Gamification is off), Check-off sound toggle (default on); full Settings is Phase 4 | Builder, Phase 2 plan |
| 2026-12-21: The Gamification switch is stored per Mac (`UserDefaults` key `gamificationEnabled`), not synced; Phase 4 may move settings to the synced store | Builder, Phase 2 plan |
| 2026-12-21: A habit target edit applies from the next period, not the current one. Why: with the current period taking the new target, raising it mid-period lowered that period's XP (lost ring bonus), which breaks 12.2 "no action subtracts XP" | Controller, final review |
| 2026-12-21: Badges are also evaluated at launch and on a new day, clock change or wake, silently (stored, no toast). A badge found this way gets earned date = that moment | Builder, final review |
| 2026-12-21: Deleting a completed project archives it (keeps its +50 XP and its count toward project badges); late open tasks in completed projects count toward the total late count | Builder, final review |
| 2026-12-21: "Planned" for a period = tasks whose schedule window ends inside the period, done or not; computed from current schedules, so a rescheduled task moves to its new period | Builder, Phase 3 plan |
| 2026-12-21: Change vs previous period compares the same number of elapsed days; a finished period compares whole with whole | Builder, Phase 3 plan |
| 2026-12-21: History has ‹ › arrows to step to earlier periods (without them, History is empty every Monday morning); there is no future period | Builder, Phase 3 plan |
| 2026-12-21: Historic freezes use the same walk as the current streak, repeated for each earlier streak; a calendar week still has only one freeze in total | Builder, Phase 3 plan |
| 2026-12-21: Weekly summary shows from the first app open in a new week, even when that is not Monday, as a card at the top of Overview and Today until it is closed; skipped when last week had no completions | Builder, Phase 3 plan |
| 2026-12-21: Bulk Move skips tasks already in the target project, and moves a selected parent with its subtasks still nested | Builder, Phase 3 plan |
| 2026-12-21: Multi-select covers open tasks only; completed rows keep single selection | Builder, Phase 3 plan |
| 2026-12-21: Rescued KPI counts tasks completed for +15 XP (late when completed, or rescued earlier) | Builder, Phase 3 plan |
| 2026-12-21: The Upcoming week groups also cover the current week: a next-month date in a week that spans the month end stays in that week, so the timeline is in date order | Builder, Phase 3 build |
| 2026-12-21: The Overview habits card is titled "Habits · last 12 periods", because its cells are days for daily habits and months for monthly habits | Builder, Phase 3 build |
| 2026-12-21: In the History chart, a freeze day with no completions shows a short bar in the freeze colour; a missed day with none shows no bar | Builder, Phase 3 build |
| 2026-12-21: With Gamification off, the weekly summary card is hidden when last week had no completed tasks and no rescued ones | Builder, Phase 3 build |
| 2026-12-21: Projects also reorder with Move up / Move down in their context menu, for keyboard and VoiceOver use; General stays first | Builder, Phase 3 plan |
| 2026-12-21: The app forces the light appearance (`NSRequiresAquaSystemAppearance`) until the dark palette exists; in Dark mode, system-styled text was white on the light palette | Builder, Phase 3 build |
| 2026-12-21: Opening Overview widens the content column to 700 points when the detail pane keeps at least 240, so three cards fit in a row; the earlier width returns on the other pages, but a width the user dragged in Overview stays | Builder, Phase 3 build |
| 2026-12-21: A confirmation or the Date… picker acts on the tasks selected when it opened, not on a selection that changed meanwhile; a delete has no undo | Builder, Phase 3 build |
