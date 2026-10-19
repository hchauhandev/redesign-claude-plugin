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
The developer answers one question at the end of Phase 0 (the deviations awaiting approval) and does not review drops; they do one final review of the app against Figma after the last push and send feedback, which becomes new drops.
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
The app runs from that worktree on the runner's own ports with its own settings copy (see the fusion-app skill), so the developer can work on any branch in Visual Studio at the same time; never stop, restart or reuse anything the developer runs.

## Hard rules

1. Work only on the worktree's local branch `redesign-runner`; never check out `909-ui-redesign` in the worktree (the developer's main checkout may need it). Push only with `git push origin HEAD:909-ui-redesign`. Before every push: `fusion-app sync` (fetch and rebase onto `origin/909-ui-redesign`). A rebase conflict in a file someone else changed: stop and ask.
2. Stage files by name. Never stage `appsettings*.json`, anything under `.claude/`, any `.md`, or `.sln` changes.
3. Never delete, rename or restyle a classic file. Classic components, views and CSS stay untouched except additive changes to a base class (a new `protected` helper, a new parameter with a default) when the V2 component cannot work without it.
4. Two flags gate every redesigned screen: the global `ApplicationSettings.UseRedesignedUiLayout` owns the chrome (layout, menus, breadcrumb), and a module flag `UseRedesigned<Module>Layout` owns that module's screens. Pages and page models of a module branch on `ApplicationSettings.Is<Module>Redesigned` (global AND module). V2 components never read a flag. The Home dashboards (`Plan/District/Index`, `Plan/FPU/Index`) stay on the global flag.
   The redesign was built in layers: the shared chrome and common controls first (global flag), then each module's screens on top of them, so a module flag only works together with the global one:

   | `UseRedesignedUiLayout` | `UseRedesigned<Module>Layout` | What the user sees |
   |---|---|---|
   | off | off or on | the old design everywhere |
   | on | off | the new common layout (chrome, menus, breadcrumb, shared controls) with the module's old screens |
   | on | on | the new common layout with the module's redesigned screens |
   A screen group the developer wants switchable on its own gets its own flag even inside a module (the FPU Spending Plan has `UseRedesignedSpendingPlanLayout` next to the Planning flag): each flag gates only its own pages, and a page never reads another module's flag.
   A module's first drop adds its flag: a property in `ApplicationSettingsDto`, the static property plus `Is<Module>Redesigned` in `ApplicationSettings` (`WebApiClient.cs`), the copy line in `ApiClientHelper`, the key as `false` in the committed `FusionWebApp/appsettings.json` (staged as a one-line change on the HEAD version, never the local copy), `true` in the developer's and the runner's local copies, and the flag name in `app.json` `redesignFlags` so the runner turns it on for the redesigned instance and off for the classic one.
5. Pages are edited in place: `@if (ApplicationSettings.Is<Module>Redesigned) { V2 } else { original markup, verbatim, not re-indented }`. A screen with no classic equivalent redirects to the classic home when the flag is off.
6. Figma is strict. Every element of the frame is built with the frame's text, order, position (left, right or centred inside its container), control type (link, button, input, plain text, badge) and colour. Never decide on your own that the classic look or a classic control wins over the frame.
7. Functional parity: every action, filter, report, dialog, permission gate and validation of the classic screen still works in the V2 screen. When parity needs something the frame does not draw (an extra button, a read-only list where the frame edits, a different field order), it is a deviation: list it under "Deviations awaiting approval" in the plan and ask the developer in one batched question at the end of Phase 0. Build only approved deviations; until approved, follow the frame. Pure navigation the frame leaves out (Go Back, Back to ...) is dropped, because the breadcrumb and sub navigation replace it.
8. A frame that draws a shared component (filter bar, comments, tasks, documents, status badge, tables) defines that component everywhere: change the shared V2 component or the shared CSS, never a module-only copy, and check one screen of every other module that uses it.
9. No new NuGet packages, no new JavaScript libraries, no inline styles.
10. Near-zero comments: no usage headers, no parameter docs; one short "why" comment only where the reason is not obvious.
11. One commit per drop, conventional style, no co-author line: `feat(redesign): <module in lower case> drop N - <what>`.
12. Never trigger data-changing actions in the app while verifying (Save, Submit, Sign, Approve, Delete, status transitions).
13. Use only the test account in `test-account.json` to sign in; never ask for or use anyone's personal password.

## Phase 0: set up and plan

1. Environment
   - `fusion-app setup` then `build -All` then `start` (see the fusion-app skill); `status` must show every service up.
   - Check `test-account.json` has the `fpu` user filled; if not, ask the developer to fill it and stop.
   - Ask the developer to sign in by hand with the test account on both https://127.0.0.1:46340 and https://127.0.0.1:46341; the agent cannot type credentials.
   - Prove both sessions: each instance opens a module page (not the login or error page), then pick the plan's test district in the District Menu on each.
2. Figma
   - Run the figma-capture skill for the module (skip frames already cached).
   - Every frame and every component frame of the section must be cached before the plan is written, including one frame per tab (Tasks, Documents, Comments, History) and the expanded state of filters and menus. A frame left "not cached yet" blocks Phase 0: retry the capture, and if it still fails ask the developer for a screenshot of it.
   - Also list frames in other sections that cover screens the module lacks (Components - Global, other modules' Documents, Comments, History, Tasks frames).
   - Sample the page background colour from a frame and compare it with the app's `body` background.
3. Audit (follow the Phase 0 recipe in implementation-patterns.md)
   - Partly done module: when some screens already have a V2 branch (an earlier run, or a screen built inside another module's drops), start from what exists. For each such screen, open the redesigned instance and compare it with its frame and with the classic screen element by element; list what passes, what is still classic inside it (dialogs behind buttons, links that open classic modals, late-loading controls) and what deviates. The plan covers only the gaps and fixes; nothing that passes is rebuilt, and the earlier drop's approved deviations carry over unless the developer withdraws them.
   - Inventory every page of the module: route, page model, flag state, view components, Blazor components, how a user reaches it (menu, link, task URL, activity code).
   - Dead screens: redesign a screen only if the classic app reaches it and it works. If nothing reaches it or its handlers are broken, mark it skipped in the plan with the evidence; do not redesign it.
   - Map every screen, tab and dialog to a design source in the order of design-rules.md section 1, and say which source each uses.
   - Collect the parity list per screen from the classic markup and code: actions, filters, reports, dialogs, permission gates, validations, messages.
   - Button inventory: for every button, link and menu item on every screen, record what it opens (page, dialog, menu, download). Every page or dialog it opens is in scope and gets a design source like a screen; a classic dialog left inside a redesigned screen is unfinished work unless the developer approved keeping it.
   - Compare each frame with the classic screen element by element and write down every difference in the plan, each one either as work for a drop or as a deviation awaiting approval.
   - Pick test data (district, entity ids) that shows every screen with real content and every state the frames draw (tasks not yet Done, saved comments, uploaded documents, a plan in progress), and record it in the plan.
   - Pick the role the frames show ("Hello, District User" means a district account). If `test-account.json` has no account for that role, ask the developer for one; until then, list the role-specific checks as untested in every report.
4. Plan
   - Write `plan.md` per plan-format.md: foundations first (shared pieces, page gating, CSS section), then screens in the order a user meets them, then dialogs and documents, then a polish drop, then the final audit.
   - Each drop: small enough for one test session, with screens, routes, frames, files, parity list, button targets, visual list, approved deviations.
   - Post a short summary of the plan in the conversation, with the deviations awaiting approval as one question. Wait for the answer before starting the loop; with `--plan-only` stop here.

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
   - On a module's first drop, also prove the three flag states: both off (classic), global on with the module flag off (new chrome, classic module screens, other modules still redesigned), both on. The runner's instances cover the first and last; start a temporary instance with the module flag off for the middle one and stop it afterwards.
   - `fusion-app snapshot -Files <the drop's changed files>` once the self-check passes, and again after every rework round.
3. Test
   - Set status `testing`. Launch the tester with the Agent tool, `subagent_type: "fusion-redesign:redesign-tester"`, in the foreground, with a prompt that gives: module slug, drop number, round number, repo path, worktree path, plan path, Figma cache path, the diff range (`origin/909-ui-redesign..HEAD` plus uncommitted changes), the build log path, and the report path `reports/drop-<n>-test-<round>.md`.
   - Save the returned report at that path.
   - If the agent type is not found, use `subagent_type: "general-purpose"` with the same prompt plus "Follow the fusion-redesign redesign-test skill exactly; do not edit files or data".
4. Decide
   - PASS: go to step 5.
   - FAIL: set status `rework`, fix exactly the listed blockers and majors (and cheap minors), then go back to step 2 with the next round number. Do not argue with the tester inside the code; if a defect is wrong because the frame itself says otherwise, quote the frame in the next test request. A defect the frame supports is fixed, never turned into a deviation without the developer's approval.
   - Third FAIL on the same drop: set status `blocked`, write what is still failing in the plan, and continue with the next drop that does not depend on it.
   - An `environment` blocker (app down, sign-in failed, Figma unreadable): fix the environment if it is yours (restart, rebuild, re-pick the district); if it needs the developer (sign-in on either instance, VPN, database), stop the loop and ask.
5. Commit and push
   - `fusion-app guard -Files <the drop's changed files>`. If it fails, something outside the loop edited the worktree: stop and ask the developer; never commit or discard those changes on your own.
   - In the worktree: stage the drop's code files by name, run `git diff --cached --name-only` and confirm nothing forbidden is staged, commit with the drop message.
   - `fusion-app sync` (appsettings-safe fetch and rebase onto `origin/909-ui-redesign`); if it brought changes into files of this drop, `fusion-app restart` and a quick render check; then `git -C <worktree> push origin HEAD:909-ui-redesign`.
   - Set status `pushed` with the commit hash and report path. Post one line in the conversation: drop, commit, rounds.

Keep the plan's Status table current at every status change; it is how the loop resumes after an interruption or a context reset.

## Final audit

After the last drop:
1. Run the tester once more over every screen of the module (a whole-module round: all parity and visual items of all drops).
2. Build `audit.html` in the module folder: for each Figma frame and each screen, the classic screenshot (https://127.0.0.1:46341), the redesigned screenshot (https://127.0.0.1:46340) and the Figma frame side by side, with an element-by-element verdict (every element of the frame: present, text, position, alignment, control type, colour); the approved deviations; the screens built without a frame and the design source used; the dialogs each button opens and their state; the skipped screens with the reason; every commit.
   A screen passes the audit only when every element of its frame matches; "close enough" is a fail.
3. Confirm the worktree branch `redesign-runner` is level with `origin/909-ui-redesign`.
4. Report to the developer in a few lines: what was done, where the audit is, anything blocked.

## Decisions that carry over

- Filter bars are collapsed on load; the default campus or district is the first by name; a picker change that reloads the page is a page post.
- Assessor-only and role-only visibility rules are unchanged from the classic screens.
- One Download Report menu per screen; "Out of total N" counts next to list filters are kept.
- Tab counts only where the Figma frame draws them.
- Figma wins over shared controls too: when a frame draws a shared control differently, change the shared control for every module (rule 8). The status badge keeps its next-action buttons only because the frames draw them ("Sign and Submit").
- No Go Back or Back to ... buttons on redesigned screens; the breadcrumb and sub navigation replace them.
- Summary pages show "<District name> (<id>)" under the H1, as the classic pages did.
- The Documents tab is the shared document manager (upload, edit title and comment, delete) whenever the classic app lets the user manage documents for that entity (for plans: while the plan has its Upload documents task); otherwise the read-only list.
