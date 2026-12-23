#!/usr/bin/env bash
# Builds Tilewise with Xcode, copies the real .app bundle to dist/, and launches it.
#
#   ./script/build_and_run.sh              Debug build, stop a running Tilewise, launch the new one
#   ./script/build_and_run.sh --release    Release configuration (arm64, Hardened Runtime, no Debug tools)
#   ./script/build_and_run.sh --fixture    Debug, launched with sample displays and zones (never your settings)
#   ./script/build_and_run.sh --no-launch  build and copy only
#
# Heavy builds go through the shared build-slot script when it exists (25 Macloving apps build on this Mac).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
APP_NAME="Tilewise"
BUNDLE_ID="com.macloving.tilewise"
CONFIG="Debug"
LAUNCH=1
ARGS=()
for arg in "$@"; do
  case "$arg" in
    --release) CONFIG="Release" ;;
    --fixture) ARGS+=("--fixture" "--open-window") ;;
    --no-launch) LAUNCH=0 ;;
    -h|--help) sed -n '2,9p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "error: unknown option '$arg'" >&2; exit 64 ;;
  esac
done

DERIVED="$HOME/Library/Developer/Xcode/DerivedData/Tilewise-local"   # never on the SMB drive
DIST="$ROOT/dist"
LOG="$DIST/build.log"
# Optional hook: a shared build slot (maintainer setup). Unset or missing: run directly.
mkdir -p "$DIST"

run() { if [[ -n "$SLOT" && -x "$SLOT" ]]; then "$SLOT" "$APP_NAME" -- "$@"; else "$@"; fi; }

echo "==> Building $APP_NAME ($CONFIG)"
if ! run xcodebuild build -project "$ROOT/$APP_NAME.xcodeproj" -scheme "$APP_NAME" -configuration "$CONFIG" \
    -destination "platform=macOS" -derivedDataPath "$DERIVED" -allowProvisioningUpdates >"$LOG" 2>&1; then
  grep -E "error:" "$LOG" | sort -u | head -30 >&2 || tail -30 "$LOG" >&2
  echo "error: build failed (log: $LOG)" >&2
  exit 1
fi
if grep -qE "^/.*Sources/.*warning:" "$LOG"; then
  echo "warnings:" >&2
  grep -E "^/.*Sources/.*warning:" "$LOG" | sort -u >&2
fi

if [[ "$LAUNCH" == 1 ]] && pgrep -x "$APP_NAME" >/dev/null; then
  echo "==> Stopping the running $APP_NAME"
  osascript -e "tell application id \"$BUNDLE_ID\" to quit" >/dev/null 2>&1 || true
  for _ in $(seq 1 25); do pgrep -x "$APP_NAME" >/dev/null || break; sleep 0.2; done
  pkill -x "$APP_NAME" || true
fi

rm -rf "$DIST/$APP_NAME.app"
ditto "$DERIVED/Build/Products/$CONFIG/$APP_NAME.app" "$DIST/$APP_NAME.app"
codesign --verify --deep --strict "$DIST/$APP_NAME.app"
echo "Built $DIST/$APP_NAME.app ($(lipo -archs "$DIST/$APP_NAME.app/Contents/MacOS/$APP_NAME"))"

[[ "$LAUNCH" == 1 ]] || exit 0
echo "==> Launching"
if [[ ${#ARGS[@]} -gt 0 ]]; then open -n "$DIST/$APP_NAME.app" --args "${ARGS[@]}"; else open -n "$DIST/$APP_NAME.app"; fi
