# Trackpad and single-tap review

Development build, 2026-12-17. This targeted source review covers the title bar, toolbar preferences, panel tabs and dividers. Direct touchscreen delivery depends on the macOS input driver and needs a device test.

## Changes

- The app no longer monitors secondary clicks across the top 52 points of the window. Keep window movement and system gestures under macOS control.
- Settings → Toolbar owns button visibility, order, labels, menu bar visibility and icon colors. Configuration → Toolbar Settings opens this section. The arrows move among visible commands. Compact windows can still group secondary commands in the overflow menu.
- Restore visibility using the saved order to distinguish new commands from intentionally hidden commands. Reset Layout preserves icon colors.
- Select a panel tab and use the ellipsis next to New Tab for the same commands as the secondary-click menu. The active tab also exposes Close when enabled. Previous and Next remain available without horizontal scrolling.

## Remaining precision gestures

| Surface | Current interaction | Follow-up |
| --- | --- | --- |
| File column divider, NSResizableDividerView | Drag to size, double-click for auto-fit where provided | Expose width presets and auto-fit in a tappable header menu. |
| Panel divider, ResettableSplitView | Drag to size, double-click or Option-click to restore equal panels | Add single-tap split presets. |
| Tab close, TabItemView | Small 16-point target on active or hovered tabs | Use the new tab actions menu as an alternative. Check narrow panels and large text on hardware. |

## Manual regression checks

1. Drag the title bar, double-tap it and secondary-click blank space and commands. No custom editor should appear.
2. Open Settings, search for a command, hide it, move its neighbors and restart. Verify the order and hidden state. Check that the last visible command cannot be hidden.
3. At minimum window width expand Icon Colors. Verify color selection, hex entry, cancellation of layout reset and keyboard focus.
4. With secondary click disabled, select a tab in each panel and open its actions. Verify the path, duplication and close actions target that panel.
