# Tilewise design system

Tilewise uses the native macOS look of the **Macloving Mac UI** profile (owner decision, 2026-11-21:
"we will stick to macOS native look"). It replaces the earlier "Drafting Table" look (IBM Plex fonts, paper and
ink palette, drawn glyphs), which `docs/design-review/` still shows for the record.

Every view takes its colours, type, spacing and shapes from `Sources/Tilewise/Design/`; no literal colours,
fonts or sizes in views.

## Main window profile

```
+------------------------------------------------------+
| o o o  translucent window material                   |
|         +------------------------------------------+ |
| sidebar | Title / subtitle        [group] [action] | |
|         |                                          | |
|         |  opaque rounded container: the screen    | |
| status  |                                          | |
|         +------------------------------------------+ |
+------------------------------------------------------+
```

| Element | Value | Where |
|---|---|---|
| Window | `.windowStyle(.hiddenTitleBar)`, `WindowMaterial` (`.sidebar`, `.behindWindow`, follows active state) | `TilewiseApp`, `MainWindow` |
| Sidebar | 228 pt, fixed, always visible, no toggle (`CommandGroup(replacing: .sidebar) {}`), drawn with a `ScrollView` | `MainWindow.Sidebar` |
| Sidebar content | starts 46 pt from the top, 12 pt sides; rows 28 pt, 8 pt corners, 14 pt symbols in an 18 pt column, 8 pt gap; headings 11 pt semibold secondary | `SidebarRow`, `SidebarHeading` |
| Sidebar sections | Zones, Shortcuts, Snapping, Apps, General (⌘1–⌘5); then Displays, each opening the zone editor on that display with its zone count; the permission card pinned at the bottom | `Sidebar` |
| Container | `controlBackgroundColor`, 12 pt continuous corners, 12 pt margin top/right/bottom, shadow black 2 % r5 y1 | `MainWindow` |
| Top bar | first thing in each screen: title (13 pt semibold) and subtitle (11 pt secondary), then the controls; 14 pt top and sides, 10 pt bottom; controls 36 pt capsules, 10 pt apart | `TopBar`, `ScreenPage` |
| Glass | only the top bar controls (`BarGroup`, one `GlassEffectContainer`), a screen's single main action (`.glassProminent`, capsule: New Zone, Add App), the selected sidebar row and the sidebar card. Never on panels inside the container | `Glass`, `mainActionStyle()` |
| Inspector | the zone editor's right panel: one flat panel, `quaternaryLabelColor` at about 60 %, 18 pt corners, 264 pt wide, 10 pt gutter from the drawing, width reserved in the layout | `ZoneInspector` |

Settings rows sit in grouped cards (`SettingsGroup`, `SettingRow`, `RowDivider`): title leading, control
trailing, 12 pt row insets, readable width 720 pt. Controls are native: switches, segmented pickers, steppers,
pop-up pickers, bordered buttons.

## Colour

System colours and the person's accent colour (`Palette`, `DesignSystem.swift`). Nothing is tinted.

| Role | Colour |
|---|---|
| `container` | `controlBackgroundColor` |
| `card` | `quaternaryLabelColor` × 0.6: grouped cards |
| `panel` | `quaternaryLabelColor` × 0.6: the inspector |
| `field` | `quaternaryLabelColor` × 0.8: the shortcut recorder, the drawing's display |
| `primary` / `secondary` / `tertiary` | label colours |
| `separator` / `hairline` | `separatorColor` (hairline × 0.7, grid lines) |
| `accent` / `accentWash` | `controlAccentColor` (wash × 0.14): the selected zone, recording a shortcut, the drag preview |
| `hover` | `quaternaryLabelColor` |
| `good` / `warning` / `problem` | `systemGreen` / `systemOrange` / `systemRed` |

The × factors multiply the system colour's own alpha per appearance (`faded`); `withAlphaComponent` would
replace it.

## Type

The system font in four sizes only, scaled by View › Bigger Text (`TextRole`, `.tw(_:)`):

| Size | Roles |
|---|---|
| 11 pt | caption, section heading (semibold), measurements and key caps (monospaced digits) |
| 13 pt | body, body strong (semibold), labels |
| 15 pt | heading |
| 22 pt | title (rare) |

## Symbols

SF Symbols by role (`Glyph`): the same role always uses the same symbol. The small position drawings next to
shortcuts and zones (`PositionDiagram`) stay: they show exactly where a window goes, which no symbol does.

## The zone drawing and the drag preview

- Display: a rounded well, menu bar and Dock areas shaded, grid lines in `hairline`.
- Zones: rounded rectangles on the container colour; the selected zone in the accent colour with round handles.
- Drag preview over the real screen (`SnapOverlay`): a rounded shape in the accent colour with a thin halo and a
  capsule label with the size; zones shown dashed while the zone key is held.

## Onboarding

The shared `MaclovingOnboarding` template in its `.native` style, with the app's real icon. The two
illustrations use the same roles as the window. Owner review of the pages is needed before the next release.

## Checking the look

`--offscreen-shots <dir>` (Debug) renders every screen in light and dark at the default and minimum sizes, the
states that change layout, the drag preview, the onboarding pages and the listing shots, without activating the
app or showing a window. Offscreen rendering can't draw Liquid Glass or the behind-window material, so it turns
glass into plain fills; check the real glass on screen.
