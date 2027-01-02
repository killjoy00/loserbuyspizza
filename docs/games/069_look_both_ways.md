# #69 Look Both Ways!

> Status: `playable`  
> Scene: `res://minigames/069_look_both_ways/look_both_ways.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#69` |
| Title | `Look Both Ways!` |
| Inspiration | Crossy Road · Street Crossing |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Race` |
| Intro Objective | `Cross six traffic lanes to board the bus.` |
| Controls Hint | `STICK: Move   A: Hop Dash` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed non-scrolling avenue view.
- **Arena Geometry:** Single fixed street arena (`ARENA_WIDTH × ARENA_HEIGHT`) divided horizontally into a bottom **Start Curb** (`CURB_HEIGHT`), `LANE_COUNT` bidirectional traffic lanes (`LANE_HEIGHT` each), and a top **Bus Stop Curb** (`CURB_HEIGHT`) where the city bus awaits boarding.
- **Surface & Palette:**
  - Start & Bus Curbs: `Paper (#FBF4E1)` sidewalks with `Navy (#212F3C)` curb lines and crosswalk stripes; the City Bus sits along the top curb in bright `Mustard (#E3A73D)` with `Dark Teal (#3D7674)` windows.
  - Roadway: warm muted asphalt-tinted `Paper` with dashed lane dividers.
  - Traffic Vehicles: crisp `Red (#D85036)`, `Dark Teal`, and `Navy` flat-vector sedans, vans, and delivery trucks with directional headlights.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Walk freely in any direction (`WALK_SPEED`); players may overlap cleanly while waiting at the Start Curb so nobody gets boxed in.
- **Action (`A` / `confirm`):** Quick Hop Dash (`HOP_IMPULSE` on `HOP_COOLDOWN`) to dart across a tight traffic gap.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `CROSSING` | Round start; or returns from boarding | Move: run and hop across traffic lanes · Act: dodge traffic and reach the top Bus Stop Curb · Affect: none (players pass smoothly past each other at curbs) · Score: earn `BOARD_POINTS` (or `FINAL_BOARD_POINTS` during `FINAL_BUS`) upon reaching the Bus Stop | Getting bumped by a vehicle sends you back one lane with brief `HIT_SHIELD_SEC` invulnerability | Touches top Bus Stop Curb → teleports back to Start Curb with score; hit by vehicle → bumped back one lane |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Pedestrian** | Circle `PLAYER_RADIUS` | Stick walking + `A` hop (`TopdownMover`) | Free overlap so nobody gets pinned at the curb | Clamped inside avenue bounds | Reaching Bus Stop Curb awards points and resets to Start Curb; touching a vehicle knocks player back one lane (`LANE_HEIGHT`) |
| **Traffic Vehicle** | Rect `CAR_WIDTH` × `CAR_HEIGHT` | Cruises horizontally across its assigned lane at lane speed (`TRAFFIC_SPEED_MIN`–`TRAFFIC_SPEED_MAX`), wrapping seamlessly | If player lacks `HIT_SHIELD_SEC`, nudges player back one lane and triggers squash + `"HONK!"` callout | Wraps smoothly to opposite avenue edge | Maintains safe lane spacing (`CAR_GAP_MIN`) |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced along the bottom Start Curb facing upward.
- **Player Respawn:** Instant clean reset to the bottom Start Curb after each bus boarding, with brief `SPAWN_SHIELD_SEC` protection.
- **Object / Hazard Spawns:** Every lane initializes with deterministic seeded vehicle convoys moving in alternating directions (left/right) with guaranteed crossing gaps.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `RUSH_HOUR` | `MAIN_CROSS_DURATION` | Stick + `A` | Players weave across `LANE_COUNT` traffic lanes to board the top bus for `BOARD_POINTS` per trip | `FINAL_BUS` |
| `FINAL_BUS` | `FINAL_BUS_SEC` | Stick + `A` | Traffic speeds up (`FINAL_SPEED_MULT`) and every bus boarding scores `FINAL_BOARD_POINTS` | Round End |

- **Escalation:** `FINAL_BUS` turns the top bus sign `Red` (`"FINAL BUS!"`) and doubles boarding points while accelerating traffic.
- **Anti-Stall Rule:** Fixed short round length (`ROUND_DURATION`) and forgiving one-lane knockback reward bold dashes into gaps immediately.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Total bus boarding score.
- **Final Ranking (1st → Last):** Descending by `[boarding_score, furthest_upward_progress]` via `finish_with_sort_keys()`.
- **In-Round Tiebreakers:** Highest current lane progress breaks exact score ties.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `30.0s` | Snappy total round length |
| `FINAL_BUS_SEC` | `Set` | `10.0s` | Closing double-point bus window |
| `MAIN_CROSS_DURATION` | `Derived` | `ROUND_DURATION - FINAL_BUS_SEC` | Standard crossing phase (`20.0s`) |
| `ROAD_INNER_WIDTH` | `Set` | `1520.0 px` | Street crossing width |
| `CURB_HEIGHT` | `Set` | `96.0 px` | Top bus curb and bottom start curb height |
| `LANE_COUNT` | `Set` | `6` | Horizontal traffic lanes |
| `LANE_HEIGHT` | `Set` | `88.0 px` | Height per traffic lane |
| `ROAD_INNER_HEIGHT` | `Derived` | `CURB_HEIGHT * 2.0 + LANE_COUNT * LANE_HEIGHT` | Total street height (`720.0 px`) |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border trim |
| `ARENA_WIDTH` | `Derived` | `ROAD_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ROAD_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `30.0 px` | Pedestrian hitbox radius |
| `WALK_SPEED` | `Set` | `360.0 px/s` | Base walking speed |
| `HOP_IMPULSE` | `Set` | `420.0 px/s` | Quick hop boost on `A` |
| `HOP_COOLDOWN` | `Set` | `0.85s` | Cooldown between hops |
| `HIT_SHIELD_SEC` | `Set` | `0.75s` | Brief invulnerability after a one-lane bump |
| `SPAWN_SHIELD_SEC` | `Set` | `0.45s` | Brief protection on returning to Start Curb |
| `CAR_WIDTH` | `Set` | `132.0 px` | Base vehicle length |
| `CAR_HEIGHT` | `Set` | `54.0 px` | Vehicle width within lane |
| `CAR_GAP_MIN` | `Set` | `240.0 px` | Minimum guaranteed open gap between vehicles |
| `TRAFFIC_SPEED_MIN` / `TRAFFIC_SPEED_MAX` | `Set` | `175.0 px/s` / `320.0 px/s` | Per-lane vehicle cruise speed range |
| `FINAL_SPEED_MULT` | `Set` | `1.22` | Traffic speed boost during `FINAL_BUS` |
| `BOARD_POINTS` | `Set` | `1` | Points per boarding in `RUSH_HOUR` |
| `FINAL_BOARD_POINTS` | `Set` | `2` | Points per boarding in `FINAL_BUS` |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; allowing curb overlap keeps eight players moving smoothly without traffic-jam body-blocking.
- **Team / Role Markers:** Free-for-all; every character retains full scale, cast ink, and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Bumped While On First Lane:** Knockback clamps cleanly onto the Start Curb (`CURB_HEIGHT`) so players never leave the arena.
- **Simultaneous Bus Boarding:** Multiple players touching the Bus Stop Curb on the same tick all score independently.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural flat avenue, crosswalks, vehicles, and city bus + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots scan the lane directly ahead for approaching vehicles within danger lookahead; when clear, they sprint upward (and hop with `A` through `bot_play()` across wider lanes); when blocked, they wait or sidestep cleanly toward an open gap.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Bus door flash + `"BOARDED!"` callout and mustard ring on every trip, `"HONK!"` squash ring on car bump, and `"FINAL BUS!"` badge during closing stretch.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Reaching the top Bus Stop Curb awards `BOARD_POINTS` (`FINAL_BOARD_POINTS` during `FINAL_BUS`) and cleanly returns the player to the bottom Start Curb.
- [ ] **PASS if:** Getting hit by traffic moves the player back at most one lane (`LANE_HEIGHT`) and never traps them outside the arena.
