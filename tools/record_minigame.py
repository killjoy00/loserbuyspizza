#!/usr/bin/env python3
"""Record a deterministic 720p gameplay clip of any minigame via Godot 4.3 Movie Maker.

Usage:
  python3 tools/record_minigame.py 5 --players 6 --duration 14 --out /tmp/last_float.mp4
"""

from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def find_godot() -> str:
    for candidate in [
        os.environ.get("GODOT_BIN", ""),
        "/tmp/godot/Godot_v4.3-stable_linux.x86_64",
        shutil.which("godot4") or "",
        shutil.which("godot") or "",
    ]:
        if candidate and Path(candidate).exists():
            return candidate
    raise SystemExit("Godot 4 binary not found. Set GODOT_BIN or install godot4.")


def main() -> None:
    parser = argparse.ArgumentParser(description="Record a 720p gameplay clip for a minigame.")
    parser.add_argument("catalog_idx", type=int, help="Catalog index (e.g. 5 for Last Float!)")
    parser.add_argument("--players", type=int, default=6, help="Number of bot players (2-8)")
    parser.add_argument("--duration", type=int, default=14, help="Gameplay duration in seconds")
    parser.add_argument("--fps", type=int, default=30, help="Recording FPS")
    parser.add_argument("--out", required=True, help="Output MP4 file path")
    args = parser.parse_args()

    godot_bin = find_godot()
    runner_gd = ROOT / "_tmp_record_runner.gd"
    runner_tscn = ROOT / "_tmp_record_runner.tscn"
    raw_avi = Path(tempfile.gettempdir()) / f"lbp_rec_{args.catalog_idx}.avi"
    out_mp4 = Path(args.out).resolve()
    out_mp4.parent.mkdir(parents=True, exist_ok=True)

    # Total clip: 2.6s intro + duration + 1.0s post-hold + 2.2s standings
    total_sec = args.duration + 6
    total_frames = total_sec * args.fps

    runner_gd.write_text(
        f'''extends Control
const MAIN_SCENE: PackedScene = preload("res://scenes/main.tscn")
var _started := false

func _ready() -> void:
\tset_anchors_preset(Control.PRESET_FULL_RECT)
\tadd_child(MAIN_SCENE.instantiate())

func _process(_delta: float) -> void:
\tif _started:
\t\treturn
\t_started = true
\tSessionManager.reset_seats()
\tSessionManager.start_new_match()
\tvar picks := ["bolt", "chill", "spike", "ace", "diva", "gus", "chip", "vex"]
\tfor i in range({args.players}):
\t\tvar sidx := SessionManager.add_bot_seat()
\t\tif sidx >= 0:
\t\t\tSessionManager.set_seat_character(sidx, picks[i % picks.size()])
\t\t\tSessionManager.set_seat_ready(sidx, true)
\tvar meta := MinigameRegistry.get_by_idx({args.catalog_idx})
\tif meta:
\t\tmeta.duration_sec = {args.duration}
\t\tSessionManager.is_single_minigame_mode = true
\t\tSessionManager.current_round_number = 1
\t\tSessionManager.current_minigame = meta
\tSceneRouter.go_to("gameplay", "stamp")
''',
        encoding="utf-8",
    )
    runner_tscn.write_text(
        '[gd_scene load_steps=2 format=3]\n\n'
        '[ext_resource type="Script" path="res://_tmp_record_runner.gd" id="1_script"]\n\n'
        '[node name="RecordRunner" type="Control"]\n'
        'layout_mode = 3\nanchors_preset = 15\nanchor_right = 1.0\nanchor_bottom = 1.0\n'
        'grow_horizontal = 2\ngrow_vertical = 2\nscript = ExtResource("1_script")\n',
        encoding="utf-8",
    )

    try:
        env = os.environ.copy()
        env["LIBGL_ALWAYS_SOFTWARE"] = "1"
        cmd = [
            "xvfb-run", "-a", "-s", "-screen 0 1280x720x24",
            godot_bin, "--path", str(ROOT),
            "--rendering-driver", "opengl3",
            "--audio-driver", "Dummy",
            "--resolution", "1280x720",
            "--write-movie", str(raw_avi),
            "--fixed-fps", str(args.fps),
            "--quit-after", str(total_frames),
            "res://_tmp_record_runner.tscn",
        ]
        subprocess.run(cmd, env=env, check=True)
        subprocess.run(
            [
                "ffmpeg", "-y", "-i", str(raw_avi),
                "-c:v", "libx264", "-preset", "fast", "-crf", "21",
                "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                str(out_mp4),
            ],
            check=True,
        )
        print(f"Saved gameplay clip -> {out_mp4}")
    finally:
        runner_gd.unlink(missing_ok=True)
        runner_tscn.unlink(missing_ok=True)
        raw_avi.unlink(missing_ok=True)


if __name__ == "__main__":
    main()
