<p align="center">
  <a href="https://macloving.app/apps/tilewise"><img src="docs/icon.png" width="128" height="128" alt="Tilewise app icon"></a>
</p>

<h1 align="center">Tilewise for Mac</h1>

<p align="center"><strong>Put any window on a half, a third, a quarter or a zone you draw, with one shortcut or one drag.</strong></p>

<p align="center">
  <img alt="macOS: 26+" src="https://img.shields.io/badge/macOS-26%2B-1f6feb">
  <img alt="Mac: Apple silicon" src="https://img.shields.io/badge/Mac-Apple%20silicon-444">
  <img alt="License: GPL-3.0" src="https://img.shields.io/badge/License-GPL--3.0-2ea043">
  <img alt="Price: Free" src="https://img.shields.io/badge/Price-Free-8957e5">
</p>

<p align="center">
  <a href="https://macloving.app/download/tilewise"><strong>Download</strong></a> ·
  <a href="https://macloving.app/apps/tilewise">Website</a> ·
  <a href="#features">Features</a> ·
  <a href="#questions">Questions</a> ·
  <a href="https://macloving.app/support">Support</a>
</p>

A menu bar window tiler: shortcuts and drag to snap for halves, thirds and quarters, plus named zones you draw for each display.

<!-- screenshot: docs/screenshot-light.png and docs/screenshot-dark.png go here once they exist -->

## What it does

Tilewise lives in the menu bar and puts windows where you want them. Press a shortcut, or drag a window to an edge or corner of the screen, and it snaps to a half, a third, a quarter or the full screen. Press a halves or quarters shortcut again to step through a half, a third and two thirds.

For layouts the presets don't cover, draw your own named zones on a grid for each display and give each one a shortcut. Hold Shift while dragging to see the zones and drop a window on one. You can also tell Tilewise to leave an app alone, or to open every new window of an app in a zone.

Use it to:

- Arrange two or three windows side by side in a second
- Keep the same layout on each display, every day
- Stop resizing windows by hand

## Features

- **Shortcuts for every position:** Halves, quarters, thirds, two thirds, maximise, almost maximise, centre, restore and next or previous display. Control-Option with the arrow keys and numbers by default; record or clear any of them.
- **Press again to resize:** Pressing a halves or quarters shortcut again steps the window through a half, a third and two thirds.
- **Drag to snap:** Drag a window to the left or right edge for a half, a corner for a quarter, the top to maximise, or the bottom for a third. An outline shows where it will land before you let go.
- **Your own zones:** Draw named zones on a grid for each display, give each a shortcut, and hold a key while dragging to drop a window on one. Zones come back when a display reconnects.
- **App rules:** Leave an app's windows alone, or open every new window of an app in a chosen zone.
- **Gaps:** Space between windows and at the screen edges, from 0 to 64 points.
- **Restore:** Put a window back where it was before Tilewise moved it, by shortcut or by dragging it away.
- **Clear shortcut conflicts:** When a shortcut is taken, Tilewise says by what: another Tilewise shortcut, a macOS keyboard shortcut, a common app shortcut or another app.

## Install

1. [Download Tilewise](https://macloving.app/download/tilewise) from macloving.app.
2. Open the disk image and drag Tilewise to Applications.
3. Open it. Tilewise checks macloving.app for updates and installs them when you agree.

The download is signed and notarized by Apple. It's free, with no Macloving account.

## Requirements

- macOS 26 or later
- A Mac with Apple silicon
- Needs the Accessibility permission to move other apps' windows.
- macOS's own edge tiling also acts on dragged windows; Tilewise's Snapping settings explain how to turn it off.

### Permissions

| Permission | Why |
| --- | --- |
| Accessibility | Asked on the second welcome page, and again from the menu or settings until it's allowed. Tilewise uses it to move and resize other apps' windows and reads only where windows are and how big they are. Without it the app still opens and explains what is missing. |

## Privacy

- **Network:** Only to macloving.app, for update checks and the support page.
- **Your data:** Your zones, shortcuts, gaps and app rules stay in one settings file on your Mac. Logs never record window titles, document names or keystrokes. No account is needed.

Read the full [privacy policy](https://macloving.app/privacy).

## Questions

### Does Tilewise need Input Monitoring or Screen Recording?

No. Shortcuts use standard system hot keys, and drags are noticed with a mouse monitor. The only permission is Accessibility.

### A dragged window snaps, then changes size again. Why?

macOS's own tiling is on and acts after Tilewise. Turn off "Drag windows to screen edges to tile" in System Settings, Desktop & Dock, Windows. The Snapping tab has a button that opens it.

### Why doesn't a window fill its half exactly?

Some apps have a minimum size or resize in steps. Tilewise places them against the right edge and leaves them there instead of fighting the app.

### What happens to full-screen windows?

Tilewise leaves them alone on purpose.

## Build from source

You need Xcode 27 or later.

```bash
git clone https://github.com/maclovingapp-org/Tilewise.git
cd Tilewise
open Tilewise.xcodeproj
```

Pick the **Tilewise** scheme, choose your own team under Signing & Capabilities, and press Run.

[docs/DEVELOPMENT.md](docs/DEVELOPMENT.md) explains how the code is laid out and tested.

## Help and contributing

- Found a bug or have an idea? [Open an issue](https://github.com/maclovingapp-org/Tilewise/issues).
- Want to send a change? Read [CONTRIBUTING.md](CONTRIBUTING.md) first.
- Found a security problem? Please report it privately. [SECURITY.md](SECURITY.md) explains how.

## More free Mac apps from Macloving

- [BrowserPick](https://github.com/maclovingapp-org/BrowserPick): The right browser for every link.
- [Clonewell](https://github.com/maclovingapp-org/Clonewell): Keeps a complete, verified copy of your Mac on another disk, up to date on a schedule and simple to restore.
- [Crossmount](https://github.com/maclovingapp-org/Crossmount): Read and write Windows and Linux disks on your Mac, right in Finder.
- [Edgehop](https://github.com/maclovingapp-org/Edgehop): Use one keyboard and mouse for your Mac and the PC beside it, moving the pointer across the shared screen edge.

See [all apps](https://macloving.app/apps).

## License

Tilewise is released under the [GPL-3.0 license](LICENSE). Third-party parts keep their own licenses.

The Macloving and Tilewise names, logos and icons are not covered by that license. Please use your own if you publish a changed version.

© 2026 Macloving, a Space Cherries LLC product.
