# MCP for AI Agents Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Claude Desktop, Claude Code and other local MCP clients can read the owner's tasks, projects and habits, and change them if the owner allows it. Every agent change is marked, logged and can be undone.

**Architecture:** A small helper, `tasktracker-mcp`, ships inside the app. It speaks MCP over stdio and holds no data. For each `tools/list` or `tools/call` it opens the app's Unix socket, sends one JSON line and reads one JSON line back. The app checks access and token, runs the tool on its own services, and stays the only writer. One request per connection means an app restart or an access change needs no session recovery.

```
Claude Desktop / Claude Code
   │ stdio, MCP (official Swift SDK)
   ▼
tasktracker-mcp   Task Tracker.app/Contents/Helpers/   (not sandboxed, no data)
   │ one JSON line each way, Unix socket, token
   ▼
Task Tracker.app  AgentListener → AgentToolbox → TaskService / HabitService / StatsService → SwiftData → iCloud
                                       └→ AgentActivity (local store only)
```

**Tech Stack:** Swift 6, SwiftUI, SwiftData, Swift Testing, XcodeGen. New package, helper target only: `modelcontextprotocol/swift-sdk` from `1.0.0`.

**Spec:** `docs/superpowers/specs/2026-12-21-task-tracker-design.md` — sections 6.2, 9.4 and 9.7 (agent marks), 17, 18 (AgentActivity), 19, 20.

**Starts from:** `main` at `3405f14` with Phase 3 merged (192 core tests pass). This plan was revised on 2026-12-22 against that code.

## Global Constraints

The Global Constraints of the Phase 1 and Phase 2 plans still bind. In addition:

- **Access** (spec 17.1): `off` (default), `readOnly`, `readWrite`. With `off`, the socket does not exist.
- **Local only:** no network port. The socket has mode `0600`, and the app rejects a peer whose user id is not its own (`getpeereid`).
- **Agents can never** delete tasks, projects or habits, edit or remove existing note entries, change settings, or see archived items.
- **Agent completions earn the same XP** as the owner's and are marked "via <client>".
- **Every successful agent write** creates one `AgentActivity` row. A failed write changes nothing and logs nothing.
- **AgentActivity and the client list are local** (`cloudKitDatabase: .none`), never synced. Activity is kept 90 days.
- **Synced model changes are additive only:** new fields are optional.
- **stdout of the helper carries MCP messages only.** Diagnostics go to stderr, and never include tokens or task content.
- **Prune, then delete.** Reading a deleted SwiftData object crashes a view. Any delete that does not start in the view itself (Undo) first goes through `AppModel.removeFromViews` (Task 5).
- **The owner's real data is never test data.** Every run of the app or helper in this plan uses a test copy: build with `PRODUCT_BUNDLE_IDENTIFIER=com.personal.tasktracker.mcptest` into its own derived data folder. It has its own container and socket. Quit only the process you started.
- Tool names, exactly: `list_projects`, `get_project`, `list_tasks`, `get_task`, `search`, `list_habits`, `get_overview`, `get_stats`, `create_task`, `update_task`, `complete_task`, `uncomplete_task`, `add_follow_up`, `create_project`, `update_project_notes`, `check_in_habit`.

## Verified before planning (2026-12-21)

A throwaway test on this Mac: a sandboxed, ad-hoc signed program can create a Unix socket in its container, and a program outside the sandbox can connect to it and exchange data. The path is 73 bytes for this app (the limit is 104). **Not verified:** whether macOS shows its "would like to access data from other apps" prompt when the client is Terminal or Claude Desktop. Task 6 checks it.

On 2026-12-22: SDK `1.0.0` is the newest release. It needs Swift 6.2.3 (this Mac has 6.4.4) and macOS 15, and has `StdioTransport` and `Server.waitUntilFinished()`.

## Reuse from Phase 3

- `bulkComplete([task], by:includeOpenChildren:)` returns the ids it completed and their XP. `complete_task` uses it; the ids are its undo data.
- `applySchedule` holds the rescue rule, and `relocate` moves a task with its descendants. `updateTask` and `setParent` use them; neither saves by itself.
- `StatsService.overviewNow()` and `report(_:offset:)` give `get_overview` and `get_stats`.
- `CheckOffBox` plays its effect only after a click in that box, so agent completions are already quiet.

## Builder calls in this plan (add each to spec §22 in Task 1)

1. **Tokens are stored as SHA-256 hashes** in the local store, not in the Keychain (changes spec 17.3). The app only compares tokens, so it never needs the original. This is safer, and it avoids a Keychain prompt after every locally signed rebuild. The token shows once; "New token" replaces a lost one.
2. **The helper is the MCP server; the app answers single requests.** The SDK and its dependencies stay out of the app.
3. **Completing a task with open subtasks** needs `include_subtasks: true`. Without it the tool returns an error with the number of open subtasks (the app asks the owner the same question).
4. **Undo is refused when the item changed after the agent's action.** Undo must not overwrite the owner's later work. The message says what changed.
5. **New optional synced fields:** `TaskItem.createdByRaw`, `Project.createdByRaw`, `Project.notesUpdatedByRaw`, so the marks also show on other Macs. Empty means the owner.
6. **The tool list follows the access mode** when the client starts. After a mode change the client must be restarted to see new tools; a call is always checked against the current mode.
7. **MCP is built before the Mac extras phase.** It does not need the menu bar item: the app keeps running when its window is closed. After Quit, the next agent call starts it hidden.
8. **Agent completions can level up and earn badges**, shown like the owner's. They have no sound, no burst and no 1 s hold: the row moves at once.
9. **One running copy.** The helper talks to a running app with its bundle id, wherever that app is, and starts its own app only when none runs. A listener never replaces the socket of a live copy. Two copies would write one store.
10. **The app gets an install step** (`scripts/install.sh`): a Release build in `/Applications`. The helper path in a client's setup then stays the same after each rebuild.

## Review Focus

1. **App closed, or access Off, when a tool is called:** the agent gets a clear sentence within 6 s, never a hang or a broken connection. → tests in Task 4, on-screen check in Task 6.
2. **The owner edits a task after the agent did, then presses Undo:** refused, nothing changes. → test in Task 3.
3. **Bad input from a model:** unknown id, misspelled tool, wrong type, "2027-02-30", an empty title, a parent that is its own descendant → an error naming the argument, no change, no crash. → tests in Tasks 2 and 3.
4. **Large store:** `list_tasks` on thousands of tasks stays under the 1 MiB reply limit and says the result is cut. → test in Task 2.
5. **Token revoked while the client runs:** the next call fails; other clients keep working. → test in Task 4.
6. **Undo of a created task or project that is open on screen:** the pane closes, nothing crashes. → on-screen check in Task 5.
7. **Two copies of the app** (`/Applications` and a development build): the second shows a message and leaves the socket alone. → test in Task 4.

## File map

| Path | Responsibility |
|---|---|
| `Packages/TrackerCore/Sources/TrackerAgent/` (new target, depends on TrackerCore) | JSON values, tool catalogue, handlers, activity, clients, socket listener and client |
| `Packages/TrackerCore/Tests/TrackerAgentTests/` | Tests for the above |
| `Helper/Sources/` | stdio MCP server; starts the app |
| `scripts/install.sh`, `scripts/mcp-smoke.py` | Install to `/Applications`; end-to-end check of the helper |
| `App/Sources/Agents/` | Hosting the listener, AI Agents settings |

---

### Task 1: Local store, clients and author marks

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerAgent/{JSONValue,AgentModels,AgentLocalStore,AgentClients}.swift`
- Modify: `Packages/TrackerCore/Package.swift`, `.../TrackerCore/Model/{TaskItem,Project}.swift`, `.../TrackerCore/Services/TaskService.swift`, the spec
- Test: `Packages/TrackerCore/Tests/TrackerAgentTests/AgentClientsTests.swift`, `.../TrackerCoreTests/ModelTests.swift`

**Interfaces:**
- Produces:
  - Library product and target `TrackerAgent`; test target `TrackerAgentTests`.
  - `public enum JSONValue: Codable, Equatable, Sendable { null, bool(Bool), int(Int), double(Double), string(String), array([JSONValue]), object([String: JSONValue]) }`
  - `public enum AgentAccess: String, CaseIterable, Sendable { case off, readOnly, readWrite }`
  - `@Model AgentClient` (id, name, tokenHash, createdAt, lastUsedAt?) and `@Model AgentActivity` (id, at, clientName, tool, targetID?, summary, undoPayload: Data?, undoneAt?).
  - `AgentLocalStore.makeContainer(inMemory: Bool) throws -> ModelContainer` — its own container and file `AgentLocal.store`. The synced store's configuration and file do not change.
  - `@MainActor AgentClients(context:clock:)`: `add(name:) throws -> (client: AgentClient, token: String)`, `renewToken(_:) throws -> String`, `revoke(_:) throws` (deletes the client), `all() throws -> [AgentClient]`, `authenticate(token: String) throws -> AgentClient?` (updates `lastUsedAt`).
  - Token: 32 random bytes from `SystemRandomNumberGenerator`, base64url, prefix `tt_`. Names are trimmed, 1–40 characters, unique ignoring case; else `AgentClientError.invalidName` or `.duplicateName`.
  - `TaskService.createTask(…, author:)` also sets `createdByRaw` (nil for the owner); `createProject(…, author: Author = .owner)`; `updateProjectNotes(_:notes:author: Author = .owner)`.

- [ ] **Step 1: Write the failing tests:** `tokenAuthenticates`; `tokenIsNotStored` (no stored string contains the token); `renewInvalidatesOldToken`; `revokedTokenFails`; `duplicateNameRejected` ("Claude" and " claude "); `agentCreateIsMarked` (`createdByRaw == "agent:Claude"`; nil for the owner); `ownerNotesEditClearsAgentMark`; `jsonValueRoundTrip` (nested object; `3` decodes as int, `3.5` as double, `true` as bool).
- [ ] **Step 2: Run** `swift test`. Expected: FAIL to build (no `TrackerAgent`).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Check the migration:** copy the store files from `~/Library/Containers/com.personal.tasktracker/Data/Library/Application Support/` to the scratchpad, open the copy with the new schema, and compare task and project counts before and after. Never open the original in a test.
- [ ] **Step 6: Update the spec:** the ten builder calls in §22; §17.2, §17.3, §18 and §19 to match.
- [ ] **Step 7: Commit** `"Add agent local store, clients and author marks"`.

---

### Task 2: Read tools

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerAgent/{AgentToolCatalogue,AgentToolbox,AgentReadTools,WhenText}.swift`, `.../TrackerCore/Services/TaskService+Search.swift`
- Test: `Packages/TrackerCore/Tests/TrackerAgentTests/ReadToolsTests.swift`

**Interfaces:**
- Produces:
  - `public struct AgentTool: Codable, Sendable { name, description: String; inputSchema: JSONValue; isWrite: Bool }`; `AgentToolCatalogue.all: [AgentTool]` and `tools(for: AgentAccess) -> [AgentTool]`. Every schema has `"additionalProperties": false`.
  - `public struct AgentError: Error, Codable, Equatable { code: Code; message: String }`, codes `access_off, read_only, unknown_token, unknown_tool, invalid_arguments, not_found, conflict, app_unavailable, internal`.
  - `@MainActor public final class AgentToolbox`, `init(tasks:habits:game:stats:localContext:clock:calendar:)`, `func call(tool: String, arguments: [String: JSONValue], client: String, access: AgentAccess) throws(AgentError) -> JSONValue`. Unknown argument names are `invalid_arguments`, naming the argument.
  - `TaskService.search(_ text: String) throws -> SearchResults { tasks: [TaskItem]; projects: [Project] }` — ignores case and accents; matches titles, note entries, project names and project notes; archived items excluded. The Mac extras phase reuses it for ⌘F.
  - `WhenText.parse(_:today:calendar:) -> Schedule?` and `WhenText.format(_: Schedule) -> String?`. Grammar: `today`, `tomorrow`, `this_week`, `next_week`, `this_month`, `next_month`, `someday`, `YYYY-MM-DD`, `week:YYYY-MM-DD` (any day in it), `month:YYYY-MM`. Impossible dates return nil. `format` always returns the absolute form; `.none` gives nil.

Results (ids are UUID strings; days are `YYYY-MM-DD`; times are ISO 8601 with offset; empty optional fields are left out):

| Tool | Arguments | Result |
|---|---|---|
| `list_projects` | `include_completed` = false | `projects`: id, name, is_default, open, late, done, deadline, completed_at |
| `get_project` | `project_id` | the above + notes, notes_updated_at, `sections` (name → task summaries), `recently_completed` (10) |
| `list_tasks` | `view` (`today`, `this_week`, `this_month`, `upcoming`, `someday`, `late`), `project_id`, `text`, `include_completed` = false, `limit` = 100 (1–500) | `tasks`, `total`, `truncated` |
| `get_task` | `task_id` | task summary + `notes` (newest first: id, text, created_at, author) + `subtasks` (nested) |
| `search` | `text`, `limit` = 50 (1–200) | `tasks`, `projects`, `truncated` |
| `list_habits` | — | `habits`: id, name, period, count, target, filled, paused, percent_hit, best_run |
| `get_overview` | — | `today`, `this_week`, `this_month` (open tasks, done count), `late_by_project`, `habits` |
| `get_stats` | `period` (`week`, `month`, `year`), `offset` = 0 (≤ 0) | `current` and `previous` (first, last, done, planned, xp, goal_days_met, goal_days_elapsed, freezes_used, rescued, rings_filled); `bars` of the current period (first, last, count, status); `total_xp`, `level`, `streak_days` |

Task summary: id, title, project_id, project, parent_id, when, late, days_late, completed_at, completed_by, created_by, open_subtasks, note_count.

A completed task never matches a `view`; with `view` set, `include_completed` is `invalid_arguments`. Each note text over 20,000 characters is cut with `"text_truncated": true`. If a reply would pass 900 KB, items (tasks, or the oldest note entries in `get_task`) are dropped from the end and `truncated` is true.

- [ ] **Step 1: Write the failing tests:** one per tool on a small fixture, checking the exact keys above; plus `lateViewListsLateOnly`, `archivedNeverAppears` (every read tool), `searchIgnoresCaseAndAccents` ("café" finds "CAFE"), `whenTextRoundTrip` for each grammar form, `whenTextRejectsImpossibleDate` ("2027-02-30"), `unknownArgumentIsNamed`, `wrongTypeIsNamed`, `badUUIDIsInvalidArguments`, `missingIDIsNotFound`, `largeListIsCut` (3,000 tasks with 3,000-character titles, limit 500: reply under 900 KB, fewer than 500 tasks, `total` 3,000, `truncated` true), `offRejectsAll`, `readOnlyCatalogueHasNoWrites`.
- [ ] **Step 2: Run** `swift test --filter ReadToolsTests`. Expected: FAIL.
- [ ] **Step 3: Implement.** Descriptions are for a model: say what the tool returns, when to use it, and the `when` grammar.
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Commit** `"Add agent read tools and search"`.

---

### Task 3: Write tools, activity log and undo

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerAgent/{AgentWriteTools,AgentActivityLog,AgentUndo}.swift`
- Modify: `.../TrackerCore/Services/{TaskService,HabitService}.swift`
- Test: `Packages/TrackerCore/Tests/TrackerAgentTests/{WriteToolsTests,UndoTests}.swift`

**Interfaces:**
- Produces:
  - `TaskService.setParent(_ t: TaskItem, _ parent: TaskItem?) throws` — takes the parent's project for the task and its descendants; a closed parent, itself or its own descendant → `.invalidParent`; nil makes it top level (`.none` becomes Someday).
  - `TaskService.updateTask(_:title:schedule:project:parent:)` — optional changes in **one commit**, with the rescue rule of `reschedule`.
  - `TaskService.restore(_ t: TaskItem, _ s: TaskSnapshot) throws`, `TaskSnapshot: Codable, Equatable` (title, schedule, project id, parent id, rescued, completedAt, completedByRaw, earnedXP), `TaskService.snapshot(_:) -> TaskSnapshot`, `TaskService.deleteNote(_:) throws`, `HabitService.removeCheckIn(_:on: Day) throws`. The last four are for undo only.
  - `@MainActor AgentActivityLog(context:clock:calendar:)`: `recent(limit: Int = 200) throws -> [AgentActivity]`, `prune() throws` (older than 90 days).
  - `@MainActor AgentUndo.undo(_ a: AgentActivity) throws` — throws `AgentUndoError.changedSince(String)`, `.gone` or `.alreadyUndone`; on success sets `undoneAt`.

| Tool | Arguments | Undo |
|---|---|---|
| `create_task` | `title`, `when`, `project_id`, `parent_id`, `note` | delete it, if it is unchanged, open, has no subtasks and only its first note |
| `update_task` | `task_id`, and at least one of `title`, `when`, `project_id`, `parent_id` (null = top level) | restore the snapshot |
| `complete_task` | `task_id`, `include_subtasks` = false | reopen exactly the tasks this call completed |
| `uncomplete_task` | `task_id` | restore completion time, author and XP |
| `add_follow_up` | `task_id`, `text` | delete the entry, if its text is unchanged |
| `create_project` | `name`, `notes`, `deadline` | delete it, if it has no tasks and is unchanged |
| `update_project_notes` | `project_id`, `notes` (replaces all) | restore the earlier text, mark and time |
| `check_in_habit` | `habit_id` | remove one check-in from that day |

Every write returns the changed item in its read-tool form; `complete_task` adds `xp_earned`. Rules: `project_id` together with a `parent_id` in another project is `invalid_arguments`. Completing a completed task, un-completing an open one, and checking in a paused habit are `conflict`. A completed task cannot be updated (`conflict`), but can get a follow-up. Adding to a completed project is `conflict`. Titles are trimmed, 1–500 characters; notes up to 100,000. A project from an agent uses icon `folder` and the first palette colour.

Order for a write: validate, take the undo snapshot, save the change, then save the activity row. If the activity row fails to save, revert the change with the same undo data and return `internal`.

- [ ] **Step 1: Write the failing tests**
  - Per tool: success with marks (`completedByRaw`, `createdByRaw`, note author) and one activity row with a readable summary ("Completed “Order tiles” (+15 XP)").
  - `agentBulkCompleteMarksEveryTask`: with `include_subtasks`, the parent and each subtask carry the client's name.
  - `readOnlyRejectsEveryWrite` over the whole catalogue: `read_only`, no change, no row.
  - `openSubtasksNeedFlag`: error contains "2 open subtasks"; with the flag, all three are completed.
  - `agentXPEqualsOwnerXP`: 10, 5 and 15.
  - `updateIsAtomic`: a valid title with an unknown `project_id` → title unchanged.
  - `parentCycleRejected`; `emptyTitleRejected`; `archivedTargetIsNotFound`.
  - Undo: each tool returns the store to its earlier snapshot, XP included; `undoRefusedAfterOwnerEdit`; `undoTwiceFails`; `undoCompleteKeepsEarlierSubtasks` (a subtask the owner completed before stays completed); `undoCheckInNextDay` removes from the original day.
  - `pruneKeeps90Days`: 89 days old stays, 91 days old goes.
- [ ] **Step 2: Run** `swift test --filter "WriteToolsTests|UndoTests"`. Expected: FAIL.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** `swift test`. Expected: all pass.
- [ ] **Step 5: Commit** `"Add agent write tools with activity log and undo"`.

---

### Task 4: Socket between helper and app

**Files:**
- Create: `Packages/TrackerCore/Sources/TrackerAgent/{AgentWire,AgentListener,AgentConnection}.swift`
- Test: `Packages/TrackerCore/Tests/TrackerAgentTests/SocketTests.swift`

**Interfaces:**
- Produces:
  - `AgentRequest: Codable { v: Int; token: String; op: Op (list | call); tool: String?; arguments: [String: JSONValue]? }`; `AgentReply: Codable { tools: [AgentTool]?; result: JSONValue?; error: AgentError? }`; `AgentWire.version = 1`. Another version → `internal`, "Update the helper path in your AI client".
  - `AgentWire.socketPath(home: String, bundleID: String) -> String` = `<home>/Library/Containers/<bundleID>/Data/agent.sock`.
  - `public final class AgentListener: Sendable`, `init(path:requestTimeout: Duration = .seconds(10), handler: @escaping @Sendable (AgentRequest) async -> AgentReply)`, `start() throws`, `stop()`. If a listener answers on the path, `start()` throws `.anotherCopyRunning` and leaves the file; otherwise it removes a stale socket file. It sets mode 0600, checks `getpeereid`, limits a request to 1 MiB and `requestTimeout`, handles up to 8 connections at once, and ignores SIGPIPE on its sockets. `stop()` closes connections and removes the file.
  - `AgentConnection.send(_: AgentRequest, path: String, timeout: Duration) async throws(AgentError) -> AgentReply` — connection refused or no file → `app_unavailable`.
  - `@MainActor AgentGate(access: () -> AgentAccess, clients:, toolbox:)` with `handle(_:) -> AgentReply`: checks access, then token, then runs `list` or `call`.

- [ ] **Step 1: Write the failing tests** (short temp path, in-memory stores, `requestTimeout` 0.3 s so the suite stays fast): `listAndCallRoundTrip`; `socketModeIs0600`; `unknownTokenRejected`; `revokedTokenFailsOthersWork`; `offReportsAccessOff`; `modeChangeAppliesToNextCall`; `oversizeRequestRejected` (then a normal call works); `silentClientTimesOut` without blocking another call; `twentyParallelCalls` (all correct); `staleSocketFileReplaced`; `liveSocketIsNotReplaced`; `stopRemovesFile` (then `send` gives `app_unavailable`); `garbageLineGetsError`.
- [ ] **Step 2: Run** `swift test --filter SocketTests`. Expected: FAIL.
- [ ] **Step 3: Implement** with POSIX sockets. Accept, read and write off the main actor; only `AgentGate` runs on it.
- [ ] **Step 4: Run** `swift test`. Expected: all pass, three runs in a row.
- [ ] **Step 5: Commit** `"Add local socket between the app and the MCP helper"`.

---

### Task 5: Host in the app and AI Agents settings

**Files:**
- Create: `App/Sources/Agents/{AgentHost,AgentSettingsView,AgentSetupSheet}.swift`
- Modify: `App/Sources/{TaskTrackerApp,AppModel}.swift`, `App/Sources/Settings/SettingsView.swift`, `App/Sources/Detail/TaskDetailView.swift`, `App/Sources/Lists/ProjectView.swift`, `project.yml`

**Interfaces:**
- Consumes: Tasks 1–4.
- Produces:
  - `@Observable @MainActor AgentHost`: `access` (UserDefaults `agentAccess`, default `off`), starts and stops the listener with it, prunes the log at launch. A successful write bumps `model.revision` and evaluates badges through one new `AppModel.agentDidWrite()`; reads do not. No check-off sound for agent writes.
  - `AppModel.removeFromViews(_ ids: Set<UUID>)`: calls handlers that the lists, the project page, Overview, the detail pane and `RootView` register while they are on screen. They run their existing `prune` at once, in the same turn; `RootView` also clears the selection and leaves the page of a removed project. Undo of `create_task` and `create_project` calls it before the delete.
  - `.anotherCopyRunning` shows in the AI Agents tab: "Another copy of Task Tracker is running. Quit it, then turn access on again." Access goes back to off.
  - If the local store cannot open, the app still works; the AI Agents tab shows the error and access stays off.
  - Settings becomes a `TabView`: **General** (today's content, 420 wide) and **AI Agents** (560 wide, the activity list scrolls):
    - Access picker (Off / Read-only / Read & modify) with one line on each, and "Restart your AI client after you change this."
    - Clients: name, last used, "New token…", "Revoke…" (confirm). "Add client…" asks for a name, then opens the setup sheet.
    - Activity: newest first — time, client, summary, **Undo** (disabled with "undone" after use; a refusal shows its reason).
  - Setup sheet, shown once per token, with Copy buttons: a Claude Code command (`claude mcp add --scope user task-tracker --env TASKTRACKER_TOKEN=<token> -- "<helper path>"`) and a Claude Desktop JSON block. It says the token shows only once. If the app is not in `/Applications`, it warns: "Move Task Tracker to Applications first. The helper path changes if the app moves."
  - Marks: "via <client>" under the title in task detail when `createdByRaw` is set, and beside "edited" on the project notes card.

- [ ] **Step 1: Implement.**
- [ ] **Step 2: Run** `swift test`, then build: `xcodegen generate && xcodebuild -scheme TaskTracker -derivedDataPath build/DerivedData build`. Expected: pass; BUILD SUCCEEDED, no `App/` warnings.
- [ ] **Step 3: Check on screen, in the test copy:** Off → no `agent.sock`; Read-only → it exists; Off again → gone. Add and revoke a client. General still works. Create a task and a project through the socket, open each in the window, then Undo it: the pane closes and nothing crashes.
- [ ] **Step 4: Commit** `"Host agent access in the app with AI Agents settings"`.

---

### Task 6: The `tasktracker-mcp` helper

**Files:**
- Create: `Helper/Sources/main.swift`, `Helper/Sources/AppLauncher.swift`, `scripts/mcp-smoke.py`, `scripts/install.sh`
- Modify: `project.yml`, `docs/README.md`

**Interfaces:**
- Consumes: `AgentConnection`, `AgentToolCatalogue`; from the SDK at 1.0.0: `Server(name:version:)`, `withMethodHandler`, `StdioTransport`, `waitUntilFinished()`.
- Produces:
  - Command-line target `tasktracker-mcp`, depending on `TrackerAgent` and `MCP`, embedded and signed at `Contents/Helpers/tasktracker-mcp`, without the sandbox entitlement.
  - It reads `TASKTRACKER_TOKEN`. The bundle id and app path come from the enclosing `.app`.
  - `tools/list`: asks the app. If that fails, it returns the read-only catalogue, so the client still has tools that explain the problem.
  - `tools/call`: forwards the call. The result is JSON text. An `AgentError` becomes a tool result with `isError: true` and its message, not a protocol error.
  - Annotations: `readOnlyHint` from `isWrite`; `destructiveHint: false` except `update_project_notes`; `openWorldHint: false`.
  - App not running (`NSRunningApplication` finds none with the bundle id): `/usr/bin/open -g -j <app path>`, then retry every 200 ms for up to 5 s. App running but no socket: retry for 1 s, then answer access off.
  - Messages: "AI access is off. The owner can turn it on in Task Tracker → Settings → AI Agents." · "Task Tracker did not start. Open it and try again." · "This client's token is not valid. Add the client again in Task Tracker → Settings → AI Agents." · for `EPERM`/`EACCES`: "macOS blocked access to Task Tracker. Allow it in System Settings → Privacy & Security."

- [ ] **Step 1: Implement** the target, launcher and server.
- [ ] **Step 2: Build.** Expected: BUILD SUCCEEDED. `codesign -d --entitlements - <helper>` shows no sandbox; `otool -L` of the app binary shows no MCP or NIO library.
- [ ] **Step 3: Write and run `scripts/mcp-smoke.py`** (standard library only; helper path as argument, token from the environment): `initialize`, `tools/list`, `list_projects`, one unknown tool; checks that every stdout line is JSON. With `--write` it also creates a task named "MCP smoke test" and completes it. Expected: `OK`.
  Run it only against the test copy.
- [ ] **Step 4: Run the failure cases:** app closed → starts hidden, answers within 6 s; Off → the access message; bad token → the token message.
- [ ] **Step 5: Try real clients:** add the helper to Claude Code from Terminal, and to Claude Desktop. Note any macOS prompt. If it appears, add its text and the right answer to the setup sheet and README. Use the test copy, and remove its entry from both clients afterwards. Ask the owner before changing their Claude configuration.
- [ ] **Step 6: Check Undo end to end:** in the test copy, undo the smoke-test entries from the Activity list; the task and its XP are gone.
- [ ] **Step 7: Write `scripts/install.sh`:** Release build into its own derived data folder, then copy to `/Applications/TaskTracker.app`. It stops with a message while Task Tracker runs, and never touches the container. Check it with a target folder argument in the scratchpad. Installing to `/Applications` needs the owner's yes.
- [ ] **Step 8: Update `docs/README.md`:** install and open the app, connect a client, access modes, undo.
- [ ] **Step 9: Commit** `"Add tasktracker-mcp helper and install script"`.

---

## Done when

- `swift test` passes in `Packages/TrackerCore`; the app and helper build with no warnings from `App/` or `Helper/`.
- With access Off, no socket exists and a client gets the "AI access is off" message.
- In Read-only, Claude can answer "What is late, and in which project?" and cannot change anything.
- In Read & modify, Claude can add a task with a date and a note, complete it with the right XP, and add a follow-up. The app shows each change at once, marked "via <client>".
- Undo reverses each of the eight write tools, and refuses when the item has changed since.
- A revoked client stops working at once.
- Spec §17, §18, §19 and §22 match this plan.
