# #106 Brain Freeze!

> Status: `playable`  
> Scene: `res://minigames/106_brain_freeze/brain_freeze.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#106` |
| Title | `Brain Freeze!` |
| Inspiration | Brain Age · Rapid Drills |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Puzzle` |
| Intro Objective | `Beat rapid color, math, and head-count drills. Don't slip.` |
| Controls Hint | `STICK / D-PAD: Secret Pick` |

---

## 2. View & Arena

- **Camera / View:** `UI-only` shared brain-drill board (`ARENA_WIDTH × ARENA_HEIGHT`).
- **Arena Geometry:** Top **Drill Stage** (`STAGE_PANEL_HEIGHT`) displaying the active Stroop color-word trap, Quick Sum equation, or animated Pizza House silhouette head-count; middle four-way cardinal answer cards (`CARD_AREA_HEIGHT`) with procedurally drawn direction triangles (`UP`, `RIGHT`, `DOWN`, `LEFT`); bottom neutral status strip (`STATUS_STRIP_HEIGHT`) showing per-seat `"LOCKED"` or `"FROZEN OUT!"` indicators.
- **Surface & Palette:**
  - Backdrop: crisp `Paper (#FBF4E1)` poster framed in `Navy (#212F3C)`.
  - Stroop Words: huge display letters rendered in bold palette inks (`Red`, `Dark Teal`, `Mustard`, `Navy`) paired with an unmistakable header rule (`"PICK THE INK COLOR"` vs `"PICK THE WORD"`).
  - Pizza House Head-Count: flat-vector `Mustard`/`Red` pizzeria storefront with crisp `Navy` silhouettes stepping cleanly in and out during the watch window.
  - Frozen Lockout: `Light Teal (#6CC4B5)` ice-block tint over a frozen player's status slot so freeze penalties are impossible to miss.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** During `PROMPT`, non-frozen players push any cardinal direction (`UP`, `RIGHT`, `DOWN`, `LEFT`) past `STICK_LOCK_THRESHOLD` to secretly lock their answer (first lock timestamp tracks speed bonus!).
- **Action (`A`):** `None`
- **Secondary (`B`):** `None`
- **Secret Input:**
  - **What others see:** Identical neutral `"LOCKED"` badge pulse on the bottom status strip for every input during `PROMPT`.
  - **Absolute mapping:** Cardinal directions always map deterministically (`UP`, `RIGHT`, `DOWN`, `LEFT`), never toggled, with optional weak rumble (`INPUT_RUMBLE_WEAK`, `INPUT_RUMBLE_SEC`).
  - **Reveal:** All selections flip simultaneously at `REVEAL`, stamping portraits onto chosen cards with speed stamps (`"FASTEST!"`) and `"FROZEN NEXT!"` badges on wrong answers.

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Start of drill (if not frozen from prior miss) | Move: push stick/D-Pad to secretly lock a cardinal answer · Act: secret pick only · Affect: race others for `FASTEST_BONUS` · Score: earn `CORRECT_POINTS` (+ `FASTEST_BONUS` if quickest correct) on `REVEAL` | Answering wrongly sets `FROZEN` for the very next drill | Wrong answer on `REVEAL` → `FROZEN` on next drill |
| `FROZEN` | Answered wrongly on the previous drill | Move: none · Act: locked out for this single drill (`"FROZEN OUT!"`) · Affect: none · Score: zero for this drill | Thaws cleanly once this drill completes | Current drill finishes → `ACTIVE` for the following drill |

---

## 5. Objects

### UI Elements Table
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| **Drill Stage** | Active drill type badge + Stroop word / Quick Sum / animated Pizza House silhouette counter + draining bar | Generates a fresh seeded drill on each cycle | Always visible |
| **Cardinal Choice Cards** | Four direction triangles + crisp answer options + revealed portrait tray | Highlights correct card in `Dark Teal` and dims wrong cards on `REVEAL` | Always visible during `PROMPT` and `REVEAL` |
| **Status Strip** | Per-seat `P1`–`P8` `"..."`, `"LOCKED"`, or `"FROZEN OUT!"` badge | Neutral `"LOCKED"` pulse during `PROMPT`; displays direction & outcome on `REVEAL` | Picks stay hidden until `REVEAL` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** UI-only character portraits (`PORTRAIT_SCALE`) hidden until `REVEAL`, when they stamp onto each active seat's chosen answer card.
- **Player Respawn:** `None` (frozen seats thaw automatically after sitting out one drill).
- **Object / Hazard Spawns:** Each round generates `DRILLS_PER_ROUND` seeded drills cycling cleanly across all three drill types (Stroop, Quick Sum, Head Count) so every round feels varied.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `PROMPT` | `PROMPT_WINDOW_SEC` | Stick / D-Pad (for non-frozen seats) | Active drill plays out (Head Count silhouettes animate in/out during the opening `HEADCOUNT_ANIM_SEC`); active players secretly lock an answer | `REVEAL` |
| `REVEAL` | `REVEAL_WINDOW_SEC` | None | Portraits stamp onto chosen cards, correct answers score `CORRECT_POINTS` (+ `FASTEST_BONUS` for quickest correct), and wrong answers freeze that seat for the next drill | Next drill `PROMPT` or Round End |

- **Escalation:** Later drills use slightly trickier arithmetic and denser head-count waves while keeping every prompt giant and readable from across the couch.
- **Anti-Stall Rule:** Strict `PhaseTimer` advances automatically even if everyone is frozen or idle.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All `DRILLS_PER_ROUND` drills complete or `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Cumulative drill score.
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `DRILLS_PER_ROUND` | `Set` | `5` | Number of rapid-fire brain drills per round |
| `PROMPT_WINDOW_SEC` | `Set` | `6.5s` | Secret answer window per drill |
| `REVEAL_WINDOW_SEC` | `Set` | `2.5s` | Simultaneous reveal and freeze callout window |
| `DRILL_CYCLE_DURATION` | `Derived` | `PROMPT_WINDOW_SEC + REVEAL_WINDOW_SEC` | Length of one drill (`9.0s`) |
| `ROUND_DURATION` | `Derived` | `DRILLS_PER_ROUND * DRILL_CYCLE_DURATION` | Total round duration (`45.0s`) |
| `HEADCOUNT_ANIM_SEC` | `Set` | `3.2s` | Duration silhouettes walk in/out of the Pizza House |
| `CORRECT_POINTS` | `Set` | `2` | Points per correct drill answer |
| `FASTEST_BONUS` | `Set` | `1` | Extra speed bonus for the fastest correct lock |
| `STICK_LOCK_THRESHOLD` | `Set` | `0.55` | Stick deflection required to lock a direction |
| `STICK_NEUTRAL_THRESHOLD` | `Set` | `0.25` | Return-to-neutral hysteresis threshold |
| `INPUT_RUMBLE_WEAK` | `Set` | `0.30` | Optional weak haptic confirmation |
| `INPUT_RUMBLE_SEC` | `Set` | `0.07s` | Optional haptic pulse duration |
| `STAGE_PANEL_HEIGHT` | `Set` | `290.0 px` | Top drill stage height |
| `CARD_AREA_HEIGHT` | `Set` | `340.0 px` | Four cardinal answer cards area height |
| `STATUS_STRIP_HEIGHT` | `Set` | `90.0 px` | Bottom per-seat status strip height |
| `PANEL_GAP` | `Set` | `16.0 px` | Vertical spacing between panels |
| `PANEL_GAP_COUNT` | `Set` | `2` | Number of vertical panel gaps |
| `ARENA_WIDTH` | `Derived` | `1560.0` | Board width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `STAGE_PANEL_HEIGHT + CARD_AREA_HEIGHT + STATUS_STRIP_HEIGHT + PANEL_GAP_COUNT * PANEL_GAP` | Total board height (`752.0 px <= 820.0 px`) |
| `PORTRAIT_SCALE` | `Set` | `0.36` | UI-only portrait scale on revealed cards |
| `BOT_BASE_ACCURACY` | `Set` | `0.72` | Base bot drill accuracy (scaled by `BOT_SKILL[bot_level]`) |
| `BOT_LOCK_TIME_MIN` / `BOT_LOCK_TIME_MAX` | `Set` | `1.4s` / `4.8s` | Bot lock timing window |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; status strip slots and portrait trays scale cleanly up to eight seats.
- **Team / Role Markers:** Free-for-all; Stroop prompts also include color name labels on the answer cards so colorblind players can read every choice unambiguously!

---

## 11. Edge Cases

- **No-Pick Does Not Freeze:** Choosing no answer scores zero without triggering the next-drill wrong-answer freeze, so a brief disconnect never snowballs into two lost drills.
- **Simultaneous Fastest Correct:** Equal earliest lock times both receive `FASTEST_BONUS`.
- **Timer Expiring Mid-Action:** Final drill scores cleanly before emitting `RoundResult`.
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`PhaseTimer`](../../scripts/shared/phase_timer.gd), [`SecretChoice`](../../scripts/shared/secret_choice.gd), [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural Stroop cards, arithmetic prompts, and animated Pizza House silhouettes).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Non-frozen bots plan a seeded lock delay (`BOT_LOCK_TIME_MIN`–`BOT_LOCK_TIME_MAX`, waiting until after `HEADCOUNT_ANIM_SEC` on Head Count drills) and lock the correct answer with probability `BOT_BASE_ACCURACY * BOT_SKILL[bot_level]`, recording press count in `stats`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp `"FASTEST!"` mustard stamps, `"FROZEN NEXT!"` light-teal ice badges on wrong picks, animated silhouettes entering/leaving the pizzeria, and rising `GameFx.score_card()` callouts above the status strip.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Every round includes Stroop, Quick Sum, and Head Count drills with exactly one correct answer among four unique choices.
- [ ] **PASS if:** Answering wrongly freezes that seat out of the immediately following drill (`FROZEN`), and thaws them cleanly for the drill after that.
