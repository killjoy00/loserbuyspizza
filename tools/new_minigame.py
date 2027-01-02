#!/usr/bin/env python3
"""Scaffold a Godot 4 minigame folder from data/minigames.json.

Usage:
  python3 tools/new_minigame.py 5          # Scaffolds #5 (005_last_float)
  python3 tools/new_minigame.py last_float # Scaffolds by slug
  python3 tools/new_minigame.py --list     # Lists all games and statuses
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
MANIFEST_PATH = ROOT / "data" / "minigames.json"
MINIGAMES_DIR = ROOT / "minigames"


def load_manifest() -> dict:
    return json.loads(MANIFEST_PATH.read_text(encoding="utf-8"))


def save_manifest(data: dict) -> None:
    MANIFEST_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def find_game(minigames: list[dict], target: str) -> dict | None:
    if target.isdigit():
        idx = int(target)
        for item in minigames:
            if item["catalog_idx"] == idx or idx in item.get("aliases", []):
                return item
    slug = target.lower().strip()
    for item in minigames:
        if item["slug"] == slug or item["folder"] == slug:
            return item
    return None


def scaffold_game(game: dict, force: bool = False) -> Path:
    folder = MINIGAMES_DIR / game["folder"]
    folder.mkdir(parents=True, exist_ok=True)

    slug = game["slug"]
    script_path = folder / f"{slug}.gd"
    scene_path = folder / f"{slug}.tscn"
    res_script_path = f"res://minigames/{game['folder']}/{slug}.gd"

    if (script_path.exists() or scene_path.exists()) and not force:
        raise FileExistsError(f"{folder} already exists (pass --force to overwrite)")

    class_pascal = "".join(part.capitalize() for part in slug.split("_"))
    gd_code = f'''extends MinigameBase
class_name Minigame{class_pascal}
## #{game["catalog_idx"]} {game["title"]}
## Format: {game["format"]} | Genre: {game["genre"]} | Players: {game["player_counts"]} | Duration: {game["duration_sec"]}s
## Rule: {game["rule"]}
## Playtest note: {game["playtest_note"]}

var _rigs: Dictionary = {{}}
var _movers: Dictionary = {{}}


func _on_minigame_setup() -> void:
\tz_index = ArenaController.Z_FLOOR
\t_rigs.clear()
\t_movers.clear()
\tvar arena: Rect2 = ArenaController.playable_rect(get_viewport_rect().size)
\tvar spawn_points := ArenaController.ring_spawns(arena.get_center(), minf(arena.size.x, arena.size.y) * 0.3, active_seats.size())
\tfor i in range(active_seats.size()):
\t\tvar seat: Dictionary = active_seats[i]
\t\tvar seat_idx: int = int(seat["seat_index"])
\t\tvar rig: CharacterRig = spawn_character_rig(seat, spawn_points[i])
\t\trig.visual_scale = 0.96
\t\trig.z_index = ArenaController.character_z(rig.position.y)
\t\t_rigs[seat_idx] = rig
\t\t_movers[seat_idx] = TopdownMover.new()


func _on_seat_leaving(seat_index: int) -> void:
\t_movers.erase(seat_index)


func _on_minigame_start() -> void:
\tpass


func _on_minigame_tick(delta: float) -> void:
\tvar arena: Rect2 = ArenaController.playable_rect(get_viewport_rect().size)
\tfor seat in active_seats:
\t\tvar seat_idx: int = int(seat["seat_index"])
\t\tvar rig: CharacterRig = _rigs.get(seat_idx)
\t\tvar mover: TopdownMover = _movers.get(seat_idx)
\t\tif rig and mover:
\t\t\tvar move_vec: Vector2
\t\t\tvar pressed: bool
\t\t\tif bool(seat.get("is_bot", false)):
\t\t\t\tvar to_center: Vector2 = arena.get_center() - rig.position
\t\t\t\tvar bot_inp: Dictionary = bot_play(seat_idx, {{"move": to_center.normalized() if to_center.length() > 24.0 else Vector2.ZERO, "action": false}})
\t\t\t\tmove_vec = bot_inp["move"]
\t\t\t\tpressed = bool(bot_inp["action"])
\t\t\telse:
\t\t\t\tmove_vec = get_seat_move_vector(seat_idx)
\t\t\t\tpressed = is_seat_action_just_pressed(seat_idx)
\t\t\trig.position += mover.step(move_vec, delta)
\t\t\trig.position = ArenaController.clamp_to_arena(rig.position, get_viewport_rect().size)
\t\t\trig.z_index = ArenaController.character_z(rig.position.y)
\t\t\tif pressed:
\t\t\t\tadd_seat_score(seat_idx, 1)
\t\t\t\trig.trigger_squash(Vector2(1.22, 0.8))


func _on_minigame_time_up() -> void:
\tfinish_with_current_scores()
'''

    tscn_code = f'''[gd_scene load_steps=2 format=3]

[ext_resource type="Script" path="{res_script_path}" id="1_script"]

[node name="{class_pascal}" type="Node2D"]
script = ExtResource("1_script")
'''

    script_path.write_text(gd_code, encoding="utf-8")
    scene_path.write_text(tscn_code, encoding="utf-8")
    game["scene_path"] = f"res://minigames/{game['folder']}/{slug}.tscn"
    if game.get("status") == "planned":
        game["status"] = "prototype"
    return folder


def main() -> None:
    parser = argparse.ArgumentParser(description="Scaffold a Loser Buys Pizza minigame.")
    parser.add_argument("target", nargs="?", help="Catalog number (e.g. 5) or slug (e.g. last_float)")
    parser.add_argument("--list", action="store_true", help="List all minigames and their status")
    parser.add_argument("--force", action="store_true", help="Overwrite existing files")
    args = parser.parse_args()

    data = load_manifest()
    minigames = data["minigames"]

    if args.list or not args.target:
        for item in minigames:
            sizes = ",".join(str(s) for s in item["player_counts"])
            print(
                f"#{item['catalog_idx']:2d} [{item['status']:9s}] {item['folder']:26s} "
                f"{item['title']:24s} ({sizes}p | {item['duration_sec']:3d}s | {item['format']})"
            )
        return

    game = find_game(minigames, args.target)
    if not game:
        raise SystemExit(f"Minigame '{args.target}' not found in {MANIFEST_PATH}")

    folder = scaffold_game(game, force=args.force)
    save_manifest(data)
    print(f"Scaffolded #{game['catalog_idx']} {game['title']} -> {folder.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
