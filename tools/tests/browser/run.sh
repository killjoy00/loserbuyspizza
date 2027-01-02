#!/usr/bin/env bash
# Exports a test build for the web and plays it in Chromium with simulated pads, a keyboard and a mouse.
# Needs Node with Playwright, and Godot's web export template. Takes about two minutes.
# Usage: tools/tests/browser/run.sh /path/to/godot [part of a test's name]
# Set SHOTS to a folder to get a screenshot of every failure.
set -euo pipefail
cd "$(dirname "$0")/../../.."
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
export BUILD="$work/web"
mkdir "$work/project" "$BUILD"
[ -z "${SHOTS:-}" ] || mkdir -p "$SHOTS"

# The real project with reporter.tscn as its first scene. Normal exports leave tools/ out.
git ls-files -co --exclude-standard | tar cf - -T - | tar xf - -C "$work/project"
sed -i 's|^run/main_scene=.*|run/main_scene="res://tools/tests/browser/reporter.tscn"|' "$work/project/project.godot"
sed -i 's|^exclude_filter=.*|exclude_filter="docs/*"|' "$work/project/export_presets.cfg"
"$1" --headless --path "$work/project" --import --quit >"$work/log" 2>&1 || { cat "$work/log"; exit 1; }
"$1" --headless --path "$work/project" --export-release Web "$BUILD/index.html" >"$work/log" 2>&1 || { cat "$work/log"; exit 1; }
[ -s "$BUILD/index.wasm" ] && ! grep -qE "SCRIPT ERROR|Parse Error" "$work/log" || { cat "$work/log"; exit 1; }

ls tools/tests/browser/*.test.js | grep -F -- "${2:-}" | xargs -P 3 -n 1 node || { echo "Some browser tests failed."; exit 1; }
