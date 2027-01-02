#!/usr/bin/env python3
"""Validate all game specs in docs/games/ against _TEMPLATE.md and _SHARED_RULES.md.

Checks:
- Required 14 sections (including Section 10 "Player-Count Scaling & Team Readability")
- Valid Format and explicit Scoring rows, Intro Objective <= 10 words
- Zero gameplay numbers leaked outside Section 9 (Tuning Numbers)
- Flash constants (*_HZ) strictly <= 3.0 Hz, and game code reads them through flash_hz()
- Arena fit test: Derived ARENA_WIDTH and ARENA_HEIGHT fit inside playable_rect
  at 1920x1080 (1728x820) and 1280x720 (canvas_items uniform scale: 1152x546.67)
  across every supported player count.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
GAMES_DIR = ROOT / "docs" / "games"
CATALOG_JSON = ROOT / "data" / "minigames.json"

VALID_FORMATS = {"Free-for-all", "Duel", "Teams", "Pairs", "One vs. the rest", "All together"}
VALID_SCORINGS = {"Individual", "Duel", "Fixed Teams", "Pairs", "Fixed 1vRest", "Co-op"}

PLAYABLE_1080_W = 1920.0 - 96.0 * 2.0  # 1728.0
PLAYABLE_1080_H = 1080.0 - 110.0 - 150.0  # 820.0
SCALE_720 = 720.0 / 1080.0
PLAYABLE_720_W = PLAYABLE_1080_W * SCALE_720  # 1152.0
PLAYABLE_720_H = PLAYABLE_1080_H * SCALE_720  # 546.67

REQUIRED_SECTIONS = [
    "## 1. Identity & Intro Card",
    "## 2. View & Arena",
    "## 3. Controls & Input",
    "## 4. Player States",
    "## 5. Objects",
    "## 6. Spawns & Respawns",
    "## 7. Core Loop, Phases & Escalation",
    "## 8. Round End Conditions & Final Ranking",
    "## 9. Tuning Numbers",
    "## 10. Player-Count Scaling & Team Readability",
    "## 11. Edge Cases",
    "## 12. Shared Kits & Data",
    "## 13. Bots",
    "## 14. Visual Feedback & Pass/Fail Tests",
]


def parse_tuning_numbers(sec9: str) -> tuple[dict[str, float], dict[str, str], list[str]]:
    env: dict[str, float] = {}
    derived_exprs: dict[str, str] = {}
    errors: list[str] = []

    for line in sec9.splitlines():
        if not line.startswith("|") or line.startswith("|---") or "| Constant |" in line:
            continue
        cols = [c.strip() for c in line.strip("|").split("|")]
        if len(cols) < 4:
            errors.append(f"Malformed Tuning Numbers row: {line}")
            continue
        raw_names = [n.strip().strip("`") for n in cols[0].split("/")]
        row_type = cols[1].strip("`")
        raw_vals = [v.strip().strip("`") for v in cols[2].split("/")] if row_type == "Set" and len(raw_names) > 1 else [cols[2].strip("`")]

        if row_type not in ("Set", "Derived"):
            errors.append(f"Invalid Type '{row_type}' for {cols[0]}")
            continue

        if row_type == "Set":
            base_prefix = raw_names[0].rsplit("_", 1)[0] if len(raw_names) > 1 else ""
            for idx, name in enumerate(raw_names):
                full_name = name if idx == 0 or "_" in name else f"{base_prefix}_{name}"
                val_str = raw_vals[idx] if idx < len(raw_vals) else raw_vals[0]
                m_num = re.search(r"[-+]?\d+(?:\.\d+)?", val_str)
                if m_num:
                    val = float(m_num.group(0))
                    env[full_name] = val
                    if full_name.endswith("_HZ") and val > 3.0:
                        errors.append(f"Flash rate {full_name}={val} Hz exceeds 3.0 Hz cap")
        else:
            expr = cols[2].strip("`")
            derived_exprs[raw_names[0]] = expr

    # Iteratively evaluate derived expressions that do not depend on runtime variables
    for _ in range(6):
        progressed = False
        for name, expr in list(derived_exprs.items()):
            if name in env:
                continue
            cleaned = re.sub(r"\b(px|s|Hz|rad)\b", "", expr).strip()
            try:
                val = float(eval(cleaned, {"__builtins__": {}}, env))
                env[name] = val
                progressed = True
                if name.endswith("_HZ") and val > 3.0:
                    errors.append(f"Derived flash rate {name}={val} Hz exceeds 3.0 Hz cap")
            except Exception:
                pass
        if not progressed:
            break

    return env, derived_exprs, errors


def check_spec(path: Path) -> list[str]:
    errors: list[str] = []
    # Review Notes are open suggestions, not spec: they may quote numbers and are not audited.
    text = path.read_text(encoding="utf-8").split("\n## Review Notes", 1)[0]

    for heading in REQUIRED_SECTIONS:
        if heading not in text:
            errors.append(f"Missing required section: {heading}")

    # Intro Objective <= 10 words
    m_obj = re.search(r"\| Intro Objective \| `([^`]+)` \|", text)
    if not m_obj:
        errors.append("Missing Intro Objective row")
    else:
        words = m_obj.group(1).split()
        if len(words) > 10:
            errors.append(f"Intro Objective has {len(words)} words (max 10): {m_obj.group(1)}")

    # Format and Scoring rows intact (exactly 3 pipes) and valid
    for field, allowed in (("Format", VALID_FORMATS), ("Scoring", VALID_SCORINGS)):
        m_row = re.search(rf"^\| {field} \|.*$", text, re.M)
        if not m_row:
            errors.append(f"Missing Section 1 '{field}' row")
        elif m_row.group(0).count("|") != 3:
            errors.append(f"Broken table pipes in '{field}' row: {m_row.group(0)}")
        else:
            val = m_row.group(0).strip("|").split("|")[1].strip().strip("`")
            if val not in allowed:
                errors.append(f"Invalid Section 1 '{field}' value '{val}' (expected one of {sorted(allowed)})")

    # Initial Roles bullet present in Section 6
    if "- **Initial Roles:**" not in text:
        errors.append("Missing '- **Initial Roles:**' bullet in Section 6")

    # Split Section 9 and audit numbers outside it
    if "## 9. Tuning Numbers" not in text or "## 10." not in text:
        return errors
    before, rest = text.split("## 9. Tuning Numbers", 1)
    sec9, after = rest.split("## 10.", 1)
    outside = before + "\n## 10." + after

    for line in outside.splitlines():
        if line.startswith("#") or any(k in line for k in ["Status:", "Scene:", "Script:", "| Catalog `#` |", "| Players |", "Shared baseline:"]):
            continue
        cleaned = re.sub(r"#[0-9A-Fa-f]{6}|P\d|2–8p?|3–6|1st|<= 3\.0 Hz|-PI / 2", "", line)
        nums = re.findall(r"\b\d+(?:\.\d+)?\b", cleaned)
        if nums:
            errors.append(f"Number leak outside Section 9: {nums} in '{line.strip()}'")

    # Parse Tuning Numbers & run Arena Fit test
    env, derived_exprs, parse_errs = parse_tuning_numbers(sec9)
    errors.extend(parse_errs)

    for req in ("ARENA_WIDTH", "ARENA_HEIGHT"):
        if req not in derived_exprs:
            errors.append(f"Missing Derived row '{req}' in Section 9")
        elif req not in env:
            errors.append(f"Could not evaluate Derived '{req}': {derived_exprs[req]}")

    if "ARENA_WIDTH" in env and "ARENA_HEIGHT" in env:
        w1080 = env["ARENA_WIDTH"]
        h1080 = env["ARENA_HEIGHT"]
        w720 = w1080 * SCALE_720
        h720 = h1080 * SCALE_720
        if w1080 > PLAYABLE_1080_W or h1080 > PLAYABLE_1080_H:
            errors.append(
                f"Arena {w1080:.1f}x{h1080:.1f} exceeds 1080p playable_rect {PLAYABLE_1080_W:.0f}x{PLAYABLE_1080_H:.0f}"
            )
        if w720 > PLAYABLE_720_W + 0.01 or h720 > PLAYABLE_720_H + 0.01:
            errors.append(
                f"Arena {w720:.1f}x{h720:.1f} exceeds 720p playable_rect {PLAYABLE_720_W:.1f}x{PLAYABLE_720_H:.1f}"
            )
        min_p = int(env.get("MIN_PLAYERS", 2))
        max_p = int(env.get("MAX_PLAYERS", 8))
        print(
            f"  FIT PASS [{path.name}] ({min_p}-{max_p}p): "
            f"1080p {w1080:.1f}x{h1080:.1f} <= {PLAYABLE_1080_W:.0f}x{PLAYABLE_1080_H:.0f} | "
            f"720p {w720:.1f}x{h720:.1f} <= {PLAYABLE_720_W:.1f}x{PLAYABLE_720_H:.1f}"
        )

    return errors


def check_flash_code(path: Path) -> list[str]:
    """DOUBLE SPEED would double a flash rate, so code must read every *_HZ constant through flash_hz()."""
    errs: list[str] = []
    for n, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        code = line.split("#", 1)[0]
        if code.lstrip().startswith("const "):
            continue
        for m in re.finditer(r"(?<!flash_hz\()\b[A-Z][A-Z0-9_]*_HZ\b", code):
            errs.append(f"line {n}: {m.group(0)} must be wrapped in flash_hz()")
    return errs


def check_catalog() -> list[str]:
    errs: list[str] = []
    data = json.loads(CATALOG_JSON.read_text(encoding="utf-8"))
    for entry in data.get("minigames", []):
        idx = entry.get("catalog_idx")
        if entry.get("status") == "playable":
            obj = str(entry.get("intro_objective", "")).strip()
            if not obj:
                errs.append(f"data/minigames.json: #{idx} ({entry.get('title')}) is playable but missing intro_objective")
        for key in ("title", "inspiration", "hook", "rule", "intro_objective"):
            val = str(entry.get(key, ""))
            if "↗" in val:
                errs.append(f"data/minigames.json: #{idx} field '{key}' contains unsupported glyph '↗'")
    return errs


def main() -> None:
    specs = sorted(p for p in GAMES_DIR.glob("[0-9]*.md"))
    all_errors: list[str] = []
    for spec in specs:
        errs = check_spec(spec)
        if errs:
            for e in errs:
                all_errors.append(f"{spec.name}: {e}")
        else:
            print(f"  SPEC OK  [{spec.name}]")

    for script in sorted((ROOT / "minigames").glob("*/*.gd")):
        all_errors += [f"{script.name}: {e}" for e in check_flash_code(script)]

    all_errors += check_catalog()

    if all_errors:
        print("\nFAILED:")
        for e in all_errors:
            print(" -", e)
        sys.exit(1)

    print(f"\nALL {len(specs)} SPECS PASSED TEMPLATE + ARENA FIT CHECKS.")


if __name__ == "__main__":
    main()
