# #9 True Colors!

> Status: `playable`  
> Scene: `res://minigames/009_true_colors/true_colors.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#9` |
| Title | `True Colors!` |
| Inspiration | Runbow · Color-Sweep Tower |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Survival` |
| Intro Objective | `Climb the tower for flags. Avoid platforms matching the light.` |
| Controls Hint | `STICK: Run   A: Jump (Double Jump)` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` fixed single-screen tower arena.
- **Arena Geometry:** Centered multi-tier tower (`ARENA_WIDTH × ARENA_HEIGHT`) with a solid neutral ground floor, `TIER_COUNT` climbing tiers of color-coded platforms (`RED` diagonal stripes, `DARK_TEAL` dots, `MUSTARD` chevrons), and a summit flag perch that alternates across three high ledges after each capture.
- **Surface & Palette:**
  - Background washes gently to the currently **active light color** (pale tint so `CharacterRig` silhouettes stay razor-crisp), with a sweeping vertical light bar crossing from left to right on every switch and a `"NEXT"` color preview badge on the upper-left wall!
  - Platforms matching the active light vanish to faint dashed outlines (non-solid); the other two color/pattern platforms stay bold and solid.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Run left/right at `RUN_SPEED` with snappy air control.
- **Action (`A` / `confirm`):** Jump (`JUMP_VELOCITY`), with one crisp mid-air double-jump (`MAX_JUMPS`) for agile tower recovery.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `CLIMBING` | Round start; or floor reset completes | Move: run left/right and jump/double-jump across solid platforms · Act: grab summit flags · Affect: none (players pass cleanly through each other for fair platforming) · Score: `+FLAG_POINTS` per summit flag grabbed | Platform beneath them vanishes when the light matches its color; falling below ground line resets them to the ground floor | Falls below ground line → resets cleanly to ground floor (`CLIMBING`) |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`CLIMBING`)** | Box `PLAYER_HALF_W × PLAYER_HEIGHT` | Gravity (`GRAVITY`) + stick run + `A` jump (`MAX_JUMPS`) | Passes cleanly through rivals | Clamped horizontally inside tower walls; falling below `FALL_RESET_Y` snaps to bottom neutral floor | Lands on one-way solid platforms (whose color != active light); touching active Flag awards `FLAG_POINTS` |
| **Color Platform** | Rect `PLAT_WIDTH × PLAT_HEIGHT` | Static; toggles solid vs ghosted as the vertical light bar sweeps past its X position | Supports players descending from above when solid; non-solid when matching active light | Inside tower bounds | Distinct surface pattern per color (`RED` stripes, `TEAL` dots, `MUSTARD` chevrons) |
| **Summit Flag** | Circle `FLAG_RADIUS` | Static at one of the upper perches until captured, then relocates to another perch | Awards `FLAG_POINTS` to capturing seat and spawns burst + callout | Mounted above top tier | Never overlaps disappearing floor |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced along the solid neutral bottom floor.
- **Player Respawn:** Falling below the bottom gap snaps the player cleanly back onto the neutral bottom floor with zero death delay so everyone keeps climbing.
- **Object / Hazard Spawns:** Summit Flag spawns on a seeded high perch and cycles across left, center, and right upper perches on each capture. Color sweep cycles cleanly every `SWEEP_INTERVAL` (speeding up in `FINAL_SPRINT`).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `CLIMB` | `CLIMB_PHASE_DURATION` | Stick + `A` jump | Sweeping light switches active hidden color every `SWEEP_INTERVAL` with clear `"NEXT"` preview; players climb to capture relocating summit flags | `FINAL_SPRINT` |
| `FINAL_SPRINT` | `FINAL_SPRINT_SEC` | Stick + `A` jump | Light sweeps faster (`FINAL_SWEEP_INTERVAL`) and flags award `FINAL_FLAG_POINTS` | Round End |

- **Escalation:** Faster sweeps and bonus summit flags in `FINAL_SPRINT` reward reading the `"NEXT"` preview badge ahead of time.
- **Anti-Stall Rule:** Neutral ground floor and double-jump guarantee every player can always climb regardless of which color is currently hidden.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** `Score` (total flag points captured).
- **Final Ranking (1st → Last):** Descending by flag points, with highest current tower elevation breaking ties via `finish_with_sort_keys([score, elevation])` (`Individual` scoring).
- **In-Round Tiebreakers:** Higher tower height at the buzzer breaks ties on score; exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `60.0s` | Total round length |
| `FINAL_SPRINT_SEC` | `Set` | `15.0s` | Faster sweeps + bonus flags |
| `CLIMB_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_SPRINT_SEC` | Main climb phase (`45.0s`) |
| `TOWER_INNER_WIDTH` | `Set` | `1520.0 px` | Tower interior width |
| `TOWER_INNER_HEIGHT` | `Set` | `720.0 px` | Tower interior height |
| `WALL_PAD` | `Set` | `20.0 px` | Tower frame border |
| `ARENA_WIDTH` | `Derived` | `TOWER_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `TOWER_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `TIER_COUNT` | `Set` | `4` | Climbing tiers above ground floor |
| `PLAT_WIDTH` / `HEIGHT` | `Set` | `230.0 px` / `28.0 px` | Platform dimensions |
| `PLAYER_HALF_W` / `HEIGHT` | `Set` | `28.0 px` / `96.0 px` | Side-view platformer collider |
| `RUN_SPEED` | `Set` | `380.0 px/s` | Horizontal run speed |
| `GRAVITY` | `Set` | `1750.0 px/s^2` | Downward gravity |
| `JUMP_VELOCITY` | `Set` | `-680.0 px/s` | Upward jump impulse |
| `MAX_JUMPS` | `Set` | `2` | Ground jump plus one air jump |
| `SWEEP_INTERVAL` | `Set` | `3.6s` | Delay between color light sweeps |
| `FINAL_SWEEP_INTERVAL` | `Set` | `2.5s` | Faster sweep cadence in `FINAL_SPRINT` |
| `SWEEP_BAR_DURATION` | `Set` | `0.85s` | Time light bar takes to cross tower left-to-right |
| `FLAG_RADIUS` | `Set` | `42.0 px` | Flag capture radius |
| `FLAG_POINTS` | `Set` | `1` | Points per flag in `CLIMB` |
| `FINAL_FLAG_POINTS` | `Set` | `2` | Points per flag in `FINAL_SPRINT` |
| `FALL_RESET_Y` | `Derived` | `TOWER_INNER_HEIGHT + 20.0` | Bottom threshold snapping player to ground floor (`740.0 px`) |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. Non-blocking player pass-through keeps full-room platforming responsive and fair.
- **Team / Role Markers:** Free-for-all—distinct platform patterns (`RED` stripes, `TEAL` dots, `MUSTARD` chevrons) plus `"NEXT"` indicator make color switches readable even for colorblind viewers.

---

## 11. Edge Cases

- **Standing on Platform as Sweep Bar Crosses:** The instant the sweeping bar passes a platform's center X and matches its color, the platform turns ghosted and any player standing on it begins falling cleanly (still able to use their air jump!).
- **Simultaneous Flag Capture:** If two players touch the flag on the same physics tick, both receive `FLAG_POINTS` before the flag relocates.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural patterned tower, light sweep, flags + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and navigate upward using `rng`-seeded platform preferences.
- Each bot targets the nearest solid platform one tier higher (preferring platforms that do NOT match the `"NEXT"` light color when a sweep is imminent), jumps across gaps, and races directly to the active Summit Flag once on the top tiers.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Vertical colored light beam sweeping left-to-right across the tower + `"NEXT"` color/pattern badge on the upper-left.
- Patterned solid platforms vs dashed ghosted outlines.
- Starburst + `"+FLAG_POINTS"` callout on every flag capture.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every platform has a distinct geometric pattern matching its color (`RED`, `TEAL`, `MUSTARD`) and turns non-solid when the sweeping light matches it.
- [ ] **PASS if:** Falling below the tower resets the player cleanly to the ground floor without getting stuck.
- [ ] **PASS if:** Touching the Summit Flag awards `FLAG_POINTS` (or `FINAL_FLAG_POINTS`) and relocates the flag to another perch.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
