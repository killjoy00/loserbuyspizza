# #55 Kitchen Circuit!

> Status: `playable`  
> Scene: `res://minigames/055_kitchen_circuit/kitchen_circuit.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#55` |
| Title | `Kitchen Circuit!` |
| Inspiration | Micro Machines · Tabletop Racing |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Race` |
| Intro Objective | `Race the countertop. Catch the open drawer shortcut.` |
| Controls Hint | `STICK: Steer   A: Turbo Boost` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` single-screen countertop racing circuit.
- **Arena Geometry:** Full-screen rounded-rectangle kitchen countertop (`ARENA_WIDTH × ARENA_HEIGHT`) looping clockwise around a central cutting-board island (`ISLAND_WIDTH × ISLAND_HEIGHT`). A sliding **Cutlery Drawer Shortcut** cuts vertically through the center island and periodically slides open (`DRAWER_OPEN_SEC`) to let trailing or daring racers shave off half a lap!
- **Surface & Palette:**
  - Track Surface: warm `Paper (#FBF4E1)` counter with crisp `Navy (#212F3C)` racing curbs and bold checkered start/finish stripe on the lower straightaway.
  - Center Island: `Dark Teal (#3D7674)` cutting board with `Navy` outline and wood-grain hatch lines.
  - Drawer Shortcut: bright `Mustard (#E3A73D)` plank bridge that slides open with `"SHORTCUT OPEN!"` arrows and flashes `Red (#D85036)` at `DRAWER_WARN_HZ` just before closing.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Steer directly toward the desired heading (`CAR_SPEED`, responsive arcade steering with mild corner drift).
- **Action (`A` / `confirm`):** Turbo Boost (`BOOST_IMPULSE` on `BOOST_COOLDOWN`) to rocket out of hairpins or zip across the opening drawer shortcut.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `RACING` | Round start | Move: steer around countertop and boost with `A` · Act: cross ordered track checkpoints and cut through the open drawer shortcut · Affect: rub fenders with nearby racers (soft bump separation) · Score: earn `CHECKPOINT_POINT` per ordered checkpoint crossed (and `LAP_BONUS` per completed lap) | Soft fender bumps; bouncing off counter walls slows momentum slightly | Round ends |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Racer** | Circle `PLAYER_RADIUS` | Arcade steering + `A` turbo (`TopdownMover`) | Soft bumper separation (`BUMP_PUSH`) so wide hairpins feel physical without locking up | Clamped inside outer counter and outside closed center island | Advances ordered checkpoints; entering open drawer shortcut skips directly across the island |
| **Cutlery Drawer Shortcut** | Rect `DRAWER_WIDTH` × `ISLAND_HEIGHT` | Cycles smoothly between `CLOSED`, `OPEN`, and `CLOSING_WARN` every `DRAWER_CYCLE_SEC` | When `OPEN` or `CLOSING_WARN`, players drive cleanly through the island gap; if caught as it closes, safely nudged onto the nearest lane | Centered inside island | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Staggered two-by-four starting grid just behind the lower checkered start/finish line facing right.
- **Player Respawn:** `None` (no out-of-bounds elimination; players stay on screen the entire race).
- **Object / Hazard Spawns:** Eight ordered track checkpoints ring the countertop clockwise; the Drawer Shortcut opens on its regular `DRAWER_CYCLE_SEC` cadence.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `RACE` | `MAIN_RACE_DURATION` | Stick + `A` | Players race clockwise around the countertop, cutting through the sliding drawer shortcut whenever it opens | `FINAL_LAP_SURGE` |
| `FINAL_LAP_SURGE` | `FINAL_SURGE_SEC` | Stick + `A` | Drawer stays open more frequently (`FINAL_DRAWER_MULT`) and boost cooldown tightens slightly for a photo-finish sprint | Round End |

- **Escalation:** `FINAL_LAP_SURGE` speeds up shortcut cycles so trailing racers can gamble on the center cut to overtake.
- **Anti-Stall Rule:** Continuous checkpoint progress rewards forward driving immediately; ordered checkpoint gates prevent reverse-lap exploits.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Progress score (`CHECKPOINT_POINT` per checkpoint crossed + `LAP_BONUS` per completed lap).
- **Final Ranking (1st → Last):** Descending by `[progress_score, distance_to_next_checkpoint_inv]` via `finish_with_sort_keys()` (monotonically aligned with `SeatPlate` score).
- **In-Round Tiebreakers:** Proximity to the next ordered checkpoint breaks exact score ties.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `60.0s` | Total race length |
| `FINAL_SURGE_SEC` | `Set` | `15.0s` | Closing sprint phase |
| `MAIN_RACE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_SURGE_SEC` | Main racing phase (`45.0s`) |
| `TRACK_INNER_WIDTH` | `Set` | `1520.0 px` | Countertop playable width |
| `TRACK_INNER_HEIGHT` | `Set` | `720.0 px` | Countertop playable height |
| `WALL_PAD` | `Set` | `20.0 px` | Countertop outer rail width |
| `ARENA_WIDTH` | `Derived` | `TRACK_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `TRACK_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `ISLAND_WIDTH` | `Set` | `860.0 px` | Central cutting board width |
| `ISLAND_HEIGHT` | `Set` | `250.0 px` | Central cutting board height |
| `DRAWER_WIDTH` | `Set` | `180.0 px` | Width of the sliding cutlery drawer shortcut |
| `DRAWER_CYCLE_SEC` | `Set` | `10.0s` | Full closed-to-open drawer cycle |
| `DRAWER_OPEN_SEC` | `Set` | `4.5s` | Duration drawer stays open each cycle |
| `DRAWER_WARN_SEC` | `Set` | `1.5s` | Warning flash before drawer shuts |
| `DRAWER_WARN_HZ` | `Set` | `2.5 Hz` | Drawer closing flash rate (`<= 3.0 Hz`) |
| `FINAL_DRAWER_MULT` | `Set` | `1.35` | Faster drawer cycle rate in `FINAL_LAP_SURGE` |
| `PLAYER_RADIUS` | `Set` | `34.0 px` | Racer footprint radius |
| `CAR_SPEED` | `Set` | `420.0 px/s` | Base cruising speed |
| `BOOST_IMPULSE` | `Set` | `460.0 px/s` | Turbo impulse on `A` |
| `BOOST_COOLDOWN` | `Set` | `1.6s` | Base cooldown between turbo boosts |
| `BUMP_PUSH` | `Set` | `140.0 px/s` | Soft fender rub push |
| `CHECKPOINT_COUNT` | `Set` | `8` | Ordered checkpoints around one full lap |
| `CHECKPOINT_POINT` | `Set` | `1` | Score per ordered checkpoint crossed |
| `LAP_BONUS` | `Set` | `2` | Extra score bonus upon completing a full lap |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; generous track lane clearance cleanly accommodates eight side-by-side characters around every hairpin.
- **Team / Role Markers:** Free-for-all; each racer rides a matching flat bumper ring with cast ink and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Caught Inside Closing Drawer:** Any racer inside the drawer rectangle when it shuts is smoothly ejected toward the nearer open straightaway (top or bottom) without getting stuck.
- **Shortcut Checkpoint Credit:** Driving through the open drawer shortcut cleanly advances the racer's next checkpoint index so lap completion registers immediately on crossing the finish line.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural flat kitchen countertop, cutting board, drawer, and checkered line + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots follow the clockwise waypoint loop with per-seat lateral lane offsets so packs look natural, steering straight through the Cutlery Drawer Shortcut whenever it is open and ahead of them.
- Bots fire Turbo Boost via `bot_play()` along straightaways and through the open shortcut.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Checkered lap burst ring + `"LAP X!"` callout on each finish-line crossing, `"SHORTCUT OPEN!"` arrow chevrons across the drawer, and turbo rings on boost.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Completing a full clockwise loop increments lap count and score, while driving backward across the finish line awards zero points.
- [ ] **PASS if:** When the drawer closes on a racer, the racer is cleanly pushed out onto the track and never trapped inside the island.
