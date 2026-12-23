#!/usr/bin/env bash
# Runs Tilewise's acceptance journeys against the real app: shortcuts on Finder, Safari, Terminal, an Electron
# app and the QA fixture windows, drag to snap, zones and the Dock on another side.
#
# It drives the mouse, keyboard and windows, so it waits for the shared screen lock (the owner away from the
# Mac, no other session driving the screen) and releases it afterwards. Tilewise runs from this shell, so it
# uses the Accessibility permission of the app this shell runs in.
#
#   ./script/qa.sh            build, wait for the lock, run, write docs/qa/acceptance-<date>.md
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Optional hook: a shared screen lock (maintainer setup). Set SCREEN_LOCK="" or leave it missing to skip.
LOCK="${SCREEN_LOCK-$ROOT/../.parallel-build/screen-lock.sh}"
# Optional hook: a shared build slot (maintainer setup). Unset or missing: run directly.
SCRATCH="$HOME/Library/Developer/Xcode/DerivedData/Tilewise-local/spm"
run() { if [[ -n "$SLOT" && -x "$SLOT" ]]; then "$SLOT" Tilewise -- "$@"; else "$@"; fi; }
cd "$ROOT"

run swift build --scratch-path "$SCRATCH" --product TilewiseFixture
run swift build --scratch-path "$SCRATCH" --product TilewiseQA
"$ROOT/script/build_and_run.sh" --no-launch
BIN="$(swift build --scratch-path "$SCRATCH" --show-bin-path)"

# The fixture as a real app bundle, so macOS can bring it forward like any app.
FIXTURE_APP="$ROOT/dist/TilewiseFixture.app"
rm -rf "$FIXTURE_APP"
mkdir -p "$FIXTURE_APP/Contents/MacOS"
cp "$BIN/TilewiseFixture" "$FIXTURE_APP/Contents/MacOS/TilewiseFixture"
cat > "$FIXTURE_APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleExecutable</key><string>TilewiseFixture</string>
  <key>CFBundleIdentifier</key><string>com.macloving.tilewise.fixture</string>
  <key>CFBundleName</key><string>Tilewise Fixture</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict></plist>
PLIST
codesign --force --sign - "$FIXTURE_APP" >/dev/null

mkdir -p docs/qa
REPORT="$ROOT/docs/qa/acceptance-$(date +%Y-%m-%d).md"
# TILEWISE_LOCK_HELD=1: the caller already holds the screen lock (one hold for several scripts).
if [[ -z "${TILEWISE_LOCK_HELD:-}" && -n "$LOCK" && -x "$LOCK" ]]; then
  "$LOCK" acquire Tilewise
  trap '"$LOCK" release Tilewise' EXIT
fi
pkill -x Tilewise || true
"$BIN/TilewiseQA" --app "$ROOT/dist/Tilewise.app" --fixture "$FIXTURE_APP" --report "$REPORT"
