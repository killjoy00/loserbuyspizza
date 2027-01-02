# #43 Shelf Life!

> Status: `playable`  
> Scene: `res://minigames/043_shelf_life/shelf_life.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#43` |
| Title | `Shelf Life!` |
| Inspiration | Mario Party · Messy Memory |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Puzzle` |
| Intro Objective | `Study the shelf. Pick which item vanished.` |
| Controls Hint | `STICK / D-PAD: Secret Pick` |

---

## 2. View & Arena

- **Camera / View:** `UI-only` shared screen-print poster board (`ARENA_WIDTH × ARENA_HEIGHT`).
- **Arena Geometry:** Top display shelf panel (`SHELF_PANEL_HEIGHT`) showing two wooden shelf rows holding `SHELF_ITEM_COUNT` distinct flat-vector objects; middle four-way choice row/cross (`CHOICE_AREA_HEIGHT`) displaying four directional candidate cards (`UP`, `RIGHT`, `DOWN`, `LEFT`); bottom neutral status strip (`STATUS_STRIP_HEIGHT`) with one slot per active seat.
- **Surface & Palette:**
  - Backdrop: `Paper (#FBF4E1)` framed in crisp `Navy (#212F3C)`.
  - Shelf Planks: `Mustard (#E3A73D)` / `Navy` display cabinet that dims cleanly during blackout and stamps a bold `?` over the missing slot during `PICKING`.
  - Choice Cards: bold `Navy`-outlined cards with procedurally drawn directional triangles and flat-vector item illustrations (`Red`, `Dark Teal`, `Mustard`, `Light Teal`, `Navy`).

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** During `PICKING`, push any cardinal direction (`UP`, `RIGHT`, `DOWN`, `LEFT`) past `STICK_LOCK_THRESHOLD` to secretly lock that candidate item (re-aiming works freely until reveal).
- **Action (`A`):** `None`
- **Secondary (`B`):** `None`
- **Secret Input:**
  - **What others see:** Identical neutral `"LOCKED"` badge pulse on the bottom status strip regardless of direction chosen.
  - **Absolute mapping:** Cardinal directions always map deterministically (`UP`, `RIGHT`, `DOWN`, `LEFT`), never toggled, with optional weak rumble (`INPUT_RUMBLE_WEAK`, `INPUT_RUMBLE_SEC`).
  - **Reveal:** All picks flip simultaneously when `REVEAL` begins, stamping character portraits onto chosen cards.

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `STUDYING` | Start of each shelf cycle | Move: none · Act: memorize items on the shelf · Affect: none · Score: none | None | `STUDY_WINDOW_SEC` expires → `PICKING` |
| `PICKING` | Lights flicker and one shelf item vanishes | Move: push stick/D-Pad to lock or update secret pick · Act: secret pick only · Affect: none · Score: none | Neutral `"LOCKED"` pulse on status strip | `PICK_WINDOW_SEC` expires → `REVEAL` |
| `REVEALED` | `REVEAL` begins | Move: none · Act: watch portraits stamp onto cards and score update · Affect: none · Score: earn `CORRECT_POINTS` (plus `FASTEST_BONUS` if quickest correct) | Win/loss pose on card portrait | `REVEAL_WINDOW_SEC` expires → next shelf or Round End |

---

## 5. Objects

### UI Elements Table
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| **Display Shelf** | `SHELF_ITEM_COUNT` distinct flat-vector icons arranged in two tidy rows | At `PICKING`, one randomly selected item is removed and replaced with a bold `?` slot; restored with a highlight ring on `REVEAL` | Always visible |
| **Candidate Cards** | Four cardinal direction triangles + candidate icon + item name | Dimmed during `STUDYING`, active during `PICKING`, highlighted `Dark Teal` (correct) vs faded (wrong) during `REVEAL` | Icons appear when `PICKING` starts |
| **Status Strip** | Per-seat `P1`–`P8` neutral `"..."` / `"LOCKED"` badge | Pulses identically on any input during `PICKING`; shows direction + result on `REVEAL` | Picks stay hidden until `REVEAL` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** UI-only character portraits (`PORTRAIT_SCALE`) hidden until `REVEAL`, when they stamp onto each seat's chosen candidate card.
- **Player Respawn:** `None`.
- **Object / Hazard Spawns:** Each of the `SHELVES_PER_ROUND` shelves draws `SHELF_ITEM_COUNT` unique items from the twelve-icon catalog via seeded `rng`, picks one target to remove, and populates three distinct distractors.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `STUDY` | `STUDY_WINDOW_SEC` | None | Full shelf is illuminated so players memorize every item | `PICK` |
| `PICK` | `PICK_WINDOW_SEC` | Stick / D-Pad secret pick | One item vanishes into a `?` slot; players secretly lock which item disappeared | `REVEAL` |
| `REVEAL` | `REVEAL_WINDOW_SEC` | None | Portraits stamp onto chosen cards, missing item pops back onto the shelf, and points award (`CORRECT_POINTS` + `FASTEST_BONUS`) | Next shelf `STUDY` or Round End |

- **Escalation:** Later shelves shuffle positions subtly after blackout on the final two shelves (`SHUFFLE_FROM_SHELF`) so players truly track **what** vanished rather than only an empty slot!
- **Anti-Stall Rule:** Strict `PhaseTimer` automatically advances every shelf even if players do not input anything.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All `SHELVES_PER_ROUND` shelves complete or `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Cumulative score.
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact score ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `SHELVES_PER_ROUND` | `Set` | `5` | Number of memory shelves per round |
| `STUDY_WINDOW_SEC` | `Set` | `4.2s` | Time shelf stays illuminated |
| `PICK_WINDOW_SEC` | `Set` | `3.3s` | Secret cardinal selection window |
| `REVEAL_WINDOW_SEC` | `Set` | `1.5s` | Simultaneous reveal and scoring pause |
| `SHELF_CYCLE_DURATION` | `Derived` | `STUDY_WINDOW_SEC + PICK_WINDOW_SEC + REVEAL_WINDOW_SEC` | Length of one shelf cycle (`9.0s`) |
| `ROUND_DURATION` | `Derived` | `SHELVES_PER_ROUND * SHELF_CYCLE_DURATION` | Total round duration (`45.0s`) |
| `SHELF_ITEM_COUNT` | `Set` | `8` | Distinct flat icons shown on each shelf |
| `SHUFFLE_FROM_SHELF` | `Set` | `3` | Zero-based shelf index where remaining items shuffle during blackout |
| `CORRECT_POINTS` | `Set` | `2` | Points for identifying the missing item |
| `FASTEST_BONUS` | `Set` | `1` | Extra point for the fastest correct lock on each shelf |
| `STICK_LOCK_THRESHOLD` | `Set` | `0.55` | Stick deflection required to lock a direction |
| `STICK_NEUTRAL_THRESHOLD` | `Set` | `0.25` | Return-to-neutral hysteresis threshold |
| `INPUT_RUMBLE_WEAK` | `Set` | `0.30` | Optional weak haptic cue strength |
| `INPUT_RUMBLE_SEC` | `Set` | `0.07s` | Optional haptic cue duration |
| `SHELF_PANEL_HEIGHT` | `Set` | `296.0 px` | Top cabinet panel height |
| `CHOICE_AREA_HEIGHT` | `Set` | `334.0 px` | Four cardinal candidate cards area height |
| `STATUS_STRIP_HEIGHT` | `Set` | `90.0 px` | Bottom per-seat locked strip height |
| `PANEL_GAP` | `Set` | `16.0 px` | Vertical spacing between panels |
| `PANEL_GAP_COUNT` | `Set` | `2` | Number of vertical panel gaps |
| `ARENA_WIDTH` | `Derived` | `1560.0` | Board width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `SHELF_PANEL_HEIGHT + CHOICE_AREA_HEIGHT + STATUS_STRIP_HEIGHT + PANEL_GAP_COUNT * PANEL_GAP` | Total board height (`752.0 px <= 820.0 px`) |
| `PORTRAIT_SCALE` | `Set` | `0.36` | UI-only portrait scale on revealed cards |
| `BOT_BASE_ACCURACY` | `Set` | `0.68` | Base probability a bot remembers the missing item (scaled by `BOT_SKILL`) |
| `BOT_LOCK_TIME_MIN` / `BOT_LOCK_TIME_MAX` | `Set` | `0.65s` / `2.4s` | Bot secret-pick lock timing window |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; status strip slots and card portrait trays adapt dynamically up to eight seats without overlap.
- **Team / Role Markers:** Free-for-all; each portrait preserves cast color and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Fastest Correct:** If two seats lock the correct answer on the exact same tick, both earn `FASTEST_BONUS`.
- **Timer Expiring Mid-Action:** Final shelf scores cleanly before emitting `RoundResult`.
- **Asymmetric Disconnect Override:** `None`; disconnected seats score zero on missed shelves without stalling.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`PhaseTimer`](../../scripts/shared/phase_timer.gd), [`SecretChoice`](../../scripts/shared/secret_choice.gd), [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (twelve crisp procedural flat-vector shelf objects).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Each bot plans a seeded lock delay (`BOT_LOCK_TIME_MIN`–`BOT_LOCK_TIME_MAX`) and selects the correct missing item with probability `BOT_BASE_ACCURACY * BOT_SKILL[bot_level]`, recording press count in `stats`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp blackout curtain wipe when lights go out, neutral `"LOCKED"` card pulse, portrait stamp pop, and rising `GameFx.score_card()` callouts above the status strip.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Every shelf removes exactly one displayed item, includes it in the four candidate cards, and awards `CORRECT_POINTS` (+ `FASTEST_BONUS`) accurately on `REVEAL`.
- [ ] **PASS if:** Status strip never leaks chosen direction during `PICK`.
