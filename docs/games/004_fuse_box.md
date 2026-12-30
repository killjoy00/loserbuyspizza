# #4 Fuse Box!

> Status: `playable`  
> Scene: `res://minigames/004_fuse_box/fuse_box.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#4` |
| Title | `Fuse Box!` |
| Inspiration | Bomberman · Circuit Wire Routing |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Combat` |
| Intro Objective | `Drop charges on wires and rotate junctions to steer blasts.` |
| Controls Hint | `STICK: Walk Wires   A: Drop Charge   B: Rotate Junction` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed single-screen circuit board grid.
- **Arena Geometry:** Centered `GRID_COLS × GRID_ROWS` wire-junction grid (`TILE_SIZE` per cell, total footprint `ARENA_WIDTH × ARENA_HEIGHT`). Every tile holds a copper wire junction (`STRAIGHT`, `CORNER`, `T`, or `CROSS`) that conducts live blasts along connected ports and can be rotated ninety degrees clockwise by pressing `B`!
- **Surface & Palette:**
  - Board floor: `Paper (#FBF4E1)` with subtle blueprint panel lines and `Navy (#212F3C)` breaker-box border.
  - Dormant copper wires: `Dark Teal (#3D7674)` tracks with `Navy` outlines; **armed preview paths** pulse bright `Mustard (#E3A73D)` / `Red (#D85036)` at `WIRE_PULSE_HZ` (`<= 3.0 Hz`) along the exact tiles the charge will blast!
  - Detonating electrical arc: bold `Red`/`Mustard` lightning ribbon across all connected tiles up to `BLAST_RANGE` hops!

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Walk freely across the circuit board at `PLAYER_SPEED`.
- **Action (`A` / `confirm`):** Drop an armed electrical charge on your current grid tile (up to `MAX_ACTIVE_CHARGES` active at once per seat; detonates after `FUSE_DURATION`).
- **Secondary (`B` / `cancel`):** Rotate the wire junction under your feet clockwise by one quarter-turn (on `ROTATE_COOLDOWN`), immediately re-routing any live fuse's glowing preview path!
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start; or `RESPAWNING` ends | Move: walk board at `PLAYER_SPEED` · Act: drop charges (`A`) and rotate junctions (`B`) · Affect: route blasts onto rival tiles · Score: `+KO_POINTS` per rival knocked out by your routed charge | Caught on a blasting wire tile (while spawn shield clear) → `RESPAWNING` | Hit by live blast → `RESPAWNING` |
| `RESPAWNING` | Hit by any live wire blast (including own blast!) | Move: none · Act: none · Affect: none · Score: none (self-KO awards zero points) | Re-enters at the safest perimeter tile after `RESPAWN_DURATION` with `SHIELD_DURATION` | `RESPAWN_DURATION` expires → `ACTIVE` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE`)** | Circle `PLAYER_RADIUS` | Free overhead movement (`PLAYER_SPEED`) | Soft separation | Clamped inside circuit board bounds | Standing on a blasting wire tile (shield clear) knocks player out (`RESPAWNING`) |
| **Wire Junction Tile** | Grid cell `TILE_SIZE × TILE_SIZE` | Static position; ports rotate clockwise on `B` press | Conducts live preview and blast current onto players standing on that tile | Grid boundaries terminate wire paths | Connects adjacent tiles whose touching ports both open toward each other |
| **Electrical Charge** | Circle `CHARGE_RADIUS` | Static on its tile for `FUSE_DURATION`, then blasts connected wires up to `BLAST_RANGE` tiles | Non-blocking so players can escape after dropping; blast knocks out any `ACTIVE` player on lit tiles | Placed on valid grid cells | Chain-detonates any other charge on its connected blast path! |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced around perimeter circuit tiles with brief `SHIELD_DURATION`.
- **Player Respawn:** Knocked-out players return after `RESPAWN_DURATION` at the unoccupied perimeter tile farthest from active blasts/charges with `SHIELD_DURATION`; equally safe tiles go to the one farthest from rivals.
- **Object / Hazard Spawns:** The `GRID_COLS × GRID_ROWS` board initializes with a seeded mix of `CORNER`, `T`, `STRAIGHT`, and `CROSS` junctions (`rng`) so rotating any tile bends active paths cleanly around corners.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `CIRCUIT_CLASH` | `MAIN_PHASE_DURATION` | Stick, `A` charge, `B` rotate | Players plant charges and spin junctions to redirect pulsing blasts around corners into rivals | `HIGH_VOLTAGE` |
| `HIGH_VOLTAGE` | `FINAL_VOLTAGE_SEC` | Stick, `A` charge, `B` rotate | Blast reach extends to `FINAL_BLAST_RANGE`, fuses shorten slightly (`FINAL_FUSE_DURATION`), and knockouts award `FINAL_KO_POINTS` | Round End |

- **Escalation:** `HIGH_VOLTAGE` turns single corner rotations into sweeping board-wide ambushes worth bonus points.
- **Anti-Stall Rule:** Fast fuses, chain-detonations, and quick edge respawns keep knockouts flowing continuously until `ROUND_DURATION`.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** `Score` (knockout points from routed blasts).
- **Final Ranking (1st → Last):** Descending by individual knockout score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `75.0s` | Total round length |
| `FINAL_VOLTAGE_SEC` | `Set` | `20.0s` | Final high-voltage escalation window |
| `MAIN_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_VOLTAGE_SEC` | Main clash phase (`55.0s`) |
| `GRID_COLS` / `GRID_ROWS` | `Set` | `9` / `5` | Circuit board junction grid |
| `TILE_SIZE` | `Set` | `144.0 px` | Wide junction cells so full characters never overlap neighboring rows |
| `WALL_PAD` | `Set` | `24.0 px` | Outer breaker-box frame |
| `ARENA_WIDTH` | `Derived` | `GRID_COLS * TILE_SIZE + 2.0 * WALL_PAD` | Total board width (`1344.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `GRID_ROWS * TILE_SIZE + 2.0 * WALL_PAD` | Total board height (`768.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `36.0 px` | Player footprint |
| `PLAYER_SPEED` | `Set` | `360.0 px/s` | Base walk speed across wires |
| `MAX_ACTIVE_CHARGES` | `Set` | `1` | Live charges per seat at once |
| `CHARGE_RADIUS` | `Set` | `24.0 px` | Charge token radius |
| `FUSE_DURATION` | `Set` | `2.1s` | Countdown before blast during `CIRCUIT_CLASH` |
| `FINAL_FUSE_DURATION` | `Set` | `1.6s` | Faster fuse during `HIGH_VOLTAGE` |
| `BLAST_ACTIVE_SEC` | `Set` | `0.38s` | Live electrical arc window |
| `BLAST_RANGE` | `Set` | `4` | Max wire hops from charge during `CIRCUIT_CLASH` |
| `FINAL_BLAST_RANGE` | `Set` | `6` | Extended wire reach during `HIGH_VOLTAGE` |
| `ROTATE_COOLDOWN` | `Set` | `0.25s` | Brief delay between `B` rotations |
| `WIRE_PULSE_HZ` | `Set` | `2.5 Hz` | Live preview wire pulse (`<= 3.0 Hz`) |
| `RESPAWN_DURATION` | `Set` | `1.4s` | Delay before returning at perimeter |
| `SHIELD_DURATION` | `Set` | `1.3s` | Post-respawn electrical shield |
| `KO_POINTS` | `Set` | `1` | Points per rival knockout |
| `FINAL_KO_POINTS` | `Set` | `2` | Points per knockout during `HIGH_VOLTAGE` |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. Wide `TILE_SIZE` cells keep junctions, charges, and full-scale characters crystal clear even at `MAX_PLAYERS`.
- **Team / Role Markers:** Free-for-all—each charge token carries its owner's character color and `P#` label.

---

## 11. Edge Cases

- **Self-Knockout:** Getting caught in your own blast knocks you out (`RESPAWNING`) and awards zero points (never negative or self-farming).
- **Simultaneous Overlapping Blasts:** If two rivals' blasts hit a victim on the same tick, the earlier-planted charge's owner (tiebreak by seat index) gets the knockout credit, and the victim enters `RESPAWNING` once.
- **Rotating a Junction Mid-Fuse:** Immediately updates the connected wire BFS preview on the very next physics tick so players see the redirected blast line in real time!
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural copper wire tiles, glowing previews, electrical blasts + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and navigate the grid via `rng`.
- If standing on a tile inside any active charge's glowing blast preview, a bot immediately sprints to the nearest safe tile (or presses `B` to rotate the junction away if trapped!). Otherwise, bots move within a couple tiles of a rival, plant a charge (`A`), and step back (occasionally tapping `B` to bend a corner toward a rival).

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Glowing pulsing preview current along every wire tile connected to an armed charge.
- Snappy quarter-turn rotation burst on `B`, blinding `Red`/`Mustard` lightning arc + micro-shake (`fx_rng`) on detonation, and rising `"+KO_POINTS"` / `"+FINAL_KO_POINTS"` callouts.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Pressing `B` rotates the current wire junction clockwise and immediately updates the connected blast preview path.
- [ ] **PASS if:** Detonating a charge knocks out rivals standing on connected wire tiles up to `BLAST_RANGE` hops away and awards `KO_POINTS` (zero for self-KO).
- [ ] **PASS if:** Knocked-out players respawn cleanly at a perimeter tile after `RESPAWN_DURATION` with `SHIELD_DURATION`.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
