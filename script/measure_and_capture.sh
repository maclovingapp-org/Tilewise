#!/usr/bin/env bash
# Final visual pass and performance numbers. Opens Tilewise's own windows and registers its shortcuts, so it
# runs under the shared screen lock.
#   1. Debug --snapshots into docs/design-review (every tab, preview, onboarding, light and dark)
#   2. The real window in light and dark, captured by window ID (screencapture -l)
#   3. Release build: cold launch time, idle CPU and memory over 30 seconds
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Optional hook: a shared screen lock (maintainer setup). Set SCREEN_LOCK="" or leave it missing to skip.
LOCK="${SCREEN_LOCK-$ROOT/../.parallel-build/screen-lock.sh}"
DERIVED="$HOME/Library/Developer/Xcode/DerivedData/Tilewise-local/Build/Products"
OUT="$ROOT/docs/design-review"
PERF="$ROOT/docs/qa/performance-$(date +%Y-%m-%d).md"
cd "$ROOT"
# TILEWISE_LOCK_HELD=1: the caller already holds the screen lock (one hold for several scripts).
if [[ -z "${TILEWISE_LOCK_HELD:-}" && -n "$LOCK" && -x "$LOCK" ]]; then
  "$LOCK" acquire Tilewise
  trap '"$LOCK" release Tilewise; pkill -x Tilewise || true' EXIT
else
  trap 'pkill -x Tilewise || true' EXIT
fi
pkill -x Tilewise || true

echo "==> Snapshots"
"$DERIVED/Debug/Tilewise.app/Contents/MacOS/Tilewise" --snapshots "$OUT" >/dev/null 2>&1

echo "==> Real window"
window_id() {
  swift -e 'import CoreGraphics
let l = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as! [[String: Any]]
// The largest ordinary Tilewise window: the main window, not an alert in front of it.
let own = l.filter { ($0["kCGWindowOwnerName"] as? String) == "Tilewise" && ($0["kCGWindowLayer"] as? Int) == 0 }
func area(_ w: [String: Any]) -> Double { let b = w["kCGWindowBounds"] as? [String: Double] ?? [:]; return (b["Width"] ?? 0) * (b["Height"] ?? 0) }
if let w = own.max(by: { area($0) < area($1) }) { print(w["kCGWindowNumber"]!) }' 2>/dev/null
}
for mode in light dark; do
  "$DERIVED/Debug/Tilewise.app/Contents/MacOS/Tilewise" --fixture --open-window --tab zones --appearance "$mode" >/dev/null 2>&1 &
  sleep 4
  ID="$(window_id || true)"
  if [[ -n "$ID" ]]; then screencapture -x -o -l "$ID" "$OUT/real-window-$mode.png" || echo "screencapture failed (Screen Recording not allowed?)"; fi
  pkill -x Tilewise || true
  sleep 1
done

echo "==> Release: launch time, idle CPU, memory"
mkdir -p docs/qa
REL="$DERIVED/Release/Tilewise.app/Contents/MacOS/Tilewise"
"$REL" -MaclovingOnboardingShownVersion 1 >/dev/null 2>&1 &
PID=$!
sleep 12
LAUNCH="$(/usr/bin/log show --last 1m --style compact --predicate "subsystem == \"com.macloving.tilewise\" AND processID == $PID" 2>/dev/null | grep -o 'started, [0-9]* ms' | head -1)"
SAMPLES="$(top -l 7 -s 5 -pid "$PID" -stats cpu,mem | awk '/^[0-9.]+ +[0-9]/ {print $1, $2}' | tail -6)"
CPU="$(echo "$SAMPLES" | awk '{s+=$1; n++} END {if (n) printf "%.2f", s/n}')"
MEM="$(echo "$SAMPLES" | tail -1 | awk '{print $2}')"
kill "$PID" || true
{
  echo "# Tilewise performance, $(date '+%Y-%m-%d %H:%M')"
  echo
  echo "Release build, $(sysctl -n machdep.cpu.brand_string), $(($(sysctl -n hw.memsize) / 1073741824)) GB. Measured while 25 build sessions shared this Mac."
  echo
  echo "- Cold launch to ready (process start to shortcuts registered and menu bar item up): ${LAUNCH:-not found in the log}"
  echo "- Idle CPU, average of six 5-second samples after launch: ${CPU}%"
  echo "- Memory (top MEM, last sample): ${MEM}"
  echo "- Per-sample CPU and memory:"
  echo "$SAMPLES" | sed 's/^/  - /'
} > "$PERF"
cat "$PERF"
