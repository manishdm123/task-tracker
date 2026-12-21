# Task Tracker — Project Docs

A personal macOS productivity app (iPhone later): tasks, projects, habits, gamification, iCloud sync, and an MCP server for AI agents.

## Start here

| Document | What it holds |
|---|---|
| [Design spec](superpowers/specs/2026-12-21-task-tracker-design.md) | All functionality, rules, data model, MCP design, visual design, and the decision log. The source of truth. |
| [Phase 1 plan](superpowers/plans/2026-12-21-phase1-core-tasks-projects.md) | Core, tasks, projects, views, New Task panel, note log. Its Roadmap lists phases 2–5. |
| [Phase 2 plan](superpowers/plans/2026-12-21-phase2-habits-gamification.md) | Habits, XP, levels, streaks, badges, check-off effect. |
| [Phase 3 plan](superpowers/plans/2026-12-21-phase3-overview-timeline-multiselect.md) | Overview, Upcoming timeline, multi-select, drag, weekly summary. |
| [MCP plan](superpowers/plans/2026-12-21-mcp-agents.md) | AI agent access through MCP. Built after phase 3. |
| [Mockups](design/mockups/) | HTML mockups. Open them in a browser. |

## Mockups

| File | Use it for |
|---|---|
| `design/mockups/v3-projects-overview.html` | **Final reference.** Project page, task detail (newest-first notes), Overview, check-off effect, multi-select bar, sidebar. |
| `design/mockups/v2-new-task-panel.html` | The New Task panel and When picker (screen 1). Its "Summary" screen is superseded by Overview in v3. |
| `design/mockups/v1-visual-styles.html` | The three styles considered. The owner chose **B. Soft cards**. |

## Status

- 2026-12-21: Phases 1 and 2 are built and on `main`. Phase 3 and MCP are planned. Next: build phase 3, then MCP, then the Mac extras.

## Build and run the macOS app

1. Install XcodeGen: `brew install xcodegen`.
2. Generate the project: `xcodegen generate`. The `.xcodeproj` is not committed.
3. Build: `xcodebuild -project TaskTracker.xcodeproj -scheme TaskTracker -destination 'platform=macOS' -derivedDataPath build/DerivedData build`.

The app signs ad hoc by default (`CODE_SIGN_IDENTITY: "-"`, no team). It stores data locally and does not sync.

## iCloud sync setup

CloudKit needs a signing team and a provisioning profile. Do these steps in `project.yml`:

1. Set `DEVELOPMENT_TEAM` to your team ID, and set `CODE_SIGN_IDENTITY` to `Apple Development`.
2. Change `CODE_SIGN_ENTITLEMENTS` to `App/TaskTracker-iCloud.entitlements`.
3. Set `TRACKER_CLOUDKIT_CONTAINER: iCloud.com.personal.tasktracker`.
4. Run `xcodegen generate`, then build again.

If the container value is empty, the app opens a local-only store.
