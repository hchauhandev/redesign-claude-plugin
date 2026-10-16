# fusion-redesign

A Claude Code plugin that redesigns a Fusion2 module from the FUSION Figma file with minimal manual work.
It plans the module in small drops, builds each drop behind two flags (the global `UseRedesignedUiLayout` for the shared layout and `UseRedesigned<Module>Layout` for the module's screens; global off = old design, global on with the module off = new layout with the module's old screens, both on = redesigned module), has an independent tester agent check it against Figma and the classic screen, and commits and pushes each drop to `909-ui-redesign` once it passes.
You review the finished module at the end.

## What is inside

| Piece | Type | Purpose |
|---|---|---|
| `redesign-module` | skill | The orchestrator: plan, then implement, test, rework, commit and push every drop |
| `redesign-test` | skill | The tester's procedure: code guards, runtime health, functional parity, visual match, verdict |
| `redesign-tester` | agent | Runs `redesign-test` in a fresh context; read-only, never changes code or data |
| `fusion-app` | skill + script | Runs Fusion2 without Visual Studio, apart from your own runs: its own five APIs (46161, 46366, 46391, 46374, 46377) plus a redesigned instance (46340) and a classic instance (46341) |
| `figma-capture` | skill | Captures the module's Figma frames once through Claude in Chrome into a local cache |
| `references/design-rules.md` | reference | What a redesigned screen must look like; used when Figma has no frame |
| `references/implementation-patterns.md` | reference | How V2 code is written in Fusion2 |
| `references/plan-format.md` | reference | The plan file the loop and the tester share |

## Access

This repository is private: <https://github.com/harsh-909/fusion-redesign>.
Ask Harsh to add your GitHub account as a collaborator (read access is enough), then accept the invitation from your GitHub notifications or email.
The link alone does not grant access.

## Prerequisites

- Claude Code (CLI, desktop app or IDE extension).
- Git credentials for GitHub stored on your machine; the simplest way is the GitHub CLI:
  ```
  gh auth login
  gh auth setup-git
  ```
  Claude Code uses these stored credentials to fetch a private plugin; a `GITHUB_TOKEN` variable alone is not enough.
- .NET 10 SDK and PowerShell 7 (`pwsh`).
- A trusted HTTPS development certificate: `dotnet dev-certs https --trust`.
- Chrome with the Claude in Chrome extension, signed in to Figma with view access to the FUSION file.
- A working Fusion2 checkout with your local `appsettings.json` files (the ones you run Visual Studio with).

## Install

In Claude Code:

```
/plugin marketplace add harsh-909/fusion-redesign
/plugin install fusion-redesign@fusion-redesign-tools
```

Or from a terminal:

```
claude plugin marketplace add harsh-909/fusion-redesign
claude plugin install fusion-redesign@fusion-redesign-tools --scope user
```

Restart Claude Code (or run `/reload-plugins`) and check that `/fusion-redesign:redesign-module` appears when you type `/fusion-redesign`.

Updates: `/plugin marketplace update fusion-redesign-tools`, or turn on auto-update for this marketplace under `/plugin` > Marketplaces.

## First run in a Fusion2 checkout

1. Open Claude Code in your Fusion2 checkout.
2. Create `.claude/redesign/test-account.json` from the template below and fill in a test FPU account (a dev-only account, never your personal password).
   Keep it out of git for good:
   ```
   echo .claude/redesign/test-account.json >> .git/info/exclude
   ```
3. Start the app stack (the first build takes several minutes):
   ```
   /fusion-redesign:fusion-app setup
   /fusion-redesign:fusion-app build -All
   /fusion-redesign:fusion-app start
   /fusion-redesign:fusion-app status
   ```
   `setup` creates a worktree at `C:/fx/redesign` on a local branch `redesign-runner` that tracks `origin/909-ui-redesign` (so your main checkout stays free to use `909-ui-redesign`) and copies your local appsettings into it; `status` should show all five APIs `listening` and both web instances answering.
   Paths and ports are in `.claude/redesign/app.json` if you need to change them.
4. Keep a Chrome window open and visible, signed in to Figma.
5. Read the plan before letting the loop run the first time:
   ```
   /fusion-redesign:redesign-module Planning --plan-only
   ```
   Then start (or resume) the loop:
   ```
   /fusion-redesign:redesign-module Planning
   ```
   Progress is in `.claude/redesign/<module>/plan.md` (Status table) and one line per pushed drop in the conversation.
6. Stop the local stack when you are done: `/fusion-redesign:fusion-app stop`.

Only one person should run the loop on a given module at a time, since every drop is pushed to the shared `909-ui-redesign` branch.

```json
{
  "baseUrl": "https://127.0.0.1:46340",
  "loginPath": "/Identity/Account/Login",
  "fpu": { "userName": "", "password": "" },
  "district": { "userName": "", "password": "", "note": "optional district-level user" }
}
```

## How a drop flows

```
implement -> fusion-app restart -> self-check guards -> redesign-tester
   FAIL (defect list) -> rework -> restart -> tester again   (max 3 rounds, then "blocked")
   PASS -> commit -> fetch / rebase -> push -> next drop
```

At the end you get `.claude/redesign/<module>/audit.html`: classic, redesigned and Figma side by side for every screen, plus deviations, skipped screens and commits.
Send feedback in plain words; it becomes new drops.

## Safety

- Works only in its own worktree on the local branch `redesign-runner` and pushes with `git push origin HEAD:909-ui-redesign`; your main checkout is untouched.
- Runs every service from that worktree on its own ports (APIs 46161/46366/46391/46374/46377, web 46340/46341) with its own copy of your appsettings, so you can run any branch from Visual Studio (17161, 443xx) at the same time; it never reuses or stops a process it did not start.
- Marks its worktree with `.fusion-redesign-owner` and, before every commit, checks that only the drop's files changed (`fusion-app guard`), so an edit from another session is caught instead of committed.
- Never stages `appsettings*.json`, `.claude/`, `.md` or `.sln` changes.
- The tester never clicks anything that writes data (Save, Submit, Sign, Approve, Delete, status changes).
- Classic screens stay byte for byte; everything new is behind the global flag plus the module's own flag, so a module can be shipped or hidden on its own.

## Maintaining the plugin

- Bump `version` in `.claude-plugin/plugin.json` on every change, or teammates will not receive it.
- Validate before pushing: `claude plugin validate .`
- When a review teaches a new rule, add it to `skills/redesign-module/references/design-rules.md` so every teammate's next drop follows it.
