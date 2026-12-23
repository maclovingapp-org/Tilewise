# Working on Tilewise

## What it does

- **Shortcuts** for the left, right, top and bottom halves, the four quarters, the first, centre and last
  third, the first and last two thirds, maximise, almost maximise, centre, restore, and the next or previous
  display. Defaults: Control-Option with the arrows (halves), 1 to 4 (quarters), 5 to 7 (thirds), 8 and 9 (two
  thirds), Return (maximise; with Shift: almost), C (centre), Delete (restore); Control-Option-Command with
  the left and right arrows for the displays. Every shortcut can be recorded again or cleared, and conflicts
  are explained: another Tilewise shortcut, a macOS shortcut from Keyboard settings, a shortcut nearly every
  app uses, or one another app has registered.
- **Cycling.** Pressing a halves or quarters shortcut again steps through a half, a third and two thirds.
- **Restore** puts a window back where it was before Tilewise first moved it.
- **Drag to snap.** Drag a window to the left or right edge for a half, a corner for a quarter, the top for
  maximise, the bottom for a third (by where along the edge you let go). A rounded outline in the accent colour
  and the size shows where it will land. A key can be required so it never fires by accident. Dragging a
  window Tilewise placed gives it back its earlier size.
- **Zones.** Draw named zones on a grid for each display, give each a shortcut, and hold Shift (or another key)
  while dragging to see them and drop a window on one. Zones belong to a display and come back when it
  reconnects.
- **Gaps** between windows and at the screen edges, 0 to 64 points.
- **App rules.** Leave an app's windows alone, or open every new window of an app in a zone.
- Works across displays of different sizes and scales, with the notch, the Dock on any side, Stage Manager,
  and Spaces. Full-screen windows are left alone.

## Architecture

```
Package.swift          TilewiseCore (Foundation + CoreGraphics), TilewiseFixture, TilewiseQA, tests
Sources/TilewiseCore   Pure logic, unit tested
  Geometry.swift       ScreenSpace: the one AppKit ⇄ Accessibility coordinate conversion
  Display.swift        Displays and their order (next/previous display)
  TileAction.swift     Positions, their areas, the cycle sizes; TileTarget (a position or a zone)
  Layout.swift         Frames with gaps, centre, almost maximise, proportional moves, the one correction
  WindowMemory.swift   Cycling, restore records, drag-away size
  SnapRegions.swift    Edges and corners for drag to snap
  Zones.swift          Zones on a grid, per display
  Shortcuts.swift      Key combinations, key names, defaults, conflict rules
  Settings.swift       Settings, app rules, the versioned settings file
  TilePlanner.swift    Where a window goes for a shortcut, a drag or a rule
Sources/Tilewise       The app (Xcode target from project.yml)
  App/                 Entry point, menu bar menu, app menus, the composition root (AppModel), undo
  Engine/              AXWindow (Accessibility), WindowMover (set, read back, correct once), WindowEngine,
                       DragSnapController (global mouse monitor), SnapOverlay (preview panel), AppRuleObserver
  Services/            Accessibility status, displays, settings storage, Carbon hot keys, open at login
  Design/              Tokens, controls and glyphs (docs/design-system.md)
  Views/               The window: Zones, Shortcuts, Snapping, Apps, General; onboarding
  Support/             Logging, fixture data, Debug-only snapshots and QA channel
Sources/TilewiseFixture  QA windows with a minimum size, resize steps, or a fixed size
Sources/TilewiseQA       The acceptance journeys against the running app (script/qa.sh)
```

How a shortcut becomes a move: Carbon delivers the hot key → `WindowEngine.perform` takes the frontmost app's
focused window (skipping full-screen, minimised and non-document windows, and apps the person told Tilewise to
leave alone) → `TilePlanner` works out the frame from the current displays (read fresh, so the Dock and menu
bar are always right), gaps and what Tilewise remembers about the window → `WindowMover` sets size, position,
size, reads the frame back, and corrects the position once if the app kept a minimum size or resize steps.
For Chromium and Electron apps it turns `AXEnhancedUserInterface` off during the move (it makes them animate
every resize) and back on after.

Drag to snap: a global monitor sees mouse-down and drags. Nothing happens on a plain click. On the first drag
event Tilewise looks up the window under the pointer, watches its frame for a few events to tell a move from a
resize or a drag inside the window, and only then shows the preview and places the window on release.

## Permissions

One: Accessibility. Shortcuts use Carbon hot keys (no permission); drags use a mouse monitor (no Input
Monitoring). Not sandboxed, because the App Sandbox blocks the Accessibility API. Details in
[docs/Permissions.md](Permissions.md).

If Accessibility is turned off while Tilewise runs, the menu bar icon gets a dot, the menu and the window say
what is missing, shortcuts and drags do nothing, and everything starts again by itself when it is turned back
on. Zones, shortcuts and rules are kept.

## Data

- Settings: `~/Library/Application Support/com.macloving.tilewise/Settings.json`, versioned JSON, written
  atomically shortly after each change and at quit. A damaged file is moved aside
  (`Settings-damaged-<date>.json`) and reported; a file from a newer Tilewise is left untouched and changes are
  not saved until you update.
- Preferences (text size, onboarding shown, beta updates): `defaults read com.macloving.tilewise`.
- Logs: `log stream --predicate 'subsystem == "com.macloving.tilewise"'`. They show actions, bundle identifiers,
  sizes and timings, never window titles or keystrokes.

## Building

In short: `./script/build_and_run.sh`, `./script/test.sh`, `./script/qa.sh`.

## Troubleshooting

- **Shortcuts do nothing.** Check the menu bar menu: if it says Tilewise needs Accessibility, turn Tilewise on
  in System Settings › Privacy & Security › Accessibility. A rebuilt or moved copy may need turning off and on
  again there.
- **A shortcut is marked as taken.** Another app registered it first. Record a different one, or change it in
  that app.
- **A window doesn't fill its half exactly.** Some apps have a minimum size or resize in steps (Terminal resizes
  by character cells). Tilewise places them against the edge they were meant for and leaves it there.
- **A dragged window snaps, then jumps to a different size.** macOS's own tiling is on and acts after Tilewise.
  Turn off "Drag windows to screen edges to tile" in System Settings › Desktop & Dock › Windows (the Snapping
  tab says so and opens it).
- **Drag to snap never fires.** Check Snapping › Only while holding: with a key chosen, hold it while dragging.
- **Nothing happens on a full-screen window.** On purpose: full-screen windows are left alone.
- **Zones are missing.** Zones belong to the display they were drawn on. A disconnected display's zones stay in
  the list, marked "Not connected", and work again when it returns.
