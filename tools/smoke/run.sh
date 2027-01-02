#!/usr/bin/env bash
# Plays every built game headless with bots at its min and max headcount.
# Godot's own import/export exits 0 on script errors, so CI relies on this to catch them.
# Usage: tools/smoke/run.sh /path/to/godot
set -euo pipefail
cd "$(dirname "$0")/../.."
log="$(mktemp)"
trap 'rm -f "$log"' EXIT
"$1" --headless --import --quit
timeout 300 "$1" --headless --path . res://tools/smoke/smoke.tscn 2>&1 | tee "$log"
if grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
	echo "Smoke test hit script errors."
	exit 1
fi
