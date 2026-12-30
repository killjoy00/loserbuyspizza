#!/usr/bin/env python3
"""Import text-only trivia questions from killjoy00/EZTrivia QuestionReview.csv into data/trivia_questions.json.

Filters match docs/games/062_lock_it_in.md:
- visual == "" (text-only)
- len(prompt) <= 90
- all four answers non-empty and <= 34 chars
- valid correct_answer in {A, B, C, D} (or exact match to one of the four options)
- normalizes smart quotes/dashes to ASCII so BarlowCondensed renders cleanly on Web
"""

from __future__ import annotations

import csv
import io
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "data" / "trivia_questions.json"

MAX_PROMPT_CHARS = 90
MAX_ANSWER_CHARS = 34

ASCII_MAP = str.maketrans({
    "\u2018": "'",
    "\u2019": "'",
    "\u201c": '"',
    "\u201d": '"',
    "\u2013": "-",
    "\u2014": "-",
    "\u2026": "...",
    "\u00a0": " ",
    "\u2212": "-",
})


def clean_text(s: str) -> str:
    return " ".join((s or "").translate(ASCII_MAP).strip().split())


def is_barlow_safe(s: str) -> bool:
    # Keep strictly printable ASCII + common Latin-1 accented letters in BarlowCondensed
    for ch in s:
        code = ord(ch)
        if code < 32 or (code > 126 and not (192 <= code <= 255)):
            return False
    return True


def fetch_csv_text() -> str:
    res = subprocess.run(
        ["gh", "api", "repos/killjoy00/EZTrivia/contents/QuestionReview.csv", "-H", "Accept: application/vnd.github.raw"],
        capture_output=True,
        text=True,
        check=True,
    )
    return res.stdout


def parse_correct_index(raw: str, options: list[str]) -> int:
    key = clean_text(raw).upper()
    letter_map = {"A": 0, "B": 1, "C": 2, "D": 3, "ANSWER_A": 0, "ANSWER_B": 1, "ANSWER_C": 2, "ANSWER_D": 3}
    if key in letter_map:
        return letter_map[key]
    raw_clean = clean_text(raw)
    for idx, opt in enumerate(options):
        if opt.lower() == raw_clean.lower():
            return idx
    return -1


def main() -> None:
    csv_text = fetch_csv_text()
    reader = csv.DictReader(io.StringIO(csv_text))
    questions: list[dict] = []
    categories: set[str] = set()
    seen_ids: set[str] = set()

    for row in reader:
        if clean_text(row.get("visual", "")) != "":
            continue
        qid = clean_text(row.get("id", ""))
        cat = clean_text(row.get("category", ""))
        diff = clean_text(row.get("difficulty", "")) or "Medium"
        prompt = clean_text(row.get("prompt", ""))
        answers = [
            clean_text(row.get("answer_a", "")),
            clean_text(row.get("answer_b", "")),
            clean_text(row.get("answer_c", "")),
            clean_text(row.get("answer_d", "")),
        ]
        if not qid or qid in seen_ids or not cat or not prompt:
            continue
        if len(prompt) > MAX_PROMPT_CHARS:
            continue
        if any(not a or len(a) > MAX_ANSWER_CHARS for a in answers):
            continue
        if len({a.lower() for a in answers}) < 4:
            continue
        if not is_barlow_safe(prompt) or not is_barlow_safe(cat) or any(not is_barlow_safe(a) for a in answers):
            continue
        correct_idx = parse_correct_index(row.get("correct_answer", ""), answers)
        if correct_idx < 0:
            continue

        seen_ids.add(qid)
        categories.add(cat)
        questions.append({
            "id": qid,
            "category": cat,
            "difficulty": diff,
            "prompt": prompt,
            "answers": answers,
            "correct": correct_idx,
        })

    payload = {
        "source": "killjoy00/EZTrivia QuestionReview.csv",
        "max_prompt_chars": MAX_PROMPT_CHARS,
        "max_answer_chars": MAX_ANSWER_CHARS,
        "count": len(questions),
        "categories": sorted(categories),
        "questions": questions,
    }
    OUT_PATH.write_text(json.dumps(payload, indent=None, separators=(",", ":"), ensure_ascii=True) + "\n", encoding="utf-8")
    print(f"Imported {len(questions)} questions across {len(categories)} categories -> {OUT_PATH.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
