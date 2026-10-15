# Implementation patterns

How V2 code is written in Fusion2. Read with design-rules.md (what it should look like); this file is how to build it.

## Repository facts

- ASP.NET Core Razor Pages plus Blazor Server, .NET 10, solution `Fusion2.sln`.
- Web app project: `FusionWebApp`. Blazor components: `FusionRazorComponents`. View components: `Fusion2.CoreFoundation.Project/Controls` with views in `FusionWebApp/Pages/Shared/Components`. DTOs and enums: `Fusion2.CoreFoundation.Infrastructure`.
- The redesign is gated by one flag, `ApplicationSettings.UseRedesignedUiLayout`, bound from the `ApplicationSettings` configuration section at startup. There is no query-string override; the environment variable `ApplicationSettings__UseRedesignedUiLayout` overrides it per process (the fusion-app runner uses this for the classic instance).
- Redesign CSS lives in one file, `FusionWebApp/wwwroot/css/redesign/fusion-ui.css`. Chrome CSS lives in `fusion-layout.css` and is not touched by module work.
- Common V2 controls live in `FusionRazorComponents/RazorCommonControls/V2`, namespace `FusionRazorComponents.RazorCommonControls.V2`. Helpers for class names are in `FxTypes.cs` (`FxCss`, `FxLevel`, `FxSize`, `FxButtonVariant`, `FxMessageLevel`); `FxCss` is internal to the Razor component assembly, so `.cshtml` pages write the `fx-` classes by hand.
- Build through the fusion-app runner (`restart` rebuilds the web app into the run folder); never build into the default `bin` folders, which Visual Studio may lock.
- Razor views and CSS are served with runtime compilation from the worktree's `FusionWebApp` folder, so `.cshtml` and `.css` edits show without a restart. C# and `.razor` changes need `fusion-app restart`.
- Test instances: redesigned https://127.0.0.1:46340, classic https://127.0.0.1:46341, on the runner's own APIs (46161, 46366, 46391, 46374, 46377). Visual Studio owns 17161 and 443xx (44339 is its web app); never use them.


## Patterns

### Components

- A redesigned Blazor component is a sibling file with the `V2` suffix next to the classic one: `XxxV2.razor` beside `Xxx.razor`, same folder, same namespace.
- `@inherits XxxBase` when a code-behind base exists. `@inherits Xxx` (the classic razor component) when a base holds a `@ref` typed to the classic component, so the V2 instance satisfies that reference.
- A row or dialog with no base inherits `CustomBaseForComponent` to get `CheckUserPrivilege`, `ConfirmDelete`, `ConfirmUnsavedChanges`, `ProcessResponse`, `HandleError`, `sessionManager`, `JSRuntime` and `Logger`.
- Classic dialogs bind `ShowAsync` to BlazoredModal and the method is not virtual. The V2 dialog keeps its own V2-typed `@ref` in the caller and exposes `OpenAsync(...)`, which calls the base `ShowAsync` to set fields and then `dialog.ShowAsync()` on its `ModalV2`. Pass `OnClose="Close"` so the base reset runs.
- View components are subclassed, `XxxV2ViewComponent : XxxViewComponent`, with the view in `Pages/Shared/Components/XxxV2/Default.cshtml`. The page calls `Component.InvokeAsync("XxxV2", ...)` inside the flag branch.
- Reusable markup inside one component goes in a `RenderFragment` in `@code`: `private RenderFragment Filters => __builder => { ...markup... };`.
- Sorting: `SortHeaderV2` plus `TableSortV2` (`Toggle`, `Apply`, `Number`, `Text`), applied on header click, never on every render.
- Tabs: `TabControlV2` with `TabPage`. Only the active page renders, so lazy loading is free and counts for other tabs are not known. Only the Space Inventory home tabs carry count badges; add `TabCountV2` counts only where the Figma frame draws them.
- Document screens: a C# class deriving `SiDocumentManagerV2` (see `AssessmentDocumentManagerV2.cs`) rendered from the page with `<component type="typeof(...)" param-ForEntityId=...>`.
- File dialogs: `FileUploadControlV2` (`AsButton` parameter), `FileUploadV2`, `FileUploadedListControlV2`, `LegacyFileListControlV2`.
- Report menus: `MenuButtonV2` with `MenuItemV2` items, the `Pdf` and `Excel` icon fragments with `fx-report__icon--pdf` and `fx-report__icon--excel`, one Download Report menu per screen, placed in the tab tools or the page header actions.
- Report dialogs: `ModalV2` with `Icon=""`, `IsLarge` or `IsExtraLarge`, fields in `fx-module-form` with `fx-field`, `fx-field__label`, `fx-module-form__half` or `__third`, footer with Generate and Cancel `ButtonV2`.
- Check box groups replace `MultipleSelectCheckBoxes` and `LookUpAsCheckBoxList` with a small `CheckBoxV2` group component that takes the lookup type or items, the selected list and an `OnToggled` callback.
- Status: the page header action area invokes `StatusProgressBarV2`. Its dot colours come from `StateFlagRules.GetStateFlag(entityType, statusId)`; extend that class if the module's entity is missing, never hand-pick colours in a view.
- Sub navigation, only when the module's Figma frames draw one (Assessment and Space Inventory do, Planning does not): a `SubNavV2`-based `<Module>SubNavV2` listing the module's screens with an `Active` enum value, resolving any id it needs itself so every entry shows on every screen, rendered `render-mode="Static"`.
- Pages set `ViewData["FxCrumb"]` for the last breadcrumb and use `@section FooterActions` for footer buttons.
- New common control only when nothing in `RazorCommonControls/V2` fits. A new common control gets an entry in the `/dev/components` gallery.

### Blazor gotchas already paid for

- `RegularDropDownWithoutCascade` raises `SelectedCodeChanged` with item 0 during its own initialisation, and lookups can contain an entry with an empty `Code`. Resolve the default in `OnInitializedAsync`, render the picker only once the value is set, ignore empty or unchanged picks, and do the first data load in `OnAfterRenderAsync` behind an `initialLoadDone` flag rather than keying on `firstRender`.
- A plain `<select class="fx-select">` fed from `ILookUpFactory` is preferred over the dropdown component for header pickers.
- `@ref` children are null during `OnInitializedAsync` and inside callbacks a child raises from its own initialisation, and the parent's own async lookups may not have finished yet either. Apply form defaults that need a child (`ProjectPhaseAndFundingYear`, `BuildingLookUp`) from `OnAfterRenderAsync` once the child exists and every lookup the defaults read is loaded, guarded by a `defaultsApplied` flag (see `ProjectCreateComponentV2`). A cached lookup makes the race appear only on some loads, so load the page twice when testing.
- `WebApiClient.GetAsync` swallows any failed API call and throws `ArgumentNullException: Value cannot be null (Parameter 'value')` from `JsonConvert.DeserializeObject(null)`. That exception means an API call failed (service down, frozen by a debugger break, or an error status); check `fusion-app status` and the API's log before suspecting the screen.
- Page permissions live in the session and are loaded by the activity handlers (`ChangeActivityWithQueryParameters*`). After a restart, opening a deep page by URL can fail in `SecurityController.FindResourceInResourceList` with `ArgumentNullException (Parameter 'source')`; open it through its normal link first.
- `HandleError` in `CustomBaseForComponent` logs `Unhandled error in <Component>`; read it with `fusion-app logs -Name web -Grep "Unhandled error"` when a screen shows the generic error toast.
- API URL helpers: `apiClientHelper.CreateRequestUri(ServiceApiEnum.XxxApiUrl, "path", apiClientHelper.GetQueryString(query))`, then `GetAsync<ResponseDto<T>>` or `PostAsync<TResult, TBody>`.
- Entity counts for tab badges: `EntityTabCounts.GetAsync(apiClientHelper, entityId, includeTasks, includeStatusHistory)` in the page model, behind the flag.

### CSS

- One file, `fusion-ui.css`. Design tokens are `--fx-*`. Class names are BEM, `fx-block__element--modifier`, and every new selector starts with `.fx-`.
- Generic module layout classes (`fx-module`, `fx-module__main`, `fx-module__tabbar`, `fx-module__tools`, `fx-module-panel`, `fx-module-form`, `fx-page-header`, `fx-page-header__title`, `fx-page-header__actions`, `fx-section-title`, `fx-tabs`, `fx-table`, `fx-input`, `fx-select`, `fx-btn`, `fx-statusactions`) already exist. Reuse them. Promote a class to the generic section only when a second module needs it.
- Module-specific rules go in a new numbered section at the end of the file with a module prefix, for example `fx-pl-*` for Planning or `fx-pr-*` for Projects, the way Assessment uses `fx-as-*` and Space Inventory uses `fx-si-*`.
- `!important` only with a comment explaining which legacy rule it beats.
- Weights are global: page title 700 at 1.75rem, section title 700, tab 600, table head 700, button labels 700 where Figma shows them bold.
- Sticky table headers: `.fx-table th.fx-table__sortable` sets `position: relative`, so a sticky rule must also target `th.fx-table__sortable` or sortable columns will not stick.
- Read-only inputs inside tables are white with a solid border and ink text (see the `.fx-as .fx-table .fx-input[readonly]` rule) rather than the grey dashed legacy look.
- Header controls share a height: the status badge, menu buttons and selects in a header or tab bar line up at 34px.
- Three-column header rows (name left, checks or filters centred, tools right) use a grid with `minmax(140px, 1fr) auto minmax(140px, 1fr)` and stack under 1400px.


### Phase 0 recipe

Run these before writing the audit, with the module's folder names substituted. Treat the output as a starting point and read the files it points at.

```bash
# pages, their routes and whether they are gated yet
find FusionWebApp/Pages/<ModuleFolder> -name "*.cshtml" | sort
grep -rln "UseRedesignedUiLayout" FusionWebApp/Pages/<ModuleFolder>

# Blazor components and view components the pages use
grep -rhoE 'typeof\([A-Za-z0-9_]+\)|<vc:[a-z0-9-]+' FusionWebApp/Pages/<ModuleFolder> | sort | uniq -c | sort -rn

# where those components live, and which already have a V2 sibling
find FusionRazorComponents -name "<Component>.razor" -not -path "*/bin/*" -not -path "*/obj/*"
find FusionRazorComponents -name "<Component>V2.razor" -not -path "*/bin/*" -not -path "*/obj/*"
ls FusionWebApp/Pages/Shared/Components | grep V2

# entity types, resources, activity codes and status colours
grep -n "<Module>" Fusion2.CoreFoundation.Infrastructure/Enums/DomainEntityTypes.cs
grep -n "<Module>" Fusion2.CoreFoundation.Infrastructure/Enums/ResourceCodes.cs
grep -n "<Module>" Fusion2.CoreFoundation.Infrastructure/ActivityCodeMapping.cs
grep -n "<Module>" Fusion2.CoreFoundation.Infrastructure/StateFlagRules.cs
```

