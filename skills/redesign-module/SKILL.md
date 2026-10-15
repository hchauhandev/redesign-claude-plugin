---
name: redesign-module
description: Redesign a whole Fusion2 module from its Figma frames, autonomously - plan the drops, then for each drop implement the V2 screen behind the UseRedesignedUiLayout flag, rebuild and restart a local instance, have the independent redesign-tester agent check it, rework until it passes, then commit and push to 909-ui-redesign, until every drop is done. Use when someone says /fusion-redesign:redesign-module <Module> or asks to redesign a module, screen or page according to Figma.
argument-hint: <Module> [figma-url] [--plan-only] [--from-drop N]
---

# Redesign a Fusion2 module, drop by drop, autonomously

Arguments: `$ARGUMENTS`

- `Module`: everything that is not a URL or a flag, for example `Planning`, `Projects`, `Energy Usage`; it must match the app module and the Figma section name. If it is missing, ask for it and stop.
- `figma-url`: optional; default `https://www.figma.com/design/EVQfLvFMAcPRl3ZOwXt2sQ/FUSION?node-id=0-1` (page `v. 20260628`).
- `--plan-only`: stop after Phase 0 and show the plan.
- `--from-drop N`: resume the loop at drop N (the plan's Status table also tells you where to resume).

You own the module end to end.
The developer does not review drops; they do one final review of the app against Figma after the last push and send feedback, which becomes new drops.
So the tester's verdict, not a person, gates every commit: never commit a drop the tester has not passed.

References (read them before Phase 0; they are part of this skill):
- [design-rules.md](references/design-rules.md): what a redesigned screen must look like; the fallback when Figma has no frame.
- [implementation-patterns.md](references/implementation-patterns.md): how V2 code is written in this repository, gotchas, and the Phase 0 recipe.
- [plan-format.md](references/plan-format.md): the plan file, which is the contract with the tester.

Sibling skills: `fusion-app` (run the app), `figma-capture` (cache Figma frames), `redesign-test` (the tester's procedure).
Tester agent: `fusion-redesign:redesign-tester`.

## Workspace

All working state lives in the Fusion2 repository under `.claude/redesign/` and is never committed:

```
.claude/redesign/
  app.json                  runner configuration (fusion-app setup)
  test-account.json         test sign-in, filled by the developer; never print it
  <module-slug>/
    plan.md                 the plan and Status table
    figma/                  cached frames (figma-capture)
    reports/                tester reports and screenshots
    audit.html              final audit page
```

Code changes happen only in the worktree from `app.json` (default `C:/fx/redesign`, local branch `redesign-runner` tracking `origin/909-ui-redesign`), never in the developer's main checkout, which may be on another branch.

## Hard rules

1. Work only on the worktree's local branch `redesign-runner`; never check out `909-ui-redesign` in the worktree (the developer's main checkout may need it). Push only with `git push origin HEAD:909-ui-redesign`. Before every push: `fusion-app sync` (fetch and rebase onto `origin/909-ui-redesign`). A rebase conflict in a file someone else changed: stop and ask.
2. Stage files by name. Never stage `appsettings*.json`, anything under `.claude/`, any `.md`, or `.sln` changes.
3. Never delete, rename or restyle a classic file. Classic components, views and CSS stay untouched except additive changes to a base class (a new `protected` helper, a new parameter with a default) when the V2 component cannot work without it.
4. Everything new is reachable only with the flag on. V2 components never read the flag; only Razor pages and page models branch on it.
5. Pages are edited in place: `@if (useRedesignedUi) { V2 } else { original markup, verbatim, not re-indented }`. A screen with no classic equivalent redirects to the classic home when the flag is off.
6. Functional parity: every action, filter, report, dialog, permission gate and validation of the classic screen exists in the V2 screen, even when Figma does not draw it, gated the same way.
7. No new NuGet packages, no new JavaScript libraries, no inline styles.
8. Near-zero comments: no usage headers, no parameter docs; one short "why" comment only where the reason is not obvious.
9. One commit per drop, conventional style, no co-author line: `feat(redesign): <module in lower case> drop N - <what>`.
10. Never trigger data-changing actions in the app while verifying (Save, Submit, Sign, Approve, Delete, status transitions).
11. Use only the test account in `test-account.json` to sign in; never ask for or use anyone's personal password.

## Phase 0: set up and plan

1. Environment
   - `fusion-app setup` then `build -All` then `start` (see the fusion-app skill); `status` must show every service up.
   - Check `test-account.json` has the `fpu` user filled; if not, ask the developer to fill it and stop.
   - Ask the developer to sign in by hand with the test account on both https://127.0.0.1:44340 and https://127.0.0.1:44341; the agent cannot type credentials.
   - Prove both sessions: each instance opens a module page (not the login or error page), then pick the plan's test district in the District Menu on each.
2. Figma
   - Run the figma-capture skill for the module (skip frames already cached).
   - Also list frames in other sections that cover screens the module lacks (Components - Global, other modules' Documents, Comments, History, Tasks frames).
3. Audit (follow the Phase 0 recipe in implementation-patterns.md)
   - Inventory every page of the module: route, page model, flag state, view components, Blazor components, how a user reaches it (menu, link, task URL, activity code).
   - Dead screens: redesign a screen only if the classic app reaches it and it works. If nothing reaches it or its handlers are broken, mark it skipped in the plan with the evidence; do not redesign it.
   - Map every screen, tab and dialog to a design source in the order of design-rules.md section 1, and say which source each uses.
   - Collect the parity list per screen from the classic markup and code: actions, filters, reports, dialogs, permission gates, validations, messages.
   - Pick test data (district, entity ids) that shows every screen with real content, and record it in the plan.
4. Plan
   - Write `plan.md` per plan-format.md: foundations first (shared pieces, page gating, CSS section), then screens in the order a user meets them, then dialogs and documents, then a polish drop, then the final audit.
   - Each drop: small enough for one test session, with screens, routes, frames, files, parity list, visual list, accepted deviations.
   - Post a short summary of the plan in the conversation. With `--plan-only` stop here; otherwise continue straight into the loop.

## The drop loop

For each drop whose status is not `pushed` or `skipped`, in plan order:

1. Implement
   - Set status `building`. Run `fusion-app sync` so the drop starts from the latest branch. Restate the drop in two sentences.
   - Implement in the worktree following design-rules.md and implementation-patterns.md. Reuse before creating; a new shared control goes in `RazorCommonControls/V2` and gets a `/dev/components` gallery entry.
2. Build and self-check
   - `fusion-app restart` (rebuilds the web app and restarts both instances). Fix every build error and every warning the drop introduced, then restart again.
   - After every restart, pick the test district in the District Menu again on both instances; the server session is lost even though the sign-in cookie survives.
   - Run the guard list from the redesign-test skill section 1 yourself, and fix anything it finds before handing over.
   - Open each screen of the drop once in the browser to make sure it renders without an error toast.
3. Test
   - Set status `testing`. Launch the tester with the Agent tool, `subagent_type: "fusion-redesign:redesign-tester"`, in the foreground, with a prompt that gives: module slug, drop number, round number, repo path, worktree path, plan path, Figma cache path, the diff range (`origin/909-ui-redesign..HEAD` plus uncommitted changes), the build log path, and the report path `reports/drop-<n>-test-<round>.md`.
   - Save the returned report at that path.
   - If the agent type is not found, use `subagent_type: "general-purpose"` with the same prompt plus "Follow the fusion-redesign redesign-test skill exactly; do not edit files or data".
4. Decide
   - PASS: go to step 5.
   - FAIL: set status `rework`, fix exactly the listed blockers and majors (and cheap minors), then go back to step 2 with the next round number. Do not argue with the tester inside the code; if a defect is wrong (the plan or frame says otherwise), correct the plan's accepted deviations with the reason and note it in the next test request.
   - Third FAIL on the same drop: set status `blocked`, write what is still failing in the plan, and continue with the next drop that does not depend on it.
   - An `environment` blocker (app down, sign-in failed, Figma unreadable): fix the environment if it is yours (restart, rebuild, re-pick the district); if it needs the developer (sign-in on either instance, VPN, database), stop the loop and ask.
5. Commit and push
   - In the worktree: stage the drop's code files by name, run `git diff --cached --name-only` and confirm nothing forbidden is staged, commit with the drop message.
   - `fusion-app sync` (appsettings-safe fetch and rebase onto `origin/909-ui-redesign`); if it brought changes into files of this drop, `fusion-app restart` and a quick render check; then `git -C <worktree> push origin HEAD:909-ui-redesign`.
   - Set status `pushed` with the commit hash and report path. Post one line in the conversation: drop, commit, rounds.

Keep the plan's Status table current at every status change; it is how the loop resumes after an interruption or a context reset.

## Final audit

After the last drop:
1. Run the tester once more over every screen of the module (a whole-module round: all parity and visual items of all drops).
2. Build `audit.html` in the module folder: for each Figma frame and each screen, the classic screenshot (https://127.0.0.1:44341), the redesigned screenshot (https://127.0.0.1:44340) and the Figma frame side by side, with the verdict; the accepted deviations; the screens built without a frame and the design source used; the skipped screens with the reason; every commit.
3. Confirm the worktree branch `redesign-runner` is level with `origin/909-ui-redesign`.
4. Report to the developer in a few lines: what was done, where the audit is, anything blocked.

## Decisions that carry over

- Filter bars are collapsed on load; the default campus or district is the first by name; a picker change that reloads the page is a page post.
- Assessor-only and role-only visibility rules are unchanged from the classic screens.
- One Download Report menu per screen; "Out of total N" counts next to list filters are kept.
- Tab counts only where the Figma frame draws them.
- Shared controls win over Figma details when the control is used by several modules (the status badge shows the current status and its next actions).
