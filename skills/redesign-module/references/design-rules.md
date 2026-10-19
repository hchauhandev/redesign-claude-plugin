# Fusion2 redesign: design rules reference

This is the rulebook for building a redesigned (V2) screen when Figma does not cover it.
It is distilled from everything built on `909-ui-redesign` up to `c0fe7393`: the shared V2 library, the Space Inventory, Assessment, Scheduled Maintenance and Planning screens, `fusion-ui.css`, `fusion-layout.css`, `fusion-ui.js`, and Harsh's review feedback.
When a rule here conflicts with a Figma frame, Figma wins, and so does the frame over the classic screen: any difference from the frame needs the developer's approval (redesign-module hard rules 6 and 7).
When the code base conflicts with a rule here, the rule wins, and the drift is listed in section 15 so nobody copies it.

Contents:
1. Where a design comes from
2. Design tokens
3. Typography
4. Page chrome (owned by the layout, never by a screen)
5. Page skeletons
6. Header, status and tools
7. Tabs
8. Filter bars
9. Tables
10. Forms
11. Dialogs
12. Documents, comments, tasks, history
13. States: loading, empty, error, busy
14. Wording and capitalisation
15. Drift in the code base: do not copy
16. Known component bugs: work around them
17. Checklist for a screen designed without a frame

---

## 1. Where a design comes from

Work down this list and record in the drop report which step supplied the design.

1. The module's own Figma frame (FUSION file, page `v. 20260628`, section named after the module).
2. A similar frame in any other section of the same file (for example the Planning Documents/Comments/History/Tasks frames for any summary screen with those tabs, the Components - Global section for uploads, dropdowns, tables, modals, status pills).
3. The Components - Global section and the modal frames (Are you sure - Save Changes / Status Change / Delete, Report an Issue).
4. An existing redesigned screen that solves the same problem (see the skeletons in section 5 and the reference screens named in each section).
5. This document.

Never leave a screen with the classic look because no frame exists.
If the screen is unreachable or broken in the classic app (no menu, link, task URL or activity code reaches it, or its handlers do not work), do not redesign it: list it in the audit as skipped with the reason.

---

## 2. Design tokens

All defined on `:root` in `fusion-ui.css` (lines 13-39).
Use the token, never the hex value, in new CSS.

| Token | Value | Use |
|---|---|---|
| `--fx-ink` | `#202020` | all body text |
| `--fx-ink-muted` | `#5d6d7b` | helper text, notes, secondary text, counts |
| `--fx-slate` | `#35495d` | tab labels, filter and collapsible toggles, status text, modal header background, top bar |
| `--fx-slate-hover` / `--fx-slate-raised` | `#3e5164` / `#495b6d` | chrome only |
| `--fx-blue` | `#0066ba` | primary buttons, links, active page, counts, checkbox accent |
| `--fx-amber` | `#ffb600` | the active marker: tab underline, nav underline, sub nav bar, current column, selected row |
| `--fx-green` | `#198754` | success badge, dot, Excel icon |
| `--fx-red` | `#dc3545` | error badge, dot, required asterisk, PDF icon |
| `--fx-danger` | `#990000` | danger button |
| `--fx-error` | `#a62020` | invalid border and field error text |
| `--fx-focus` | `#2079c3` | input focus border, card focus outline |
| `--fx-border` | `#d2d2d2` | control borders, table head bottom border |
| `--fx-border-soft` | `#f1f1f1` | container borders (cards, panels, filter bar, menus), table grid lines |
| `--fx-surface-muted` | `#f8f9fa` | table head background, totals rows |
| `--fx-canvas` | `#f6f6f6` | page background (`body`, the Figma page grey), sub nav background |
| `--fx-accent-width` | `3px` | every accent bar |

Repeated non-token values (reuse them, do not invent new ones):
- Primary hover `#005aa4`; neutral hover surface `#f4f6f8`; hover border `#b9c5ce`; row hover `#fafbfc`.
- Disabled fill `#eeeeee` with text `#acacac`; placeholder and disabled text `#9aa4ae`.
- Radii: 4px for controls, panels and tables; 6px for popovers, menus and link cards; 999px for pills; 50% for dots.
- Popover shadow `0 6px 18px rgba(0,0,0,.12)`; modal shadow `0 12px 32px rgba(0,0,0,.22)`.
- Spacing steps (rem): .125, .25, .375, .5, .625, .75, .875, 1, 1.25, 1.5, 2.

Accent rule: "active" or "current" is always a 3px amber bar (tab bottom, top nav underline, sub nav right edge, district menu right edge, current column, selected table row).
Blue 3px bars are only for `fx-section-title--ruled`.

No font family is declared: text inherits the Bootstrap stack.
Icons are Font Awesome 5 Free, weight 900.

---

## 3. Typography

| Role | Class | Size | Weight |
|---|---|---|---|
| Page title (one per screen, `h1`) | `fx-page-header__title` | 1.75rem (28px) | 700 |
| Section title (`h2`) | `fx-section-title` | 1.375rem; 1.125rem inside `fx-module-panel` | 700 |
| Sub-section title (`h3`) | `fx-section-title` inside a panel | 1.125rem | 700 |
| Tab label | `fx-tabs__tab` | 14px | 600 |
| Table head | `.fx-table thead th` | 13px | 700 |
| Body, table cell, input, button | | 13px | 400 (button 500) |
| Field label | `fx-field__label` | 13px | 500 |
| Page helper line under the title | `fx-page-header__helper` | 13px | 400, muted |
| Small text (badges, pagination summary, footer) | | 12px | 400-500 |
| Helper and error under a field | `fx-field__helper`, `fx-field__error` | 11px | 400 |

Weight rules from Harsh's reviews: page title 700, section title 700, tab 600, table head 700; button labels 700 only where Figma shows them bold (the three-column building head uses 700 at 36px).
Never bold a label by hand; totals rows use `<strong>`.

---

## 4. Page chrome

Owned by `_Layout.cshtml`, `_Breadcrumb.cshtml` and `fusion-layout.css`; a screen never draws any of it.

- Top bar: slate, 44px, amber 3px underline on the active module.
- District side menu: 220px, slate, rows 52px, active row blue with a 3px amber right bar, status dots from the legacy badge classes.
- Breadcrumb bar: white, 40px, plain text `Districts > {district} > {module} > {screen}`.
  The screen crumb is `ViewData["FxCrumb"]`; set it in every V2 page inside the flag branch.
  Use the sub nav item title for that screen, or the H1 when there is no sub nav; use `""` on home and error pages.
- Content: `.fx-content-body`, padding `0 1.25rem`, no max width, body background `#fafaf9`; panels and active tabs are white on it.
- Footer: `fx-appfooter` with an actions pill on the right.
  `@section FooterActions { ... }` replaces the default Report an Issue button; the classic layout ignores the section, so it can sit inside the V2 branch.
- `ViewData["FxMinimalChrome"] = true` drops the district menu, main menu and breadcrumb (error page only).
- Toasts: every toast renders as `fx-toast fx-alert fx-alert--{level}`, bottom right above the footer.

---

## 5. Page skeletons

Every V2 page uses the in-place pattern:

```cshtml
@{
    bool useRedesignedUi = ApplicationSettings.UseRedesignedUiLayout;
    if (useRedesignedUi) { ViewData["FxCrumb"] = "Screen Name"; }
}
<vc:message-control control-from-ui="@Model.CommonToaster"></vc:message-control>
@if (useRedesignedUi)
{
    ... V2 ...
}
else
{
... classic markup, byte for byte, not re-indented ...
}
@section Scripts { ... shared by both branches ... }
```

Rules:
- Shared locals the classic branch needs stay above the branch; V2-only locals go inside it as `var x = Model?....`.
- The first child of `fx-module__main` is `<div id="ValidationSummaryControl"></div>`: JS writes status and validation errors there.
- Root is `<div class="fx-module fx-{xx}">` where `{xx}` is the module's two-letter prefix (`si`, `as`, `sm`, `pl`, new modules pick one).
- A screen with no classic equivalent inherits a "redesigned screen" page base that redirects to the classic home when the flag is off (`SpaceInventoryRedesignedScreenBase`).

### 5.1 Module page with one main component
Reference: `AssessmentRefData.cshtml`, `SiCampusBuildingsAndRooms.cshtml`.

```cshtml
<div class="fx-module fx-xx">
    @* optional sub nav, render-mode="Static" *@
    <div class="fx-module__main">
        <div id="ValidationSummaryControl"></div>
        <div class="fx-page-header">
            <div class="fx-page-header__text">
                <h1 class="fx-page-header__title">Screen Title</h1>
            </div>
        </div>
        <div class="fx-module-panel">
            <component type="typeof(ScreenV2)" render-mode="Server" ... />
        </div>
    </div>
</div>
```

Drop the `fx-module-panel` wrapper only when the component renders its own panels or tabs.
Always render the `fx-page-header` at page level, even when the component is self-contained.

### 5.2 Summary page (header, status, counted tabs, tools)
Reference: `Plan/District/PlanSummary.cshtml`, `SpaceInventory/District/SiSummary.cshtml`.

- Not-found state: an `AlertV2` Info replaces header, tabs and panels; the sub nav and `ValidationSummaryControl` stay.
- Header: H1 left, `StatusProgressBarV2` in `fx-page-header__actions` (with `id="StatusDetails"`).
- Tab bar: `fx-module__tabbar` holding `fx-tabs` (static `data-fx-tab` buttons with `TabCountV2`) and `fx-module__tools` (secondary action links, then `div.fx-module-report` with the report menu last).
- One `fx-module-panel` per tab, ids `{xx}Tab{Name}`, all but the first carry `hidden`.
- Tab order: main tab first, then Tasks, Documents, Comments, Status History.
- Page model: `public EntityTabCounts TabCounts { get; private set; }` filled only when the flag is on and the entity exists; `includeTasks` / `includeStatusHistory` only when those tabs exist.
- Pages with a Tasks tab load `~/js/TaskComponent.js` in `Scripts`.

### 5.3 List page with a collapsed filter
See section 8, then a panel with the table (section 9).

### 5.4 Document page
Reference: `SpaceInventory/Common/UploadDocument.cshtml`, `ScheduledMaintenance/District/UploadDocument.cshtml`.

- Gate the V2 branch on the flag AND the entity type AND a parsable id, so other modules sharing the file keep the classic page.
- H1 "Manage Documents"; body `fx-module-panel` > `SiDocumentManagerV2` (or a module alias of it).
- Without a sub nav, put a secondary "Back to {Screen}" link with `fa-arrow-left` in `fx-page-header__actions`.

### 5.5 Detail or edit page
Reference: `ScheduledMaintenance/District/CreateProject.cshtml` + `AddSMSummaryComponentV2.razor`.

- Page: 5.1 shell with an H1 that follows the mode ("Add Project" / "Project Details").
- Component: `fx-module-panel` > `fx-module-panel__head` (h2 + `fx-module-panel__actions` with Save Changes) > `fx-module-form`.

### 5.6 Home and admin landing
- Home: `form` > `fx-home` with notifications, announcements, downloads and links (all V2 components), `FooterActions` with `ReportIssueComponentV2`.
- Admin landing: `fx-cardgrid fx-cardgrid--3` of `fx-linkcard fx-linkcard--icon` (navigation) and `fx-linkcard--dialog` (opens a dialog), each gated by `CheckUserPrivilege`.

### 5.7 Render modes
- `Static`: sub navs, `AlertV2`, `TabCountV2`.
- `Server`: anything interactive (canvases, report menus, dialogs, document managers, `WorkflowHistoryV2`, home widgets).
- `ServerPrerendered`: only where a legacy component requires it.

---

## 6. Header, status and tools

- `fx-page-header`: `__text` (h1 + optional `p.fx-page-header__helper`) and `__actions` (margin-left auto).
  Context such as the district name or a year goes in the helper line, never in the H1, unless Figma puts it in the title.
- Status: always the `StatusProgressBarV2` view component, never a hand-built pill.
  It shows the current status with a coloured dot and the next transitions as buttons (first filled, others outlined), 34px tall.
  Dot colours come from `StateFlagRules.GetStateFlag(entityType, statusId)`; extend that class for a new entity, never pick colours in a view.
  Pass `WhoseStatus` as the `DomainEntityTypes` constant (or the exact string the workflow API expects), the real status label, and `RenderStatus = Model.CheckUserPrivilege(entity, Change{Entity}Status)`.
- Header controls share a height of 34px: status block, menu buttons, selects, tool buttons.
- Header pickers (campus, building, year): a plain `<select class="fx-select">` filled from `ILookUpFactory`, skipping empty codes, ordered by label, auto width (`width:auto; max-width:320px; field-sizing: content`).
  A picker change that reloads the page is a page post.
- Report menu: one per screen, `MenuButtonV2 Text="Download Report" AlignRight="true"` with `MenuItemV2` items.
  Items that download directly get the `Pdf` / `Excel` icon fragment (`fx-report__icon fx-report__icon--pdf|--excel`); items that open a dialog get no icon.
  While busy the label becomes "Preparing report..." and the button is disabled.
  Placement: last item of `fx-module__tools` in a tabbed screen, otherwise in `fx-page-header__actions`.
- Three-zone head (name left, checks or filters centred, tools right): grid `minmax(140px,1fr) auto minmax(140px,1fr)`, stacking to one column under 1400px.
  Reference `fx-as-bldghead` / `fx-as-bldgrow`.

---

## 7. Tabs

Choose by host:

| Host | Use | Counts |
|---|---|---|
| Razor page | `.fx-tabs__tab[data-fx-tab="#panelId"]` buttons + `div.fx-module-panel[hidden]` panels, switched by `fusion-ui.js` | static `TabCountV2` from `EntityTabCounts` |
| Blazor component needing a toolbar or unsaved-changes guard | `TabControlV2` + `TabPage` with `IsDirty`, optional `<Tools>` | none |
| Blazor component needing counts | `TabsV2` + `TabPanelV2 Count=` | yes |

Rules:
- Add counts only where the Figma frame draws them; never on Assessment tabs.
- `TabControlV2` and `TabsV2` render only the active page: inactive tabs unmount and reload on return; use `ActivePageChanged` to push context into the newly mounted tab.
- Tab titles must be unique; do not key logic on tab text if a page reference or index is available.
- Every tab body is a `fx-module-panel` (square top-left corner joins the active tab).
- Keep the tab strip and all its panels in one file.

---

## 8. Filter bars

- Collapsed on load, always.
- Razor page (page post):

```cshtml
<form method="post" class="fx-filterbar fx-module-filter">
    <button type="button" class="fx-filterbar__toggle" aria-expanded="false" data-fx-filter>Filter {Things}</button>
    <div class="fx-filterbar__panel" hidden>
        <div class="fx-module-filter__fields">
            <label class="fx-field">
                <span class="fx-field__label">Select Campus</span>
                <look-up class="fx-select" look-type-code=@LookupTypes.Campus asp-for="CampusCode" parent-code="..."></look-up>
            </label>
            <button type="submit" class="fx-btn fx-btn--primary">Apply Filters</button>
        </div>
    </div>
</form>
```

- Placement: directly after `ValidationSummaryControl`, before the page header (Figma draws "Filter ..." above the title).
- Look (Figma component 1156-16534 "Filter Housing Insecurity", the reference for every module): no box and no background, a 1px `--fx-border` rule under the whole bar; the toggle is bold ink text with the filter icon before it and the chevron immediately after the text, never pushed to the far right.
- Expanded: all fields on one line in equal columns that fill the bar, bottoms aligned, Apply Filters at the far right end. The shared CSS in section 14 of `fusion-ui.css` lays out every filter wrapper (`fx-module-filter__fields`, `fx-pl-filter`, `fx-funds-filter`, ...) this way; a new wrapper class must be added to that list, not given its own grid.
- Checkbox in a filter row: `label.fx-check`, sized to its content.
- Blazor filter: `FilterBarV2 Title="Filter ..." ShowActions="false"` with `SelectFieldV2` fields and a `ButtonV2` "Apply Filters"; keep pending values separate and run the dirty check on apply.
- Keep any "Out of total N" count next to list filters.
- Default campus or district is the first by name.

---

## 9. Tables

Skeleton:

```razor
<div class="fx-table-wrap">
    <table class="fx-table fx-table--editable fx-xx-things" data-fx-sort-managed>
        <thead><tr>
            <SortHeaderV2 Column="name" Sort="sort" OnSorted="StateHasChanged">Name</SortHeaderV2>
            <SortHeaderV2 Column="cost" Sort="sort" OnSorted="StateHasChanged" CssClass="fx-num">Total Cost</SortHeaderV2>
            <th>Actions</th>
        </tr></thead>
        <tbody>
            @if (!rows.Any()) { <tr><td colspan="3" class="fx-muted-note">No things found</td></tr> }
            @foreach (var r in sort.Apply(rows, keys)) { <tr @key="r">...</tr> }
        </tbody>
    </table>
</div>
```

- Base: `fx-table-wrap` > `fx-table`; add `fx-table--editable` when cells hold inputs, `fx-table--summary` for a row-header matrix with `is-current` on the current column.
- Sorting:
  - Blazor: `SortHeaderV2` + one `TableSortV2` + a static key dictionary (`TableSortV2.Text`, `TableSortV2.Number`), applied on header click, never on every render; the table carries `data-fx-sort-managed` so the JS sorter stays out.
  - Razor view component: `th.fx-table__sortable[data-fx-sort="text|number|date"]` and let `fusion-ui.js` sort; pin "new" rows with `data-fx-sort-pinned`.
  - Default sort via `sort.Toggle("col")` in `OnInitialized`.
  - Free-text and input columns stay unsortable.
- Numbers: `fx-num` on both `th` and `td`; money through `FormulaHelper` formatting.
- Actions column: header "Actions"; actions are links (`<a href="#" @onclick=... @onclick:preventDefault>`), several links in a flex row of underlined blue links (`fx-as-rowactions` pattern); completed state is muted text; no permission is `<span class="fx-muted-note">N/A</span>`.
- Row-owned dialogs render their own trigger link inside the actions cell.
- Inputs in cells: `fx-input fx-input--sm`, `fx-select fx-select--sm`, only where the frame draws an input; a value the frame draws as plain text (for example the Priority number in reorder mode) stays plain text even if the classic screen had an input. Inside a module, read-only inputs in tables are white with a solid border and ink text (Assessment rule, the preferred look for new modules).
- Read-only and disabled inputs everywhere show ink text, never the muted grey; only deliberately locked values (the Planning enrollment grid's earlier years) stay muted.
- Short number columns that are not money (Priority, rank, counts) are centred, header and cells (`fx-table__center`); money stays right-aligned.
- Warning in a cell: `fx-xx-warnfield` wrapper with an absolute red triangle icon and a `title`.
- Editable rows: always-editable grids, or a view/edit toggle (`Edit` / `Done`) where new rows open in edit mode.
- Totals: last `tbody` row, `<strong>` labels, `fx-num` cells, muted background, excluded from sorting.
- Selected row: `tr.is-selected` with muted background and a 3px amber inset on the last cell.
- Long lists: no pagination in module lists; use a scroll container with sticky headers (`thead th { position: sticky; top: 0; z-index: 1 }`, and the rule must also target `th.fx-table__sortable` because that class sets `position: relative`).
- The parent owns `<tr @key>`; row components render cells.
- Wide tables must fit their wrap: after adding a control to a cell (a select, an input), check `table.scrollWidth <= wrap.clientWidth` at the test viewport; give the control a fixed narrow width (`width: 6rem; min-width: 0`) and trim the module's cell padding before accepting a horizontal scrollbar.
  A short number column the frame centres (Score) uses `fx-table__center`, as do checkbox columns.
- A select in a cell that may hold "nobody" / "none" starts with an empty option and shows blank for that state; never default it to the first lookup item, because the next Save would store it.
- When a frame contradicts a shared rule that carries `!important` (for example `.fx-num` right-aligns numbers to beat Bootstrap's `.text-left`), give the module's cells their own class (`fx-xx-table__money`) and style that; never add a second `!important`, and never change the shared rule for one module.

---

## 10. Forms

- Grid: `fx-module-form` (6 columns, bordered card) with `__full` (6), `__half` (3), `__third` (2), `__sixth` (1).
  `--quarters` switches to 4 columns with `__wide` spanning 3; do not mix the 6-column widths into `--quarters`.
  `--plain` removes the border and padding (inside modals or an existing panel).
  Below 992px it becomes 2 columns.
- Field: `fx-field` > `span.fx-field__label` + control + optional `fx-field__helper` / `fx-field__error`.
  Wrap native inputs in `<label class="fx-field">`; wrap composite or classic controls in `<div class="fx-field">`.
  Classic input controls take `InputCssClass="fx-input" | "fx-select" | "fx-textarea"`.
- Required: `fx-field--required` (red asterisk after the label); mark every field the API requires.
- Validation: `ValidationSummaryComponentV2` (the shared error modal: title "Your request failed", warning icon, intro line, bullet list of the messages, Close; same `ErrorList` / `Show` / `CloseEventCallback` as the classic box) for server errors, placed where the classic box was; prefer `.fx-field.is-invalid` + `fx-field__error` for field errors in new forms.
- Save placement: top right in `fx-module-panel__head > fx-module-panel__actions`, secondary actions first, primary "Save Changes" last; long tables may repeat it in `fx-module-panel__foot`; one placement per screen otherwise.
- Permission-gated save: `SaveButtonComponent` with `ShowIcon="false"`, `ButtonLabel="Save Changes"`, `cssClass="fx-btn fx-btn--primary"`, `ResourceName`, `ResourceCode`.
  Back: `GoBackComponent` with `ButtonClass="fx-btn fx-btn--secondary"` and `IsDirty`.
  Unguarded actions: `ButtonV2`.
- Unsaved changes: `ConfirmUnsavedChanges(IsDirty)` before any in-app switch; editable canvases report `fxSetUnsavedChanges(IsDirty)` from `OnAfterRenderAsync` only when it changes.
- Delete: skip the confirm for unsaved new rows; otherwise `ConfirmDelete()`.
- Rich text: `RichTextV2` (HTML value, sanitise on output).
- Multi-select: `MultiSelectV2` (pills, search, select all) or a `CheckBoxV2` group when all options should stay visible.
- Percent input: input followed by a "%" suffix in a flex row (`fx-sm-pct`).
- No Bootstrap grid (`row`, `col-*`) inside V2 forms.

---

## 11. Dialogs

```razor
<ModalV2 @ref="dialog" Title="Building Summary Report" Icon="" IsLarge="true" CloseOnBackdrop="false" OnClose="Close">
    <ChildContent>
        <ToastComponent />
        <ValidationSummaryComponentV2 ErrorList="ErrorList" Show="ShowError" />
        <div class="fx-module-form"> ...fields... </div>
    </ChildContent>
    <Footer>
        <ButtonV2 Variant="FxButtonVariant.Primary" OnClick="Generate" IsDisabled="@busy">@(busy ? "Generating..." : "Generate Report")</ButtonV2>
        <ButtonV2 Variant="FxButtonVariant.Secondary" OnClick="CloseAsync">Cancel</ButtonV2>
    </Footer>
</ModalV2>
```

- Always `Icon=""` (the default is a warning triangle); keep an icon only for genuine warnings or errors.
- `CloseOnBackdrop="false"` for any dialog with input.
- Size: default for confirmations and small forms, `IsLarge` for report, filter, upload and add forms, `IsExtraLarge` for tables and pickers.
- Footer: primary first (left), Cancel or Close secondary last (pushed right); use a `<Footer>` rather than `PrimaryText` whenever validation may keep the dialog open.
- Read-only dialogs: `SecondaryText="Close"`, no primary.
- A dialog that holds a tall table is a flex column capped at `calc(100vh - 6rem)` (body and its wrapper flex, the table wrap takes the rest and scrolls alone with a sticky head), so the header and footer keep their place as the classic `modal-dialog-scrollable` did; see `.fx-pl-spend__dialog`. Never a guessed `max-height` on the table wrap.
- Validation errors inside a dialog open the shared `ValidationSummaryComponentV2` modal over it; never the classic top-of-dialog box in V2 markup.
- A V2 dialog inherits the classic dialog's base, exposes `public async Task OpenAsync(args) { await ShowAsync(args); await dialog.ShowAsync(); }` and passes `OnClose="Close"` so the base resets.
  For slow loads show first, then load behind a "Loading......" note.
  Callers keep their own V2-typed `@ref` because the classic `ShowAsync` is not virtual.
- Report dialogs: bordered `fx-module-form`, field order Report Format, Campus, filters, Sort By; footer Generate Report / Cancel.
- Upload dialogs: `FileUploadV2` (call `Clear()` after each upload), template link above the drop zone, `h3.fx-section-title--ruled` headings.
- Confirm delete: `ModalV2 PrimaryVariant="FxButtonVariant.Danger" PrimaryText="Yes, Delete" SecondaryText="Don't Delete"` per the Figma "Are you sure - Delete" modal (current code still uses native `confirm()` through `ConfirmDelete`).

---

## 12. Documents, comments, tasks, history

- Documents tab (summary screens): Figma Planning Documents frame (415-20951) draws an "Upload Documents" drop zone followed by an "Edit Documents" table (Author, Date, Filename link, Title, Comment, with Add Title / Add Comment / Save changes per row).
  Build it with `DocumentManagerV2` (through `SiDocumentManagerV2` for entity documents), in the tab itself, whenever the classic app lets the user manage that entity's documents (the same gate the classic upload page had, for example the entity's Upload documents task).
  Fall back to the read-only `vc:document-list-v2` only when the user may not manage documents.
- Comments (frame 415-21706): `vc:comments-v2` inside `#CommentsArea`, with `<input type="hidden" id="_CurrentEntityId">` in the Comments panel. Author bold; "New" as plain text in the Date column (no badge); bold "Add new comment" / "View or edit comment" labels above the boxes; Add Comment and Save changes left-aligned under the box.
- Tasks (frame 415-20196): `vc:tasks-for-entity-v2` inside `#TaskArea`. Every task label is a link; "Required" bold, "Optional" plain; Deadline with a green dot; the Change Status column is always present and lists the task's transitions as links ("In progress", "Done").
- Status history: `WorkflowHistoryV2 ForEntity=...` (Server); show `DigitalSignatureStatusBar` above it only when the old signing flow is on.

---

## 13. States

- One paint: a screen shows its loading note until every lookup, list and count it needs has arrived (`Task.WhenAll` in the component or the page model), then renders everything at once. A select, button or panel that appears after the rest is a defect. Child controls that fetch their own lookups (`RegularDropDownWithId`, `RegularDropDownWithoutCascade`) are replaced by plain `fx-select` elements bound to lists the parent loaded.
- Status history is a "Status History" tab with a count (`WorkflowHistoryV2` + `TabCountV2`), as on the plan summaries, never a link that opens a modal.

- Loading: `<div class="fx-muted-note">Loading......</div>`.
- Empty table: a `colspan` row with `fx-muted-note` text; empty list without table: `<p class="fx-muted-note">`.
- Waiting for a selection: `<div class="fx-muted-note">Select a building to see its rooms.</div>`.
- Not found (page level): `AlertV2` Info, reusing the classic sentence verbatim.
- Persistent warning in content: `AlertV2 Level="FxMessageLevel.Warning"`.
- Errors and success: `ProcessResponse` (toast + `ErrorList`), `HandleError` for exceptions (logs `Unhandled error in <Component>`); every component that toasts includes a `ToastComponent`, including every dialog body.
- Busy buttons: disable and swap the label ("Saving...", "Generating...", "Uploading...", "Preparing report..."); no spinners added in V2 code.

---

## 14. Wording and capitalisation

- Figma's exact text and capitalisation always win ("Welcome center", not "Welcome Center", when Figma says so).
- Without Figma: Title Case for H1, section titles, tabs, field labels, column heads, buttons, menu items, dialog titles; acronyms upper case (ASF, OGSF, MEP, FCI).
- Standard labels:

| Purpose | Text |
|---|---|
| Filter toggle | Filter {Plural noun} |
| Filter field | Select {Thing} |
| Filter submit | Apply Filters |
| Save | Save Changes |
| Report menu | Download Report |
| Report dialog primary | Generate Report |
| Dialog secondary | Cancel (editable) / Close (read-only) |
| Document action | Manage Documents |
| Back link | Back to {Screen} |
| Row actions column | Actions |
| Create | Create {Thing} / Add {Thing} |

- No trailing punctuation on buttons; alert messages and notes are sentences.
- Keep classic business wording for messages (not-found text, confirmations) unless Figma rewrites it.

---

## 15. Drift in the code base: do not copy

1. Pages that never set `FxCrumb` (several Scheduled Maintenance pages): always set it.
2. Bare `fx-module` without a module prefix class (Scheduled Maintenance): always add `fx-{xx}`.
3. Empty state rendered after the header while the canvas still renders (`AssessmentCycleMain`): the alert replaces everything.
4. Screens without a page-level H1 (several Assessment and SI pages): always render `fx-page-header`.
5. `StatusProgressBarV2` with `CurrentStatus = ""` or `RenderStatus = true`: pass the label and a privilege check.
6. A legacy Bootstrap report dialog inside a V2 tool slot (Planning drop 1 interim): replace with a `MenuButtonV2` report component.
7. Tab strip split between a Blazor canvas and the page (Scheduled Maintenance): keep tabs and panels in one file.
8. Module-prefixed classes reused across modules (`fx-as-report__icon` in SM, `fx-as-rowactions` as a generic): promote to a generic class before reusing.
9. Duplicate Save buttons in tab tools and the panel (SI canvas): one placement per screen.
10. Bootstrap grid inside V2 forms (`AddSMSummaryComponentV2`, `SmChangeRequestOverviewV2`).
11. Hand-rolled sortable headers without `aria-sort` (SM project lists): use `SortHeaderV2`.
12. Label drift ("Commands" vs "Actions", "Apply filter" vs "Apply Filters", "Please select ..." labels): use section 14.
13. Duplicate element ids on admin cards and copy-pasted script names: give ids and handlers module-specific names.
14. Doc comments and usage headers in new files: near-zero comments (one short "why" where not obvious).
15. `RegularDropDownWithoutCascade` in page headers or filter bars: use a plain select or `SelectFieldV2`.

---

## 16. Known component bugs: work around them

1. `RegularDropDownWithoutCascade` raises `SelectedCodeChanged` during init and may pick item 0 or an empty-code entry: resolve defaults in `OnInitializedAsync`, render the picker only once the value is set, do the first load in `OnAfterRenderAsync` behind an `initialLoadDone` flag, ignore empty or unchanged picks.
2. `CheckBoxV2 IsRadio` reports false when a radio is selected: do not use `IsRadio`.
3. `ButtonV2` defaults `PreventDefault=true`: a submit button needs `PreventDefault="false"`.
4. `ModalV2 PrimaryText` closes after `OnPrimary` even when validation fails: use a `<Footer>`.
5. `FileUploadV2` passes all files picked so far in multi mode: call `Clear()` after each upload; its `Accept` check is loose, validate on the server; pass a matching `maxAllowedSize` to `OpenReadStream`.
6. `PaginationV2` ignores a reset to the same `CurrentPage` value: change its `@key` to force a reset.
7. `DataTableV2` with in-memory sort sorts only the items passed: sort the full list before paging, or set `SortInMemory="false"`.
8. `TabControl.SetDefault(Pages.Count)` throws (off-by-one).
9. `CustomBaseForComponent.ShowLoadingMessage` defaults to true: make sure a path clears it.
10. `AlertV2` with `OnDismiss` does not hide itself: the caller removes it.
11. Native `confirm()` is used for delete and unsaved-change prompts: UI tests must stub `window.confirm`.

---

## 17. Checklist for a screen designed without a frame

1. Name the source used (section 1 step) in the drop report.
2. Pick the skeleton from section 5 and copy its structure, not just its look.
3. One H1, set `FxCrumb`, root `fx-module fx-{xx}`, `ValidationSummaryControl` first.
4. Status through `StatusProgressBarV2`, report menu through `MenuButtonV2` "Download Report", filters collapsed.
5. Tables per section 9 (sortable, `fx-num`, Actions links, empty row), forms per section 10, dialogs per section 11.
6. Every classic action, filter, report, dialog, permission gate and validation is present (functional parity) even if no design shows it.
7. Labels per section 14; capitalisation consistent within the screen.
8. All controls in a header or tool row are 34px.
9. New CSS only in the module's numbered section of `fusion-ui.css`, every selector starting `.fx-`, tokens instead of hex values, no inline styles, `!important` only with a comment naming the legacy rule it beats.
10. Nothing from section 15 copied; section 16 workarounds applied where the component is used.
