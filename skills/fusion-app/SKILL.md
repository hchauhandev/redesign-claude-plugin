---
name: fusion-app
description: Build, start, restart, stop and probe a local Fusion2 instance for redesign work without Visual Studio - its own five APIs plus a redesigned and a classic instance (flag off), all on the runner's own ports so the developer's Visual Studio runs on other branches are never touched. Use when the redesign workflow needs the app running, needs a restart after C# or .razor changes, or needs app logs.
argument-hint: setup | sync | refresh-config | build [-All] | start | restart [-All] | stop | status | logs [-Name web|classic|<api>] [-Grep text] | snapshot -Files ... | guard -Files ...
---

# Fusion2 local app runner

Script: `${CLAUDE_SKILL_DIR}/scripts/fusion-app.ps1` (PowerShell 7).
Run it with the PowerShell tool, always passing the Fusion2 checkout as `-Repo`:

```powershell
& "${CLAUDE_SKILL_DIR}/scripts/fusion-app.ps1" status -Repo "<path to the Fusion2 main checkout>"
```

## What it runs

| Key | URL | What |
|---|---|---|
| `web` | https://127.0.0.1:46340 | web app with `UseRedesignedUiLayout = true` (the screen under test) |
| `classic` | https://127.0.0.1:46341 | the same build with the flag forced off (the "before" and regression view) |
| `webapi` | http://localhost:46161 | Fusion2.WebApi built from the worktree |
| `plan`, `project`, `task`, `common` | https://localhost:46366, 46391, 46374, 46377 | the other four APIs, built from the worktree |

- Isolation: the runner builds every service from the worktree and runs it on its own ports, and it never uses another process's port. Visual Studio keeps 17161 and the IIS Express range 443xx (44339 for the web app); another worktree's runner (for example `C:/fx/perf-run`) keeps its own range (451xx). So the developer can run any branch from Visual Studio while the runner works, and neither sees the other's code.
- Every runner process gets `ApplicationSettings__WebApiUrl`, `__PlanApiUrl`, `__ProjectApiUrl`, `__TaskApiUrl` and `__CommonApiUrl` pointing at the runner's APIs, so no request leaves the runner's set.
- Flag states: global off = old design; global on and module off = new common layout with that module's old screens; both on = the module's redesigned screens. The module flag never works alone, because the module screens sit on the shared chrome and controls the global flag brings.
- The flags are switched per process with environment variables (`ApplicationSettings__UseRedesignedUiLayout`, `ApplicationSettings__UseRedesignedPlanningLayout`, ...), which override `appsettings.json`. The list comes from `redesignFlags` in `app.json`: the redesigned instance turns every flag on, the classic instance turns every flag off. A new module flag is added to that list.
- If a runner port is held by any other process, `start` stops with the pid instead of sharing it; free the port or change it in `app.json`.
- BackgroundServices is never started (it runs scheduled jobs such as the plan rollover).
- Both web instances use the worktree's `FusionWebApp` folder as content root, so `.cshtml` and `.css` edits show without a restart; C# and `.razor` edits need `restart`.
- Configuration lives in `<repo>/.claude/redesign/app.json` (worktree path, run folder, config folder, ports); `setup` writes the defaults and moves an older `app.json` onto the runner's own ports.
- Settings: the runner keeps its own copy of the seven `appsettings.json` files in `<runRoot>/config` (default `C:/fx/run/config`), taken from the developer's checkout once at `setup`. Later edits the developer makes for other branches never reach the runner; `refresh-config` re-copies them only when the developer asks.
- Ownership: `setup` and `sync` write `.fusion-redesign-owner` into the worktree (git-excluded). No other session or tool may edit files in that folder.

## Commands

1. `setup` (once per machine, safe to re-run): writes or migrates `app.json`, creates the worktree on the local branch `redesign-runner` tracking `origin/909-ui-redesign` (long paths enabled), takes the runner's settings copy (first time only), applies it to the worktree, and writes the ownership marker.
   The worktree never checks out `909-ui-redesign` itself, so the developer's main checkout can use that branch at the same time.
   An existing worktree that is on `909-ui-redesign` or detached is moved onto `redesign-runner` in place, keeping its commits and uncommitted changes.
   Those copies are local configuration: never stage or commit them.
2. `sync` (before building a drop and before every push): restores the appsettings, refuses if the worktree has uncommitted work or is not on `redesign-runner`, rebases onto `origin/909-ui-redesign`, applies the runner's settings copy (never the developer's current files).
   Push afterwards with `git -C <worktree> push origin HEAD:909-ui-redesign`.
   Run it only with no uncommitted drop changes (commit first, then sync, then push).
3. `build -All` (first run, or after API changes): builds the five APIs and the web app into `<runRoot>/bin/<key>`.
4. `start`: starts the runner's APIs that are not running, then both web instances, and waits until each answers the login page.
5. `restart` (after every drop that touched C# or `.razor`): stops both web instances, rebuilds the web app, starts them again. `restart -All` also rebuilds and restarts the runner's APIs (after `sync` brought API changes).
   The sign-in cookie survives a restart but the server session does not: pick the test district in the District Menu again on each instance before opening district-scoped pages.
   FPU pages that need no district (Spending Plan): open `/` and wait until the home page lists the districts, then `/?DistrictId=0&handler=ChangeDistrict`, wait until the top menu shows the business process, then click it; a direct URL, or the handler before the home page has rendered, lands on the FPU home or `/Error`.
   A build failure prints the first errors and stops; fix them before testing.
6. `status`: one line per service, `listening` / `down` for APIs and the HTTP status for the web instances.
7. `logs -Name web -Grep "Unhandled error"`: server-side exceptions logged by `CustomBaseForComponent.HandleError`; `-Tail N` without `-Grep` shows the end of the log.
8. `stop`: stops every process the script started; a saved pid is stopped only while it still runs a dll from the runner's bin folder.
9. `refresh-config`: re-copies the developer's `appsettings.json` files into the runner's settings copy and applies them. Only when the developer asks.
10. `snapshot -Files a,b,...` (after the self-check) and `guard -Files a,b,...` (right before staging): `guard` fails when a file outside the drop's list changed, or a drop file changed since the snapshot. Either means something outside the loop edited the worktree: stop and ask the developer.

## Rules

- Open the instances in a browser as `https://127.0.0.1:46340` and `https://127.0.0.1:46341` (Claude in Chrome); the in-app Browser pane refuses local HTTPS, and `localhost` cookies would collide with the developer's Visual Studio session.
- A new port is a new site for Claude in Chrome: the first visit may need the developer to allow it, and an error page there means the extension or Chrome needs attention, not the app (check with `status`).
- The HTTPS development certificate must be trusted (`dotnet dev-certs https --check --trust`); trusting it is a one-time step the developer does (`dotnet dev-certs https --trust`), never the agent.

- Never use 17161, 44300-44399 (Visual Studio and IIS Express) or another runner's ports, and never stop a process the runner did not start.
- If `start` reports a web instance unhealthy, read `logs -Name web` and `logs -Name web.err` before retrying; do not loop restarts.
- Signing in to these instances uses the test account in `<repo>/.claude/redesign/test-account.json`; never use or ask for anyone's personal password.
- The developer signs in by hand, once on each instance (46340 and 46341). The agent is not allowed to type credentials (the auto-mode classifier blocks it), so it checks for a session and asks when there is none.
- Each instance needs its own sign-in. An instance with no session shows the login page or an error page; ask the developer to sign in there rather than judging parity from code.
- Never sign out or switch accounts in either instance; the agent cannot sign back in.
