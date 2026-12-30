# #58 Crowd Control!

> Status: `playable`  
> Scene: `res://minigames/058_crowd_control/crowd_control.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#58` |
| Title | `Crowd Control!` |
| Inspiration | Geometry Wars · Gate Detonation |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Survival` |
| Intro Objective | `Lure drones behind you, then cross a charged gate.` |
| Controls Hint | `STICK: Steer   A: Boost` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed full-arena view.
- **Arena Geometry:** Single rectangular walled arena (`ARENA_WIDTH × ARENA_HEIGHT`) containing `ACTIVE_GATE_COUNT` live laser gates (plus a `2X` Mega Gate in `SWARM_SURGE`) and a roving swarm of up to `MAX_DRONES` homing drones.
- **Surface & Palette:**
  - Floor: `Paper (#FBF4E1)` with crisp blueprint grid lines and `Navy (#212F3C)` frame border.
  - Charged Gates: twin `Dark Teal (#3D7674)` / `Navy` pylons joined by a bright `Mustard (#E3A73D)` energy beam (turns `Red (#D85036)` / `Mustard` for the `2X` Mega Gate during `SWARM_SURGE`).
  - Drones: compact `Red` diamond drones with `Navy` contours and tiny directional tail fins.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Steer freely in any direction at `PLAYER_SPEED` while herding chasing drones into a tight tail behind you.
- **Action (`A` / `confirm`):** Brief burst boost (`BOOST_IMPULSE`) on cooldown (`BOOST_COOLDOWN`) to slip across a gate ahead of rivals or dodge a closing drone pack.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start; or `STUNNED` ends | Move: steer at `PLAYER_SPEED` and boost with `A` · Act: cross charged gates to detonate drones · Affect: lure drones and contest gates (simultaneous triggers split gate points) · Score: earn `DRONE_POINT` per drone blasted (doubled on Mega Gate) | Touching a drone (when spawn shield is clear) triggers `STUNNED` | Touches drone while shield is clear → `STUNNED` |
| `STUNNED` | Touches a drone while shield is clear | Move: knockback slide only · Act: none (cannot trigger gates) · Affect: drones disperse to other targets · Score: none | Immune to further drone hits; flashes gently | `STUN_DURATION` expires → `ACTIVE` with `SHIELD_DURATION` invulnerability |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE` / `STUNNED`)** | Circle `PLAYER_RADIUS` | Stick steering + `A` boost (`TopdownMover`) | Soft separation so players don't stack identically | Clamped inside arena walls (`ARENA_WIDTH × ARENA_HEIGHT`) | **`ACTIVE` crossing Charged Gate:** arms `SIMULTANEOUS_WINDOW_SEC` blast window. **Touching Drone (shield clear):** enters `STUNNED`. |
| **Swarm Drone** | Circle `DRONE_RADIUS` | Homes toward nearest `ACTIVE` player at `DRONE_SPEED` with mild separation from other drones | If player is `ACTIVE` with shield clear, stuns player and bounces drone away | Clamped inside arena bounds | Destroyed inside `GATE_BLAST_RADIUS` when a Charged Gate detonates |
| **Charged Gate** | Line segment of length `GATE_LENGTH` (`GATE_TRIGGER_RADIUS` thick) | Static until triggered, then respawns at a clear seeded position after `GATE_RESPAWN_SEC` | First `ACTIVE` player crossing opens `SIMULTANEOUS_WINDOW_SEC`; any second `ACTIVE` player crossing before detonation joins the shared credit | Placed at least `GATE_WALL_MARGIN` from outer walls | Detonates all drones within `GATE_BLAST_RADIUS` and awards split points to triggering seats |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced around a center ring (`SPAWN_RING_RADIUS`) with initial `SHIELD_DURATION` protection.
- **Player Respawn:** `None` (no eliminations; stunned players recover in place with `SHIELD_DURATION` shield).
- **Object / Hazard Spawns:**
  - `ACTIVE_GATE_COUNT` Charged Gates spawn at well-separated seeded positions on round start.
  - Drones spawn along the arena perimeter every `DRONE_SPAWN_INTERVAL` (halved during `SWARM_SURGE`) up to `MAX_DRONES`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `HERDING` | `HERDING_PHASE_DURATION` | Stick + `A` boost | Drones spawn around perimeter and chase nearest `ACTIVE` players; crossing any Charged Gate blasts nearby drones after `SIMULTANEOUS_WINDOW_SEC` | `SWARM_SURGE` |
| `SWARM_SURGE` | `FINAL_SURGE_SEC` | Stick + `A` boost | Drone spawn cadence speeds up (`SURGE_SPAWN_MULT`) and a `MEGA_GATE_MULT` Mega Gate activates near center pulsing at `MEGA_GATE_PULSE_HZ` | Round End |

- **Escalation:** `SWARM_SURGE` floods the floor with dense drone clusters and adds the Mega Gate so trailing players can pull off a big comeback detonation.
- **Anti-Stall Rule:** Drones continuously pursue `ACTIVE` players and gates stay active across the arena, guaranteeing constant scoring opportunities.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** `Score` (total points from detonated drones).
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (explicit `Individual` scoring).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `FINAL_SURGE_SEC` | `Set` | `15.0s` | Final high-density surge window |
| `HERDING_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_SURGE_SEC` | Main herding phase (`30.0s`) |
| `ARENA_INNER_WIDTH` | `Set` | `1520.0 px` | Playable floor width |
| `ARENA_INNER_HEIGHT` | `Set` | `720.0 px` | Playable floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border wall width |
| `ARENA_WIDTH` | `Derived` | `ARENA_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ARENA_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `SPAWN_RING_RADIUS` | `Set` | `220.0 px` | Initial player spawn ring |
| `PLAYER_RADIUS` | `Set` | `38.0 px` | Player collision radius |
| `PLAYER_SPEED` | `Set` | `370.0 px/s` | Base steering speed |
| `BOOST_IMPULSE` | `Set` | `380.0 px/s` | Burst impulse on `A` press |
| `BOOST_COOLDOWN` | `Set` | `1.35s` | Cooldown between boosts |
| `STUN_DURATION` | `Set` | `0.85s` | Recovery stun on touching a drone |
| `SHIELD_DURATION` | `Set` | `1.5s` | Post-stun and round-start drone immunity |
| `DRONE_RADIUS` | `Set` | `18.0 px` | Drone collision radius |
| `DRONE_SPEED` | `Set` | `215.0 px/s` | Drone homing speed (slower than players so herding works cleanly) |
| `MAX_DRONES` | `Set` | `28` | Maximum active drones on floor |
| `DRONE_SPAWN_INTERVAL` | `Set` | `0.65s` | Base drone spawn cadence |
| `SURGE_SPAWN_MULT` | `Set` | `0.5` | Spawn interval multiplier during `SWARM_SURGE` |
| `DRONE_POINT` | `Set` | `1` | Points per drone blasted by a standard gate |
| `MEGA_GATE_MULT` | `Set` | `2` | Point multiplier on the `SWARM_SURGE` Mega Gate |
| `ACTIVE_GATE_COUNT` | `Set` | `4` | Simultaneous standard gates |
| `GATE_LENGTH` | `Set` | `124.0 px` | Pylon-to-pylon laser length |
| `GATE_TRIGGER_RADIUS` | `Set` | `34.0 px` | Distance from beam segment to trigger gate |
| `GATE_WALL_MARGIN` | `Set` | `140.0 px` | Minimum gate clearance from outer walls |
| `GATE_BLAST_RADIUS` | `Set` | `265.0 px` | Detonation radius around triggered gate |
| `SIMULTANEOUS_WINDOW_SEC` | `Set` | `0.12s` | Shared-credit window when two players hit one gate together |
| `GATE_RESPAWN_SEC` | `Set` | `1.8s` | Delay before a detonated gate respawns elsewhere |
| `MEGA_GATE_PULSE_HZ` | `Set` | `2.2 Hz` | Mega Gate beam pulse rate (`<= 3.0 Hz`) |
| `BOT_MIN_HERD_TO_DETONATE` | `Set` | `3` | Nearby drones a bot tries to gather before slicing a gate |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. `MAX_DRONES` and `ACTIVE_GATE_COUNT` scale naturally into contested gate battles as headcount grows, with split-point sharing keeping simultaneous gate collisions fair.
- **Team / Role Markers:** Free-for-all—every character keeps its cast ink, full arena scale per [_SHARED_RULES.md](_SHARED_RULES.md), and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Gate Crossing:** Any `ACTIVE` players who cross a triggered gate within `SIMULTANEOUS_WINDOW_SEC` split the total blast points by integer division, with any remainder points awarded in trigger order (tiebreak by seat index) so exact total points are conserved.
- **Zero-Drone Gate Trigger:** Crossing a gate with no drones inside `GATE_BLAST_RADIUS` still detonates and respawns the gate cleanly without points so players can tactically deny a rival's gate.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (scoring stops immediately when timer hits zero).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd) + [`TopdownMover`](../../scripts/shared/topdown_mover.gd)
- **External Data / Assets:** `None` (procedural screen-print arena, gates, and drones + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and steer using `rng`-seeded heuristics.
- When fewer than `BOT_MIN_HERD_TO_DETONATE` drones are trailing within `GATE_BLAST_RADIUS`, a bot arcs loosely around nearby drones to gather a tail while dodging imminent contact; once holding a tail (or when a nearby gate already has a dense drone cluster), the bot slices straight through the highest-value active gate (preferring the Mega Gate in `SWARM_SURGE`) and triggers `A` boost to beat rivals to it.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Expanding `Mustard`/`Paper` shockwave ring + drone pop bursts + micro-shake (`fx_rng`) on gate detonation.
- Rising `"+N"` (or `"SPLIT +N!"` when shared) cutout callouts at the gate center.
- Brief `Red` stun stars + translucent shield ring when recovering from a drone hit.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Drones home toward the nearest `ACTIVE` player and stun players cleanly on contact when shield is clear, granting `SHIELD_DURATION` afterward.
- [ ] **PASS if:** Crossing a Charged Gate detonates all drones within `GATE_BLAST_RADIUS`, awards points, and respawns a new gate after `GATE_RESPAWN_SEC`.
- [ ] **PASS if:** Two `ACTIVE` players crossing the same gate within `SIMULTANEOUS_WINDOW_SEC` split the blast points with total points conserved.
- [ ] **PASS if:** During `SWARM_SURGE`, drone spawn rate accelerates and the `2X` Mega Gate awards `MEGA_GATE_MULT * DRONE_POINT` per drone.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical final rankings.
