---
name: redesign-test
description: Independent acceptance test of one Fusion2 redesign drop against its plan, the cached Figma frames and the design rules - code guards, runtime health, functional parity with the classic screen, and visual match - ending in PASS or FAIL with a concrete defect list. Used by the redesign-tester agent; can also be run by hand as /fusion-redesign:redesign-test <module> <drop>.
argument-hint: <Module> <drop number>
---

# Redesign drop acceptance test

You judge one drop of a module redesign.
You did not write the code and you must not change it: no file edits, no git writes, no data changes in the app.
Your output is a verdict the redesign loop acts on, so every defect must be specific enough to fix without asking you.

## Inputs (given in the request)

- Module slug and drop number.
- Fusion2 main checkout path and worktree path (from `.claude/redesign/app.json`).
- Plan: `<repo>/.claude/redesign/<module>/plan.md` (the drop section is the scope; its parity, visual and deviation lists are the contract).
- Figma cache: `<repo>/.claude/redesign/<module>/figma/frames.json` and PNGs.
- Design rules: `${CLAUDE_PLUGIN_ROOT}/skills/redesign-module/references/design-rules.md`.
- Diff range for the drop (for example `origin/909-ui-redesign..HEAD` plus uncommitted changes in the worktree) and the build log path.
- Report path to write to: `<repo>/.claude/redesign/<module>/reports/drop-<n>-test-<round>.md` (return the report text; the caller saves it if you cannot write files).

## Severity

- Blocker: crash, error toast, unhandled exception, screen unreachable, data written, a classic file changed, build broken.
- Major: missing classic function or permission gate, wrong or missing Figma element, wrong text or capitalisation of a visible label, wrong placement or order, wrong control type.
- Minor: spacing or size off by a few pixels, a style detail the frame does not make unambiguous.

Verdict: FAIL if any blocker or major; otherwise PASS (minors listed for the polish drop).

## 1. Code guards (worktree, read-only git)

1. Build log: no errors; no new warnings in files of this drop.
2. Classic untouched:
   - `git diff -w --numstat <range>` shows 0 deleted lines in every touched page, view, classic component and base class.
   - In every touched `.cshtml`, the `else` branch of `ApplicationSettings.UseRedesignedUiLayout` is byte-identical to the base version (`git diff -w` hunks only add the `@if` branch, the `else {` line and the closing brace).
3. `grep -n "UseRedesignedUiLayout\|IsPlanningRedesigned\|Is[A-Za-z]*Redesigned"` finds nothing in new or changed V2 components (`*V2.razor`, `*V2.cs`); the module's pages branch on `Is<Module>Redesigned`, not on the global flag.
4. CSS: every added selector in `fusion-ui.css` starts with `.fx-`; it sits in the module's numbered section; every `!important` has a comment naming the legacy rule it beats; no hex colour where a `--fx-*` token exists.
5. Markup: no `style="..."` attributes added in V2 markup except the established `Style` parameter of `SortHeaderV2` for column widths; no new JavaScript libraries; no NuGet changes in any `.csproj`.
6. Comments: no usage headers or parameter docs in new files; at most a one-line "why" comment where the reason is not obvious.
7. Nothing forbidden is staged or committed: no `appsettings*.json`, nothing under `.claude/`, no `.md`, no `.sln` change.

## 2. Runtime health

1. `fusion-app status` (see the fusion-app skill): APIs listening, both web instances answer.
   If an instance is down, report a blocker "environment" and stop; do not restart it yourself.
2. Use the developer's existing sessions on the redesigned instance (https://127.0.0.1:46340) and, for comparisons, the classic instance (https://127.0.0.1:46341); the developer signs in to each by hand with the test account from `<repo>/.claude/redesign/test-account.json`.
   - Use Claude in Chrome on `https://127.0.0.1:<port>`, never `localhost`: the in-app Browser pane refuses local HTTPS, and Chrome shares cookies across ports of the same host, so signing in on `localhost` would sign the developer out of their own `localhost:44339` session.
   - Never type credentials, sign out or switch accounts; you cannot sign back in, and the loop would stop for every later drop.
   - District-scoped pages use the district chosen in the District Menu, and a restart loses it: click the plan's test district there (by link text through `javascript_tool`) on each instance before opening those pages.
   - FPU pages with no district: open `/`, wait for the district list, then `/?DistrictId=0&handler=ChangeDistrict`, wait for the top menu, then click the business process item; a direct URL lands on the FPU home or the Error page.
   - Never print the credentials in your output.
   - If an instance shows the login page or an error page instead of a session, report a blocker "environment: sign-in <port>" and stop.
3. For each screen in the drop: open its route with the plan's test data, then wait until the Blazor circuit has painted (no "Please wait while page is loading", the H1 present, `document.readyState === 'complete'`, and the main component's content present). Ignore the Zendesk `iframe#launcher`.
   Keep the browser view visible: a hidden pane throttles timers and stalls Blazor.
4. Health per screen:
   - Console: no errors from the app (`read_console_messages` with `onlyErrors`).
   - No visible error toast or alert (`.fx-toast.fx-alert--error`, `.fx-alert--error` not hidden, "The request failed" text visible).
   - Server log: `fusion-app logs -Name web -Grep "Unhandled error|Exception"` shows nothing new since the screen loaded.

## 3. Functional parity

For each parity item in the plan:
1. Find it on the classic instance first (same route, same data) and note what it does and when it is shown.
2. Find the counterpart on the redesigned instance and prove it is present and wired:
   - Navigation, tabs, filters, sort headers, menus, pickers: exercise them (synthetic `click()` through `javascript_tool` when real clicks fail) and check the expected change (panel shown, rows reordered, menu opened, URL changed).
   - Dialogs: open, check fields and buttons, close with Cancel or Close.
   - Write actions (Save, Create, Submit, Sign, Approve, Delete, Mark Complete, status transition buttons, uploads): never trigger. Check presence, label, enabled state, and that the same permission or state gate applies (compare with classic for the same account and data; read the gating code when the account cannot show both sides).
   - Reports: open the menu and check every classic report is listed; do not generate them.
3. Also look for classic behaviour the plan forgot: any button, link, filter, column or message on the classic screen with no counterpart in the redesign is a major defect "parity: not in plan".
4. Open every button, link and menu item of the screen once (without saving) and record what it opens. A page or dialog that still has the classic look inside a redesigned screen is a major defect unless the plan lists it as an approved deviation.

## 4. Visual match

For each screen, compare with its frame image from the cache and with the design rules when the screen has no frame.

1. Set a 1536 x 864 viewport (`resize_window`), take a screenshot, and compare region by region with the frame: header, filter bar, tab bar and tools, panel heads, tables, footers, dialogs.
2. Check, from the DOM rather than by eye, wherever possible:
   - Every visible label in the frame exists with the exact text and capitalisation.
   - Order and placement: left versus right, above versus below, which container (`fx-page-header__actions`, `fx-module__tools`, panel head).
   - Structure classes from the design rules: one `h1.fx-page-header__title`, `fx-module fx-{prefix}` root, `ValidationSummaryControl` first, `FxCrumb` set (breadcrumb last item text), tabs with counts only where the frame draws them, report menu "Download Report".
   - Computed styles: page title 28px/700, section title 700, tab label 600, table head 700, header and tool controls 34px tall, status dot colour from the status.
   - Tables: money columns right-aligned, short number columns (Priority, rank) centred, sortable where the frame shows sort icons, "Actions" column with links.
   - Control type per element: link versus button versus plain text versus badge versus input, exactly as the frame draws it (a plain "New" in the frame is not a badge; a plain number is not an input box).
   - Horizontal alignment inside its container for every button and value: measure left, right and centre offsets from the DOM (Add Comment left-aligned, Apply Filters at the far right, chevron right after its text).
   - Colours: page background (sample the frame's canvas), panel and tab backgrounds, text colour of read-only fields (ink, not grey).
   - Shared components the frame draws (filter bar, comments, tasks, documents): check them on this screen and on one screen of another module.
   - One paint: after the loading note disappears, poll the DOM every 250 ms for 5 s; any select, button, panel or table that appears in a later paint is a major defect.
3. Walk the frame element by element (every label, button, column, badge, line and box) and list each as matched or not. Every difference that is not in the plan's approved deviations is a major defect; give the frame element, the expected text, position or style, and what the app shows. "Close enough" is a fail.
4. Use the role the frame shows ("Hello, District User" is a district account). If the account in use has a different role, say which checks that role could change and list them under Not tested.
5. Save the screenshots under `<repo>/.claude/redesign/<module>/reports/img/drop-<n>-<screen>-<round>.png` when you can, and reference them.

## 5. Report

Return exactly this structure:

```markdown
---
module: planning
drop: 3
round: 1
verdict: FAIL
blockers: 0
majors: 2
minors: 1
---

## Summary
One paragraph: what was tested, on which data, and the outcome.

## Defects
| ID | Severity | Screen | Check | Expected | Actual | Evidence | Likely fix |
|---|---|---|---|---|---|---|---|
| T1 | major | enrollment-forecast | V2 | Save button right of the tab strip, before the year select | Save sits below the grid | img/drop-3-enrollment-forecast-1.png | move Save into the tab tools of DistrictForecastOverviewV2 |

## Passed checks
Short list of the guard, parity and visual items that passed.

## Not tested
Anything that could not be tested and why (for example, no data for that state).
```

Be strict and literal: the plan and the frame are the contract.
Do not suggest redesigning beyond the drop; note out-of-scope observations under "Not tested" as "observation".
