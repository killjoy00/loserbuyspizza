#!/usr/bin/env bash
# Every automatic check that needs Godot, a few at a time. Prints only failures and one line per test.
# Usage: tools/tests/run.sh /path/to/godot            all of them, about a minute
#        tools/tests/run.sh /path/to/godot leaving    just the ones with "leaving" in the name
set -euo pipefail
cd "$(dirname "$0")/../.."
export GODOT="$1"
export ONLY="${2:-}"
export LOGS="$(mktemp -d)"
trap 'rm -rf "$LOGS"' EXIT

run_one() {
	local log="$LOGS/${*// /_}"
	mkdir "$log.home" # its own settings file, away from yours and from the other tests
	local scene=(res://tools/tests/runner.tscn -- "$@")
	[ "$1" = smoke ] && scene=(res://tools/smoke/smoke.tscn)
	local status=0
	HOME="$log.home" XDG_DATA_HOME="$log.home" timeout 300 "$GODOT" --headless --fixed-fps 60 --path . "${scene[@]}" >"$log" 2>&1 || status=$?
	# Godot exits 0 on script errors
	if [ $status -ne 0 ] || grep -qE "SCRIPT ERROR|Parse Error" "$log"; then
		echo "FAIL $* (exit $status)"
		grep -E -A3 "^ *FAIL|SCRIPT ERROR|Parse Error" "$log" | grep -v "joy_names\|get_joy_" | head -30
		return 1
	fi
	[ "$1" = smoke ] && echo "ok   smoke: $(grep -c ^ok "$log") checks" || grep ^ok "$log"
}
export -f run_one

list() { # slowest first, so the last few seconds are not spent waiting for one of them
	printf '%s\n' smoke "full_match 8 3 0" "full_match 5 3 1" "full_match 2 5 1" full_match awards menus settings_file regressions game_mix text_size
	for dir in minigames/[0-9]*/; do
		local idx=$((10#$(basename "$dir" | cut -d_ -f1)))
		echo "random_play $idx"
		echo "leaving $idx"
		echo "text_size $idx"
	done
}

"$GODOT" --headless --import --quit >"$LOGS/import" 2>&1 || { cat "$LOGS/import"; exit 1; }
list | grep -F -- "$ONLY" | xargs -P "$(nproc)" -I{} bash -c 'run_one $1' _ {} || { echo "Some tests failed."; exit 1; }
