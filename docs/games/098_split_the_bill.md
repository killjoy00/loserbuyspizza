# #98 Split the Bill!

> Status: `playable`  
> Scene: `res://minigames/098_split_the_bill/split_the_bill.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#98` |
| Title | `Split the Bill!` |
| Inspiration | Original · Social Dilemma |
| Players | `3–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Bluff` |
| Intro Objective | `Pick Pay or Dodge. Bounce the check and Dodgers lose.` |
| Controls Hint | `A: Pay   B: Dodge` |

*Naming note:* Settings currently uses `"SPLIT BILL"` as the non-sudden-death finale tiebreaker label (`scenes/screens/settings_screen.gd`). Recommend renaming that Settings option to **`SHARE THE BILL`** (a shared-code change deferred for approval) so it is never confused with this minigame.

---

## 2. View & Arena

- **Camera / View:** `UI-only` fixed poster layout.
- **Arena Geometry:**
  - Centered poster stack of dimensions `ARENA_WIDTH × ARENA_HEIGHT`:
    - Top (`HEADER_PANEL_HEIGHT`): Check header receipt card showing check index, stakes multiplier badge (`CHECK_MULT_EARLY` / `CHECK_MULT_MID` / `CHECK_MULT_FINAL`), required payer threshold (`PAYERS_REQUIRED`), and draining phase bar.
    - Middle (`SPLIT_BOARD_HEIGHT`): Two side-by-side poster columns (`PAY` on left, `DODGE` on right, separated by `COLUMN_GAP`). During `PICKING`, both sides stay sealed with the current scaled payoff summary (`COVERED` vs `BOUNCED`) and zero seat names. On `REVEAL`, every locked seat's mini portrait + `P#` tag stamps into its chosen column (`TRAY_COLS × TRAY_ROWS` wrap grid), and a rubber stamp slams `COVERED!` or `BOUNCED!` across the center.
    - Bottom strip (`STATUS_STRIP_HEIGHT`): Fixed seat-order row showing an identical neutral `"LOCKED"` rubber-stamp badge for any seat that pressed `A` or `B`.
- **Surface & Palette:**
  - Background: `Paper (#FBF4E1)`.
  - Receipt header card: `Paper` fill with `Navy (#212F3C)` border and serrated bottom edge; stakes badge in `Mustard (#E3A73D)` (or `Red (#D85036)` on the final check).
  - `PAY` column header in `Dark Teal (#3D7674)`; `DODGE` column header in `Red (#D85036)`; both card interiors stay calm `Paper` so character colors pop cleanly on reveal.
  - Stamp banner on `REVEAL`: `Dark Teal` `"COVERED!"` or `Red` `"BOUNCED!"`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** `None`
- **Action (`A` / `confirm`):** During `PICKING`, sets your secret choice to **PAY** (absolute, never a toggle; pressing `A` again safely re-confirms PAY).
- **Secondary (`B` / `cancel`):** During `PICKING`, sets your secret choice to **DODGE** (absolute, never a toggle; pressing `B` again safely re-confirms DODGE).
- **Secret Input:**
  - **What others see:** Zero change on either the `PAY` or `DODGE` column during `PICKING`. Every press of `A` or `B` triggers the **exact same neutral `"LOCKED"` rubber-stamp pulse** above that seat's plate, with the exact same sound and identical optional rumble (`INPUT_RUMBLE_WEAK`, `INPUT_RUMBLE_SEC`) on that seat's controller, regardless of whether `A` or `B` was pressed.
  - **Absolute inputs:** Pressing `A` always sets PAY; pressing `B` always sets DODGE. A player who is unsure can safely press their choice again without leaking it or toggling it off.
  - **When it is revealed:** Every seat's choice flips open simultaneously at the start of `REVEAL`.

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `CHOOSING` | New check enters `PICKING` | Move: none · Act: press `A` (PAY) or `B` (DODGE) · Affect: none yet · Score: none yet | Nothing visible on board until first press | Press `A` or `B` → `LOCKED`; or `PICK_WINDOW_SEC` expires → `NO_PICK` |
| `LOCKED` | First valid `A` or `B` press during `PICKING` | Move: none · Act: press `A` (PAY) or `B` (DODGE) to change/re-confirm choice · Affect: none until `REVEAL` · Score: none until `SETTLE` | Neutral `"LOCKED"` stamp pulses identically on every `A`/`B` press | `PICK_WINDOW_SEC` expires → `REVEALED` |
| `NO_PICK` | `PICK_WINDOW_SEC` expires with no `A`/`B` input (or disconnected pad) | Move: none · Act: none · Affect: does not count toward required payers · Score: receives `NO_PICK_COVERED_POINTS * mult` if covered, or `NO_PICK_BOUNCED_POINTS * mult` if bounced | Marked `"NO PICK"` at bottom of board on `REVEAL`; cannot free-ride to dodge bonus | `SETTLE` ends → next check (`CHOOSING`) or Round End |
| `REVEALED` | `PICK_WINDOW_SEC` expires while in `LOCKED` | Move: none · Act: none · Affect: PAY choices count toward covering `PAYERS_REQUIRED` · Score: receives `PAY_COVERED_POINTS`, `DODGE_COVERED_POINTS`, `PAY_BOUNCED_POINTS`, or `DODGE_BOUNCED_POINTS` scaled by check multiplier during `SETTLE` | Portrait stamps onto `PAY` or `DODGE` column at `REVEAL`; win/loss pose + rising delta callout at `SETTLE` | `SETTLE` ends → next check (`CHOOSING`) or Round End |

---

## 5. Objects

### UI Elements Table
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| **Check Receipt Header** | Check counter, stakes multiplier badge, payer threshold (`PAYERS_REQUIRED`), and draining phase bar | Each new check starts (`PICKING`); bar drains during `PICKING` | Always visible |
| **Pay & Dodge Columns** | Side-by-side `PAY` and `DODGE` boards with scaled payoff key (`COVERED` vs `BOUNCED`) and portrait trays (`TRAY_COLS × TRAY_ROWS`) | Sealed during `PICKING`; populates with stamped portraits at `REVEAL` | Seat placements hidden until `REVEAL` |
| **Verdict Stamp** | Oversized tilted `"COVERED!"` (`Dark Teal`) or `"BOUNCED!"` (`Red`) rubber stamp plus exact payer tally | Slams onto center on `REVEAL` | Hidden until `REVEAL` |
| **Seat Neutral Cue Strip** | Identical `"LOCKED"` badge per seat above bottom `SeatPlate` | Appears and bounces identically on any `A` or `B` press; clears on each new check | Hidden while seat is in `CHOOSING` |
| **Score Delta Callouts** | Rising signed point delta per seat above bottom `SeatPlate`s | Spawns at start of `SETTLE` | Hidden until `SETTLE` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** All active seats start in `CHOOSING` with score `INITIAL_SCORE` and `checks_paid = INITIAL_SCORE`. No arena avatars spawn; mini [`CharacterRig`](../../scenes/components/character_rig.gd) portraits stamp into the `PAY` or `DODGE` tray on `REVEAL`.
- **Player Respawn:** `None` (every seat resets to `CHOOSING` on each new check while keeping cumulative score and paid tally).
- **Object / Hazard Spawns:** Sequential checks (`CHECKS_PER_ROUND`) with escalating stake multipliers (`CHECK_MULT_EARLY` on the first `EARLY_CHECK_COUNT` checks, `CHECK_MULT_MID` on the next `MID_CHECK_COUNT` checks, and `CHECK_MULT_FINAL` on the final check).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `PICKING` | `PICK_WINDOW_SEC` | `A` (PAY) and `B` (DODGE) | Check header shows required payer count (`PAYERS_REQUIRED`) and current stakes multiplier; players press `A` or `B` with identical neutral `"LOCKED"` cue and optional rumble | `REVEAL` |
| `REVEAL` | `REVEAL_SEC` | None | Inputs lock; every seat's portrait stamps into `PAY`, `DODGE`, or `NO PICK`; payer count compares to `PAYERS_REQUIRED` and slams `"COVERED!"` or `"BOUNCED!"` | `SETTLE` |
| `SETTLE` | `SETTLE_SEC` | None | Scaled points apply to `SeatPlate`s; rising score deltas appear and portraits hold win/loss poses | Next check `PICKING`, or Round End after `CHECKS_PER_ROUND` |

- **Escalation:** Stakes rise across the checks (`CHECK_MULT_EARLY` → `CHECK_MULT_MID` → `CHECK_MULT_FINAL`). On the final check (`CHECK_MULT_FINAL`), the header badge turns `Red` and pulses gently at `FINAL_CHECK_PULSE_HZ`.
- **Anti-Stall Rule:** Fixed phase clocks advance automatically; any seat that fails to press `A` or `B` resolves as `NO_PICK`, which is strictly dominated by pressing `A` (`PAY_COVERED_POINTS > NO_PICK_COVERED_POINTS` and `PAY_BOUNCED_POINTS > NO_PICK_BOUNCED_POINTS`).

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `SETTLE` finishes on the final check (`ROUND_DURATION` expires).
- **Bottom `SeatPlate` Metric:** `Score` (cumulative check points; can go negative).
- **Final Ranking (1st → Last):** Descending by cumulative check score (passed via `finish_with_sort_keys()` using explicit `Individual` scoring).
- **In-Round Tiebreakers:** Secondary sort key is total checks **Paid** (higher wins — rewarding players who covered the table when tied on points). Exact ties on both score and checks paid share rank.
- **Strategy Balance:** Across every headcount from `MIN_PLAYERS` to `MAX_PLAYERS`, against all others Paying, Dodging earns `DODGE_COVERED_POINTS > PAY_COVERED_POINTS` (so Always-Pay is never optimal); against all others Dodging, Paying earns `PAY_BOUNCED_POINTS > DODGE_BOUNCED_POINTS` (so Always-Dodge is never optimal). Full per-headcount Nash equilibrium and simulated last-place tie rates are recorded in the Tuning Numbers table below.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `3` / `8` | Supported headcount bounds |
| `CHECKS_PER_ROUND` | `Set` | `5` | Five checks per round |
| `PICK_WINDOW_SEC` | `Set` | `5.5s` | Secret Pay/Dodge window per check |
| `REVEAL_SEC` | `Set` | `1.5s` | Portrait flip & verdict stamp beat |
| `SETTLE_SEC` | `Set` | `2.0s` | Score delta & reaction beat before next check |
| `CHECK_DURATION` | `Derived` | `PICK_WINDOW_SEC + REVEAL_SEC + SETTLE_SEC` | Total duration per check (`9.0s`) |
| `ROUND_DURATION` | `Derived` | `CHECKS_PER_ROUND * CHECK_DURATION` | Total round length (`45.0s`, zero overtime) |
| `INITIAL_SCORE` | `Set` | `0` | Starting score per seat |
| `PAY_COVERED_POINTS` | `Set` | `+1` | Base points for Pay when check covers |
| `DODGE_COVERED_POINTS` | `Set` | `+4` | Base points for Dodge when check covers |
| `PAY_BOUNCED_POINTS` | `Set` | `0` | Base points for Pay when check bounces |
| `DODGE_BOUNCED_POINTS` | `Set` | `-2` | Base points for Dodge when check bounces |
| `NO_PICK_COVERED_POINTS` | `Set` | `0` | Base points for no pick when check covers |
| `NO_PICK_BOUNCED_POINTS` | `Set` | `-2` | Base points for no pick when check bounces |
| `PAYERS_REQUIRED_3P` | `Derived` | `(3 + 1) // 2` | `K=2` at 3p: Nash `p*=0.70`, cover `77.9%`, EV `+0.91`; neither pure strat dominates; 15k-run last-place tie `23.3%` raw / `21.8%` w/ paid tiebreak |
| `PAYERS_REQUIRED_4P` | `Derived` | `(4 + 1) // 2` | `K=2` at 4p: Nash `p*=0.48`, cover `66.4%`, EV `+0.86`; neither dominates; last-place tie `19.3%` raw / `16.7%` w/ paid tiebreak |
| `PAYERS_REQUIRED_5P` | `Derived` | `(5 + 1) // 2` | `K=3` at 5p: Nash `p*=0.60`, cover `67.7%`, EV `+0.82`; neither dominates; last-place tie `27.4%` raw / `25.9%` w/ paid tiebreak |
| `PAYERS_REQUIRED_6P` | `Derived` | `(6 + 1) // 2` | `K=3` at 6p: Nash `p*=0.48`, cover `62.0%`, EV `+0.79`; neither dominates; last-place tie `27.1%` raw / `25.2%` w/ paid tiebreak |
| `PAYERS_REQUIRED_7P` | `Derived` | `(7 + 1) // 2` | `K=4` at 7p: Nash `p*=0.56`, cover `62.7%`, EV `+0.76`; neither dominates; last-place tie `32.3%` raw / `31.3%` w/ paid tiebreak |
| `PAYERS_REQUIRED_8P` | `Derived` | `(8 + 1) // 2` | `K=4` at 8p: Nash `p*=0.48`, cover `59.2%`, EV `+0.74`; neither dominates; last-place tie `32.3%` raw / `31.1%` w/ paid tiebreak |
| `CHECK_MULT_EARLY` | `Set` | `1` | Multiplier on checks 1–2 |
| `CHECK_MULT_MID` | `Set` | `2` | Multiplier on checks 3–4 |
| `CHECK_MULT_FINAL` | `Set` | `3` | Multiplier on check 5 |
| `EARLY_CHECK_COUNT` | `Set` | `2` | Checks using `CHECK_MULT_EARLY` |
| `MID_CHECK_COUNT` | `Set` | `2` | Checks using `CHECK_MULT_MID` |
| `FINAL_CHECK_PULSE_HZ` | `Set` | `2.0 Hz` | Final check stakes pulse (`<= 3.0 Hz`) |
| `INPUT_RUMBLE_WEAK` / `SEC` | `Set` | `0.30` / `0.07s` | Identical optional rumble for both `A` and `B` |
| `COLUMN_WIDTH` | `Set` | `760.0 px` | Width of each column (`PAY` and `DODGE`) |
| `COLUMN_GAP` | `Set` | `40.0 px` | Horizontal gap between `PAY` and `DODGE` |
| `COLUMN_COUNT` | `Set` | `2` | Two columns (`PAY`, `DODGE`) |
| `HEADER_PANEL_HEIGHT` | `Set` | `150.0 px` | Receipt header height |
| `SPLIT_BOARD_HEIGHT` | `Set` | `480.0 px` | Pay/Dodge columns height |
| `STATUS_STRIP_HEIGHT` | `Set` | `90.0 px` | Per-seat neutral cue strip height |
| `PANEL_GAP` | `Set` | `20.0 px` | Vertical gap between UI bands |
| `PANEL_GAP_COUNT` | `Set` | `2` | Gaps between header, board, and status strip |
| `ARENA_WIDTH` | `Derived` | `COLUMN_COUNT * COLUMN_WIDTH + COLUMN_GAP` | Total UI stack width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `HEADER_PANEL_HEIGHT + SPLIT_BOARD_HEIGHT + STATUS_STRIP_HEIGHT + PANEL_GAP_COUNT * PANEL_GAP` | Total UI stack height (`760.0 px <= 820.0 px`) |
| `TRAY_COLS` / `TRAY_ROWS` | `Set` | `4` / `2` | Portrait wrap grid per column (`4 * 2 >= MAX_PLAYERS`) |
| `BOT_LOCK_TIME_MIN` / `MAX` | `Set` | `0.9s` / `4.3s` | Seeded bot decision delay during `PICKING` |
| `BOT_PAY_PROB_MIN` / `MAX` | `Set` | `0.15` / `0.85` | Clamp on per-bot Pay probability |
| `BOT_PAY_BIAS_SPREAD` | `Set` | `0.18` | Per-bot personality offset around headcount equilibrium |
| `BOT_BOUNCE_SHIFT` | `Set` | `0.14` | Extra Pay tendency after previous check bounced |
| `BOT_COVER_SHIFT` | `Set` | `-0.10` | Extra Dodge temptation after previous check covered |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Required payer threshold uses `PAYERS_REQUIRED_3P..PAYERS_REQUIRED_8P` (`ceil(player_count / COLUMN_COUNT)`). Each column tray wraps up to `TRAY_COLS × TRAY_ROWS` portraits so even a unanimous `MAX_PLAYERS` table fits cleanly in one column.
- **Team / Role Markers:** Free-for-all—each revealed portrait keeps its character ink and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Events:** All seats lock simultaneously when `PICK_WINDOW_SEC` ends. Pressing both `A` and `B` on the exact same physics tick prefers `A` (PAY) deterministically so the outcome never depends on key polling order.
- **Repeated Presses:** Pressing `A` multiple times keeps PAY; pressing `B` multiple times keeps DODGE; both emit the identical neutral `"LOCKED"` bounce and identical optional rumble.
- **No Pick / Disconnected Pad:** Resolves as `NO_PICK` (counts as non-payer, earns `NO_PICK_COVERED_POINTS` if covered or `NO_PICK_BOUNCED_POINTS` if bounced) so an idle or disconnected player cannot stall a check or free-ride into first place.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (inputs ignored during `REVEAL` and `SETTLE`).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):**
  - `scripts/shared/phase_timer.gd` (repeating phase clock shared with *Lock It In!*).
  - `scripts/shared/secret_choice.gd` (per-seat absolute secret-choice store + identical neutral pulse + identical optional rumble shared with *Lock It In!*).
- **External Data / Assets:** `None` (procedural screen-print drawing + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` presses and choose picks directly from `rng` in game code.
- At setup, each bot draws a fixed personality offset in `-BOT_PAY_BIAS_SPREAD..+BOT_PAY_BIAS_SPREAD` around that headcount's equilibrium Pay rate.
- On each check's `PICKING` start, each bot schedules a lock delay in `BOT_LOCK_TIME_MIN..BOT_LOCK_TIME_MAX`, adjusts its Pay probability by `BOT_BOUNCE_SHIFT` if the previous check bounced or `BOT_COVER_SHIFT` if it covered (clamped to `BOT_PAY_PROB_MIN..BOT_PAY_PROB_MAX`), and locks `PAY` or `DODGE` via `SecretChoice`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Identical neutral `"LOCKED"` rubber-stamp bounce above the seat plate on every `A` or `B` press during `PICKING`.
- Crisp portrait stamp-in across `PAY` and `DODGE` columns on `REVEAL`, followed by an angled `"COVERED!"` (`Dark Teal`) or `"BOUNCED!"` (`Red`) stamp slam and micro-shake (`fx_rng`).
- Rising signed score callouts above bottom `SeatPlate`s and win/loss rig poses during `SETTLE`.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Five checks (`PICKING` + `REVEAL` + `SETTLE`) complete cleanly within `ROUND_DURATION` with zero overtime.
- [ ] **PASS if:** Pressing `A` twice leaves the choice as PAY, pressing `B` twice leaves the choice as DODGE, and both emit the exact same neutral on-screen cue and optional rumble with zero column leak during `PICKING`.
- [ ] **PASS if:** When `payers >= PAYERS_REQUIRED`, payers receive `PAY_COVERED_POINTS * mult` and dodgers receive `DODGE_COVERED_POINTS * mult`; when `payers < PAYERS_REQUIRED`, payers receive `PAY_BOUNCED_POINTS * mult` and dodgers receive `DODGE_BOUNCED_POINTS * mult`.
- [ ] **PASS if:** A seat that presses neither `A` nor `B` does not count toward `PAYERS_REQUIRED` and receives `NO_PICK_COVERED_POINTS * mult` if covered or `NO_PICK_BOUNCED_POINTS * mult` if bounced.
- [ ] **PASS if:** Two seats tied on final score are ranked with higher `checks_paid` first via `finish_with_sort_keys()`, and seats tied on both share rank.
- [ ] **PASS if:** When all `MAX_PLAYERS` seats pick the same column, all portraits and `P1`–`P8` tags fit cleanly inside `TRAY_COLS × TRAY_ROWS` at both `1920x1080` and `1280x720`.
