#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/../.."
engine="${GODOT_BIN:-godot}"
run() {
  local log
  log=$(mktemp)
  if ! timeout 180 "$engine" "$@" >"$log" 2>&1; then cat "$log"; rm "$log"; return 1; fi
  cat "$log"
  if grep -Eq 'SCRIPT ERROR|^ERROR:' "$log"; then rm "$log"; return 1; fi
  rm "$log"
}
run --headless --path . --editor --import --quit
for test in tests/*_smoke.gd; do run --headless --path . --script "$test"; done
