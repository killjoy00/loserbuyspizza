#!/usr/bin/env python3
"""Sync data/minigames.json from docs/design/Party-Game-List.html.

Preserves implementation status, scene_path, and controls_hint for any
minigame already implemented under minigames/.
"""

from __future__ import annotations

import html
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CATALOG_HTML = ROOT / "docs" / "design" / "Party-Game-List.html"
OUT_JSON = ROOT / "data" / "minigames.json"


def slugify(text: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "_", text.lower()).strip("_")
    return slug


def clean_html(fragment: str) -> str:
    text = re.sub(r"<[^>]+>", "", fragment)
    return html.unescape(re.sub(r"\s+", " ", text)).strip()


def extract_attr(attrs: str, name: str) -> str:
    match = re.search(rf'data-{name}="([^"]*)"', attrs)
    return match.group(1) if match else ""


def main() -> None:
    raw = CATALOG_HTML.read_text(encoding="utf-8")
    existing_by_idx: dict[int, dict] = {}
    if OUT_JSON.exists():
        prev = json.loads(OUT_JSON.read_text(encoding="utf-8"))
        for entry in prev.get("minigames", []):
            existing_by_idx[int(entry["catalog_idx"])] = entry

    articles = re.findall(r"<article([^>]*)>(.*?)</article>", raw, re.S)
    minigames: list[dict] = []

    for attrs, body in articles:
        idx = int(extract_attr(attrs, "idx"))
        alias_str = extract_attr(attrs, "alias")
        aliases = [int(a) for a in alias_str.split(",") if a.strip().isdigit()]
        sizes = [int(ch) for ch in extract_attr(attrs, "sizes") if ch.isdigit()]
        duration_sec = int(extract_attr(attrs, "sec") or 60)
        order = int(extract_attr(attrs, "order") or 0)
        tier = extract_attr(attrs, "tier")
        fmt = extract_attr(attrs, "format")
        genre = extract_attr(attrs, "genre")
        mobile = extract_attr(attrs, "mobile") == "yes"
        asked = extract_attr(attrs, "asked") == "yes"
        catalog_id = extract_attr(attrs, "id")

        h3_match = re.search(r"<h3>(.*?)</h3>", body, re.S)
        inspiration = clean_html(h3_match.group(1)).replace("↗", "").strip() if h3_match else ""

        hook_match = re.search(r'<div class="hook">(.*?)</div>', body, re.S)
        hook = clean_html(hook_match.group(1)).replace("↗", "").strip() if hook_match else ""

        rule_match = re.search(r'<p class="rule"><strong>(.*?)</strong>\s*(.*?)</p>', body, re.S)
        if not rule_match:
            raise ValueError(f"Could not parse rule for catalog #{idx}")
        base_title = clean_html(rule_match.group(1)).rstrip(".")
        display_title = base_title if base_title.endswith(("!", "?")) else f"{base_title}!"
        rule_text = clean_html(rule_match.group(2))

        test_match = re.search(r'<p class="test">(.*?)</p>', body, re.S)
        playtest_note = ""
        if test_match:
            playtest_note = re.sub(r"^Playtest\s*", "", clean_html(test_match.group(1))).strip()

        slug = slugify(base_title)
        folder_name = f"{idx:03d}_{slug}"
        default_scene = f"res://minigames/{folder_name}/{slug}.tscn"
        scene_disk_path = ROOT / "minigames" / folder_name / f"{slug}.tscn"

        prev_entry = existing_by_idx.get(idx, {})
        status = prev_entry.get("status", "planned")
        if scene_disk_path.exists() and status == "planned":
            status = "prototype"

        default_scoring = {
            "Free-for-all": "Individual",
            "Duel": "Duel",
            "Teams": "Fixed Teams",
            "Pairs": "Pairs",
            "One vs. the rest": "Fixed 1vRest",
            "All together": "Co-op",
        }.get(fmt, "Individual")

        generated = {
                "catalog_idx": idx,
                "aliases": aliases,
                "catalog_id": catalog_id,
                "slug": slug,
                "folder": folder_name,
                "title": display_title,
                "inspiration": inspiration,
                "hook": hook,
                "rule": rule_text,
                "playtest_note": playtest_note,
                "player_counts": sizes,
                "duration_sec": duration_sec,
                "format": fmt,
                "scoring_mode": prev_entry.get("scoring_mode", default_scoring),
                "genre": genre,
                "tier": tier,
                "priority_order": order,
                "mobile_origin": mobile,
                "earlier_shortlist": asked,
                "controls_hint": prev_entry.get("controls_hint", "STICK: Move   A: Action"),
                "scene_path": prev_entry.get("scene_path", default_scene),
                "status": status,
            }
        # Keep hand-authored keys (intro_objective, by_count, ...) that the HTML does not know about.
        extras = {k: v for k, v in prev_entry.items() if k not in generated}
        minigames.append({**generated, **extras})

    minigames.sort(key=lambda item: item["catalog_idx"])

    payload = {
        "version": 1,
        "source": "docs/design/Party-Game-List.html",
        "total_count": len(minigames),
        "minigames": minigames,
    }
    OUT_JSON.write_text(json.dumps(payload, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {len(minigames)} minigames to {OUT_JSON.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
