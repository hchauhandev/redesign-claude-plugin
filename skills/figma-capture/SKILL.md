---
name: figma-capture
description: Capture every frame of a module's section in the FUSION Figma file through Claude in Chrome into a local cache (PNG per frame plus frames.json with node ids), so redesign and testing compare against local images instead of reloading Figma. Use at the start of a module redesign, when a frame is missing from the cache, or when the user says the Figma changed.
argument-hint: <Module> [figma-url] [--refresh]
---

# Figma capture to local cache

The FUSION file belongs to the client's enterprise org: there is no connector and no personal access token.
Claude in Chrome with the user's signed-in (view-only) Figma session is the only reader.
Every frame is captured once and reused from disk.

## Inputs

- Module name: the section name in the file (for example `Planning`, `Assessment`, `Space Inventory`).
- Figma URL: default `https://www.figma.com/design/EVQfLvFMAcPRl3ZOwXt2sQ/FUSION?node-id=0-1`, page `v. 20260628`.
  A dev-mode link (`&m=dev`) is fine; if its Inspect panel shows values for a selected layer, record font size, weight and colour for the header, tabs and table head in `frames.json`.
- Cache folder: `<Fusion2 repo>/.claude/redesign/<module-slug>/figma/`.

## Output

```
figma/
  frames.json              [{ "id": "415-7680", "name": "Planning DU - Projects", "file": "415-7680-projects.png", "crops": ["415-7680-projects-top.png"], "capturedAt": "...", "notes": "" }]
  415-7680-projects.png    whole frame
  415-7680-projects-top.png  top third at higher zoom (header, tabs, first rows) for reading small text
```

Also list the section's component frames (purple layer icons, for example "Filter Housing Insecurity", "Distribute Enrollment Tabs") with their ids; capture them like frames, including both the collapsed and the expanded state when the component draws both.
Capture is complete only when every frame and component frame in the section has a file; never hand over a cache with a "not cached yet" entry. The tab frames (Tasks, Documents, Comments, History) are the ones most often missed, and the screens built from guesses were the ones the developer rejected.

Wide frames: the right side of a 2000px frame sits under the Properties panel. Pan with the hand tool (bottom toolbar) by dragging the canvas, then zoom the visible part; save each part as a crop (`<id>-<name>-left.png`, `-right.png`).
Finding a component's id: expand the section in the Layers panel, find the row's position with `getBoundingClientRect()` through `javascript_tool`, click it once, and read `node-id` from the tab URL a few seconds later.

## Procedure

1. Load the Chrome tools in one ToolSearch call (`tabs_context_mcp`, `tabs_create_mcp`, `navigate`, `computer`, `javascript_tool`, `browser_batch`, `tabs_close_mcp`).
   Call `tabs_context_mcp` with `createIfEmpty`; if the first navigation lands on `chrome://`, create a tab with `tabs_create_mcp` and navigate again.
2. Open the file URL and wait about 40 seconds (four 10-second waits in one batch); Figma needs it.
3. Collect frame names: run `[...document.querySelectorAll('[data-testid*="layer-row"], [class*="object_row"]')].map(r => r.innerText.trim())` after expanding the module's section row in the Layers panel (click the caret at x about 76 on that row).
4. Collect node ids one frame at a time: click the frame's layer row, wait 5 seconds, then read the id from the tab URL in the tool result's tab context (`node-id=415-7680`).
   One click per batch: the URL lags behind fast clicks and a burst of clicks can freeze the Figma tab.
   Confirm the selected name by zooming on the Properties panel title (region about x 1290-1523, y 85-115).
5. For each frame id not already in `frames.json` (or every id with `--refresh`):
   - Navigate to `...?node-id=<id>`, wait 40-50 seconds, take a 0.4-scale screenshot to see where the frame sits (Figma zooms to fit it).
   - Dismiss the "You can only view and comment" toast (its close X, bottom centre) so it does not cover the frame.
   - Capture the frame with the `zoom` action on its bounding box, `save_to_disk: true`, scale 0.8; then a second `zoom` of the top third for the crop.
   - Copy the saved images from the tool-results folder into the cache with the file names above and add the entry to `frames.json`.
6. Close the tabs you opened.

## Gotchas

- Keyboard shortcuts never reach the canvas; zoom with the zoom menu (top right percentage) if needed.
- Zoom below about 4 percent leaves tiles unrendered; navigating by node id avoids the need.
- Screenshots time out when the Chrome window is in the background: ask the user to keep the Chrome window visible during capture.
- The in-app Browser pane cannot load Figma; only Claude in Chrome works.
- Export is disabled on the file: screenshots are the only image source; do not try the export menu.

## Report

Return the frame table (id, name, file) and any frame that could not be captured, with the reason.
