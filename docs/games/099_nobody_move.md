# #99 Nobody Move!

> Status: `playable`  
> Scene: `res://minigames/099_nobody_move/nobody_move.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#99` |
| Title | `Nobody Move!` |
| Inspiration | Red Light, Green Light |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Precision` |
| Intro Objective | `Sprint while the light looks away. Freeze before red.` |
| Controls Hint | `STICK: Sprint   A: Quick Hop` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed long-hallway sprint view (left to right).
- **Arena Geometry:** Single horizontal gallery hall (`ARENA_WIDTH × ARENA_HEIGHT`) divided into `ZONE_COUNT` numbered floor zones between the left Start Line and right Finish Line, overlooked by a giant pivoting **Spotlight Sentinel** mounted on the right wall.
- **Surface & Palette:**
  - Hallway Floor: `Paper (#FBF4E1)` striped in alternating warm tones per zone, bounded by crisp `Navy (#212F3C)` walls and a checkered right Finish Line.
  - Spotlight States:
    - `GREEN`: Spotlight faces right (away from runners), hall badge glows `Dark Teal (#3D7674)` (`"MOVE!"`).
    - `WARN`: Spotlight pivots back with a crisp `Mustard (#E3A73D)` flicker (`WARN_FLICKER_HZ`, `<= 3.0 Hz`) and `"WATCH OUT!"` banner.
    - `RED`: Wide `Red (#D85036)` searchlight cone floods the entire hall (`"FREEZE!"`).

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Sprint right (and slightly up/down to stay in your lane) at `SPRINT_SPEED` while the light is `GREEN` or `WARN`. Release the stick completely before `RED` locks in!
- **Action (`A` / `confirm`):** Quick Hop (`HOP_IMPULSE` on `HOP_COOLDOWN`) for a bold burst of ground—risky if `WARN` flashes mid-hop!
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `RUNNING` | Round start; or penalty recovery ends | Move: sprint and hop toward the Finish Line · Act: stop dead still before `RED` locks in · Affect: none (players sprint in parallel lanes) · Score: live distance progress (`MAX_DISTANCE_SCORE`) plus finish-order bonus (`FINISH_BONUS_BASE`) upon crossing | Moving above `MOVE_TOLERANCE` during active `RED` triggers `CAUGHT` and pushes player back one full zone | Crosses Finish Line → `FINISHED`; caught moving during `RED` → `CAUGHT` |
| `CAUGHT` | Detected moving during `RED` | Move: slides back one full floor zone · Act: none · Affect: none · Score: distance score drops cleanly with zone setback | Brief red spotlight circle + `"CAUGHT!"` callout | `CAUGHT_HOLD_SEC` expires → `RUNNING` |
| `FINISHED` | Crosses right Finish Line | Move: cheers safely behind the Finish Line · Act: none · Affect: none · Score: locks in `MAX_DISTANCE_SCORE` + remaining finish-order bonus | Celebratory win pose | Round ends when everyone finishes or timer expires |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Runner** | Circle `PLAYER_RADIUS` | Responsive sprint + quick hop with sharp braking (`BRAKE_DECEL`) | Parallel lane separation keeps all runners cleanly visible | Clamped inside hallway walls | Reaching Finish Line enters `FINISHED` and awards finish-order bonus |
| **Spotlight Sentinel** | Full-hall searchlight cone | Seeded variable-length `GREEN` → `WARN` → `RED` cycles so players cannot count beats mechanically | During `RED` (after `RED_GRACE_SEC`), catches any `RUNNING` player whose velocity or stick exceeds `MOVE_TOLERANCE` and sends them back one zone | Mounted on right end wall | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced vertically behind the left Start Line facing right.
- **Player Respawn:** `None` (caught players slide back one floor zone cleanly in-place).
- **Object / Hazard Spawns:** Spotlight Sentinel begins in `GREEN` with seeded variable phase durations (`GREEN_MIN_SEC`–`GREEN_MAX_SEC`, `RED_MIN_SEC`–`RED_MAX_SEC`).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `GREEN` | `GREEN_MIN_SEC`–`GREEN_MAX_SEC` (seeded) | Stick + `A` | Spotlight looks away; runners sprint and hop across zones toward the Finish Line | `WARN` |
| `WARN` | `WARN_SEC` | Stick + `A` (brake now!) | Spotlight pivots with a crisp Mustard warning flicker (`WARN_FLICKER_HZ`) | `RED` |
| `RED` | `RED_MIN_SEC`–`RED_MAX_SEC` (seeded) | None (stay frozen!) | After `RED_GRACE_SEC`, any movement above `MOVE_TOLERANCE` sends the runner back one zone | `GREEN` |

- **Escalation:** In the closing `FINAL_SPRINT_SEC`, `WARN_SEC` tightens slightly (`FINAL_WARN_MULT`) so stopping on a dime becomes extra tense.
- **Anti-Stall Rule:** `ROUND_DURATION` rewards bold sprinting with immediate finish-order bonuses (`FINISH_BONUS_BASE`) for the earliest finishers.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All active seats cross the Finish Line (short `WIN_HOLD_SEC` finish), OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Live score (zero up to `MAX_DISTANCE_SCORE` distance progress across the hall, plus finish-order bonus upon crossing so `1st` across strictly has the highest `SeatPlate` score!).
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact score ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `FINAL_SPRINT_SEC` | `Set` | `15.0s` | Tighter closing spotlight tempo |
| `WIN_HOLD_SEC` | `Set` | `1.1s` | Brief finish celebration once all cross |
| `HALL_INNER_WIDTH` | `Set` | `1520.0 px` | Gallery hall width |
| `HALL_INNER_HEIGHT` | `Set` | `720.0 px` | Gallery hall height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer gallery wall border |
| `ARENA_WIDTH` | `Derived` | `HALL_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `HALL_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `ZONE_COUNT` | `Set` | `5` | Number of floor setback zones between Start and Finish |
| `START_MARGIN_X` | `Set` | `110.0 px` | Left Start Line offset |
| `FINISH_MARGIN_X` | `Set` | `150.0 px` | Right Finish Line offset (leaves room for Spotlight Sentinel) |
| `PLAYER_RADIUS` | `Set` | `32.0 px` | Runner collision radius |
| `SPRINT_SPEED` | `Set` | `335.0 px/s` | Base sprinting speed |
| `BRAKE_DECEL` | `Set` | `2400.0 px/s^2` | Crisp stop deceleration on stick release |
| `HOP_IMPULSE` | `Set` | `370.0 px/s` | Quick Hop burst on `A` |
| `HOP_COOLDOWN` | `Set` | `1.15s` | Cooldown between hops |
| `GREEN_MIN_SEC` / `GREEN_MAX_SEC` | `Set` | `1.5s` / `3.2s` | Randomized green-light sprint duration |
| `WARN_SEC` | `Set` | `0.62s` | Crisp mustard warning flicker before red |
| `FINAL_WARN_MULT` | `Set` | `0.82` | Slightly tighter warning window in closing stretch |
| `RED_MIN_SEC` / `RED_MAX_SEC` | `Set` | `1.3s` / `2.3s` | Randomized red-light freeze duration |
| `RED_GRACE_SEC` | `Set` | `0.16s` | Input forgiveness window right as red snaps on |
| `MOVE_TOLERANCE` | `Set` | `42.0 px/s` | Velocity threshold above which a runner is caught moving |
| `CAUGHT_HOLD_SEC` | `Set` | `0.65s` | Brief setback slide freeze when caught |
| `WARN_FLICKER_HZ` | `Set` | `2.6 Hz` | Mustard warning flicker rate (`<= 3.0 Hz`) |
| `MAX_DISTANCE_SCORE` | `Set` | `100` | Distance progress percentage at the Finish Line |
| `FINISH_BONUS_BASE` | `Set` | `20` | Extra points for crossing first (decrements cleanly per finisher) |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; parallel lane spacing guarantees clear sightlines at eight players.
- **Team / Role Markers:** Free-for-all; every runner retains full arena scale, cast ink, and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Caught Inside Zone One:** Zone setback clamps cleanly at the Start Line so players never exit the hall.
- **Simultaneous Finish Crossing:** Two runners crossing the Finish Line on the exact same tick receive the same finish-order bonus.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`; if all remaining active seats have finished after someone leaves, `_on_seat_leaving()` triggers `WIN_HOLD_SEC`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural gallery floor, zones, checkered line, and spotlight sentinel + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots sprint right (and occasionally hop via `bot_play()`) during `GREEN`, release input early during `WARN` (with `bot_play()` reaction delay creating natural close calls and occasional slips at easier bot levels), and stay frozen during `RED`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Sweeping searchlight cone, huge `"MOVE!"` / `"WATCH OUT!"` / `"FREEZE!"` status banner, red spotlight ring + `"CAUGHT!"` callout on setback, and checkered confetti ring on finish.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Moving during `RED` (after `RED_GRACE_SEC`) sends the runner back one zone and reduces their live distance score cleanly.
- [ ] **PASS if:** Crossing the Finish Line awards `MAX_DISTANCE_SCORE` plus descending finish-order bonus, and all-bot rounds finish cleanly.
