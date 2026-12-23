#!/usr/bin/env bash
# Runs Tilewise's unit tests (TilewiseCore, Swift Testing) and checks that the app builds without warnings.
#
#   ./script/test.sh           core tests + Debug app build
#   ./script/test.sh --core    core tests only (fast, headless)
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# Optional hook: a shared build slot (maintainer setup). Unset or missing: run directly.
run() { if [[ -n "$SLOT" && -x "$SLOT" ]]; then "$SLOT" Tilewise -- "$@"; else "$@"; fi; }
SCRATCH="$HOME/Library/Developer/Xcode/DerivedData/Tilewise-local/spm"
cd "$ROOT"

echo "==> TilewiseCore tests"
run swift test --scratch-path "$SCRATCH" 2>&1 | tee "$SCRATCH-test.log" | grep -E "✘|Test run with" || true
grep -q "Test run with .* passed" "$SCRATCH-test.log" || { echo "error: tests failed" >&2; exit 1; }

[[ "${1:-}" == "--core" ]] && exit 0
echo "==> App build (Debug)"
"$ROOT/script/build_and_run.sh" --no-launch
