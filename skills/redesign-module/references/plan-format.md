# Module plan file format

One plan per module at `<Fusion2 repo>/.claude/redesign/<module-slug>/plan.md`.
It is the only contract between the redesign loop and the tester: the tester reads nothing else about intent.
Write it in Phase 0, keep the Status table current after every step, and never commit it.

```markdown
# <Module> redesign plan

Module prefix: `pl` (CSS section `29. Planning screens`, classes `fx-pl-*`)
Branch: `redesign-runner` in worktree `C:/fx/redesign`, pushed to `909-ui-redesign`
Figma cache: `.claude/redesign/<module-slug>/figma/frames.json`
Redesigned app: https://127.0.0.1:46340 | Classic app: https://127.0.0.1:46341

## Test data
- District: {District name} (district id {id}), plan id {planGuid}, project id {projectGuid}
- Account: `fpu` entry of `.claude/redesign/test-account.json` (district screens reached by picking the district in the side menu)

## Status
| Drop | Title | Status | Rounds | Commit | Last report |
|---|---|---|---|---|---|
| 1 | Plan Summary shell | pushed | 1 | c0fe7393 | reports/drop-1-test-1.md |
| 3 | Distribute Enrollment | todo | 0 | | |

Status values: `todo`, `building`, `testing`, `rework`, `pushed`, `blocked`, `skipped`.

## Skipped screens
- Start Plan (`/Plan/Common/StartPlan`): unreachable (no menu, link or task URL) and its Create Plan handler is miswired; classic code left as is.

## Drop 3 - Distribute Enrollment

Goal: one or two sentences.
Design source: Figma 1249-18959 (Day Enrollment), 983-14022 (WSCH); fallback none.

Screens:
- `enrollment-forecast`: `/Plan/Common/EnrollmentForecast?ForEntityId={planId}`; reached from Plan Summary > Distribute Enrollment and from the Distribute Enrollment task; frame 1249-18959; role fpu and district.

Files:
- create: `FusionRazorComponents/DistrictForecastComponent/DistrictForecastOverviewV2.razor`
- touch: `FusionWebApp/Pages/Plan/Common/EnrollmentForecast.cshtml`, `fusion-ui.css` (section 29)

Parity checklist (every classic behaviour; the tester proves each one is present and wired, without saving data):
- P1 Tabs WSCH, Day Enrollment, Library, AV/TV switch the grid (classic `DistrictForecastOverview` tab strip).
- P2 Year picker reloads the grid for the chosen year.
- P3 Save button present and gated exactly like classic (`CheckUserPrivilege(...)`); not clicked.
- P4 Campus rows expand to FTES / FTEF / Enrollment rows; FTEF links open the campus FTE dialog (opened and cancelled).

Visual checklist (from the frame; exact text and capitalisation):
- V1 H1 "Manage Enrollments/Load: {District name}".
- V2 Tab strip left: WSCH, Day Enrollment, Library, AV/TV; Save (primary) and year select (34px) right of the tab strip.
- V3 Section title "Day Enrollment" above the grid; grid header row "Type / Year" then fiscal years.

Approved deviations (differences from the frame the developer approved; the tester must not fail these):
- D1 Grid keeps the classic per-campus subtotal row (approved by the developer on <date>: functional parity; not in the frame).

Deviations awaiting approval (not built until the developer answers; the screen follows the frame meanwhile):
- A1 ...

Notes for the tester:
- Anything that writes data (Save, Submit, Sign, Approve, Delete, status transitions) is checked for presence and gating only.
```

Rules for writing a drop:
- Every screen needs a route the tester can open directly with the test data, plus how a user reaches it.
- Every parity item names the classic source (component, view or handler) so the tester can compare with the classic instance.
- Visual items quote the frame's exact text; layout items say left, right, above, below, inside which container.
- A difference from Figma is either fixed or listed as a deviation awaiting the developer's approval with its reason; only approved deviations stay. Navigation the frame leaves out (Go Back) is removed, not a deviation.
- Every button's target (page, dialog, menu, download) is listed with the screen that owns it, and each target has a design source.
- Keep drops small enough for one test session: one screen, or one screen area, per drop.
