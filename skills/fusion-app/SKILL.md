---
name: fusion-app
description: Build, start, restart, stop and probe a local Fusion2 instance for redesign work without Visual Studio - a redesigned instance and a classic instance (flag off) side by side on the same APIs. Use when the redesign workflow needs the app running, needs a restart after C# or .razor changes, or needs app logs.
argument-hint: setup | sync | build [-All] | start | restart | stop | status | logs [-Name web|classic|<api>] [-Grep text]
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
| `web` | https://127.0.0.1:44340 | web app with `UseRedesignedUiLayout = true` (the screen under test) |
| `classic` | https://127.0.0.1:44341 | the same build with the flag forced off (the "before" and regression view) |
| `webapi`, `plan`, `project`, `task`, `common` | the ports in `FusionWebApp/appsettings.json` | the five APIs the web app calls |

- The flag is switched per process with the environment variable `ApplicationSettings__UseRedesignedUiLayout`, which overrides `appsettings.json`.
- An API already listening on its port (for example started by Visual Studio) is reused, never restarted.
- Both web instances use the worktree's `FusionWebApp` folder as content root, so `.cshtml` and `.css` edits show without a restart; C# and `.razor` edits need `restart`.
- Configuration lives in `<repo>/.claude/redesign/app.json` (worktree path, run folder, ports); `setup` writes the defaults.

## Commands

1. `setup` (once per machine, safe to re-run): writes `app.json`, creates the worktree on the local branch `redesign-runner` tracking `origin/909-ui-redesign` (long paths enabled), and copies the developer's local `appsettings.json` files into it.
   The worktree never checks out `909-ui-redesign` itself, so the developer's main checkout can use that branch at the same time.
   An existing worktree that is on `909-ui-redesign` or detached is moved onto `redesign-runner` in place, keeping its commits and uncommitted changes.
   Those copies are local configuration: never stage or commit them.
2. `sync` (before building a drop and before every push): restores the copied appsettings, refuses if the worktree has uncommitted work or is not on `redesign-runner`, rebases onto `origin/909-ui-redesign`, re-copies the local appsettings.
   Push afterwards with `git -C <worktree> push origin HEAD:909-ui-redesign`.
   Run it only with no uncommitted drop changes (commit first, then sync, then push).
3. `build -All` (first run, or after API changes): builds the five APIs and the web app into `<runRoot>/bin/<key>`.
4. `start`: starts missing APIs, then both web instances, and waits until each answers the login page.
5. `restart` (after every drop that touched C# or `.razor`): stops both web instances, rebuilds the web app, starts them again.
   The sign-in cookie survives a restart but the server session does not: pick the test district in the District Menu again on each instance before opening district-scoped pages.
   A build failure prints the first errors and stops; fix them before testing.
6. `status`: one line per service, `listening` / `down` for APIs and the HTTP status for the web instances.
7. `logs -Name web -Grep "Unhandled error"`: server-side exceptions logged by `CustomBaseForComponent.HandleError`; `-Tail N` without `-Grep` shows the end of the log.
8. `stop`: stops every process the script started (it never touches processes it did not start).

## Rules

- Open the instances in a browser as `https://127.0.0.1:44340` and `https://127.0.0.1:44341` (Claude in Chrome); the in-app Browser pane refuses local HTTPS, and `localhost` cookies would collide with the developer's Visual Studio session.
- The HTTPS development certificate must be trusted (`dotnet dev-certs https --check --trust`); trusting it is a one-time step the developer does (`dotnet dev-certs https --trust`), never the agent.

- Never start a web instance on 44339; that port belongs to the developer's Visual Studio session.
- If `start` reports a web instance unhealthy, read `logs -Name web` and `logs -Name web.err` before retrying; do not loop restarts.
- Signing in to these instances uses the test account in `<repo>/.claude/redesign/test-account.json`; never use or ask for anyone's personal password.
- The developer signs in by hand, once on each instance (44340 and 44341). The agent is not allowed to type credentials (the auto-mode classifier blocks it), so it checks for a session and asks when there is none.
- Each instance needs its own sign-in. An instance with no session shows the login page or an error page; ask the developer to sign in there rather than judging parity from code.
- Never sign out or switch accounts in either instance; the agent cannot sign back in.
