# #3 Getaway!

> Status: `playable`  
> Scene: `res://minigames/003_getaway/getaway.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#3` |
| Title | `Getaway!` |
| Inspiration | Pac-Man Vs. |
| Players | `3–8` |
| Duration | `ROUND_DURATION` |
| Format | `One vs. the rest` |
| Scoring | `Individual` |
| Genre | `Chase` |
| Intro Objective | `Only the thief scores. Tag them to steal the bag.` |
| Controls Hint | `STICK: Run   (Thief only: enter lit doors & vents)` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed full-maze frame (everyone sees the entire maze at once).
- **Arena Geometry:** Single symmetrical tile-grid maze (`MAZE_COLS × MAZE_ROWS` cells of size `TILE_SIZE` surrounded by a `WALL_BORDER` perimeter frame, total footprint `ARENA_WIDTH × ARENA_HEIGHT`) with low interior corridor blocks, `LIT_DOOR_COUNT` active scoring door thresholds inside corridors, and `VENT_PAIR_COUNT` pairs of linked wall vents on opposite sides of the maze.
- **Surface & Palette:**
  - Walkable maze corridors: `Paper (#FBF4E1)` with subtle grid seams.
  - Interior & perimeter walls: `Dark Teal (#3D7674)` / `Light Teal (#549798)` low blocks with crisp `Navy (#212F3C)` outlines (kept low and tiles wide enough that controllable characters never overlap neighboring rows or hide behind walls).
  - Lit scoring doors: bright `Mustard (#E3A73D)` striped floor threshold with `Red (#D85036)` goal posts and a draining relocation arc.
  - Thief-only vents: `Navy` grate frames with drawn `Mustard` directional chevrons.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - **Thief (`THIEF` / `THIEF_PHASE`):** Runs continuously through corridors at `THIEF_SPEED` (tapering smoothly toward `THIEF_STALL_MIN_SPEED` if they stall without scoring a Lit Door, resetting on every scored door) with corridor corner-assist snapping.
  - **Chaser (`CHASER`):** Runs through corridors at `CHASER_SPEED` (passes through other chasers unimpeded).
- **Action (`A`):** `None` (pure stick chase; vents and lit doors trigger automatically on contact).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `THIEF` | Round start (for initial thief); or `THIEF_PHASE` ends | Move: run corridors at current thief speed and warp through Vents · Act: none (auto-triggers Doors/Vents) · Affect: none · Score: gain `DOOR_POINTS` by passing through any active Lit Door | Collides with walls; after `PHASE_EXIT_GRACE_SEC` post-phase immunity clears, tagged by any `CHASER` within `TAG_RADIUS` → loses loot bag and enters `CHASER_STUNNED` | Tagged by a `CHASER` → `CHASER_STUNNED` |
| `THIEF_PHASE` | A `CHASER` tags the `THIEF` and steals the loot bag | Move: run at `THIEF_PHASE_SPEED` **straight through interior maze walls** (bounded only by outer perimeter) · Act: none (Vents & Lit Doors disabled while phasing) · Affect: none · Score: cannot score Lit Doors while phasing | Immune to tags and interior walls; on exit, if overlapping an interior wall, snaps to the nearest open corridor tile center and gains `PHASE_EXIT_GRACE_SEC` tag immunity | `PHASE_ESCAPE_DURATION` expires → `THIEF` |
| `CHASER` | Round start (all non-thief seats); or `CHASER_STUNNED` ends | Move: run corridors at `CHASER_SPEED`, passing freely through other `CHASER`s · Act: none · Affect: touching `THIEF` within `TAG_RADIUS` steals the loot bag · Score: none while chaser | Blocked by maze walls and Vents (cannot use Vents) | Touches `THIEF` → `THIEF_PHASE` |
| `CHASER_STUNNED` | Former `THIEF` just tagged by a `CHASER` | Move: none (brief stumble in place) · Act: none · Affect: cannot tag or block · Score: none | Immune to hits; other chasers pass through them | `STUN_AFTER_TAG_DURATION` expires → `CHASER` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`THIEF` / `THIEF_PHASE`)** | Circle `PLAYER_RADIUS` | Stick movement (`THIEF_SPEED` / `THIEF_PHASE_SPEED`) with corridor corner assist | **If `THIEF` (with exit grace clear) touches `CHASER` within `TAG_RADIUS`:** chaser steals loot bag (`CHASER` → `THIEF_PHASE`, old `THIEF` → `CHASER_STUNNED`). **If `THIEF_PHASE`:** passes through chasers unimpeded. | **`THIEF`:** slides along interior & outer walls. **`THIEF_PHASE`:** passes through interior walls; clamps inside outer perimeter. | **`THIEF` only:** touching active Lit Door awards `DOOR_POINTS` and resets stall taper; touching open Vent warps to linked Vent. |
| **Player (`CHASER` / `CHASER_STUNNED`)** | Circle `PLAYER_RADIUS` | Stick movement (`CHASER_SPEED`); stationary while `CHASER_STUNNED` | **If `CHASER` touches `CHASER`:** pass straight through one another (zero collision). **If `CHASER` touches `THIEF`:** triggers tag steal. | Slides along interior & outer walls. | Ignores Lit Doors and Vents (Vents are non-interactive to chasers). |
| **Interior Maze Wall** | Grid block `TILE_SIZE × TILE_SIZE` | Static | **If `THIEF` / `CHASER` / `CHASER_STUNNED`:** blocks movement. **If `THIEF_PHASE`:** permeable. | Static. | None. |
| **Lit Door** | Corridor pad `DOOR_RADIUS` | Static until scored or `DOOR_TIMEOUT_SEC` expires, then relocates to another open corridor tile `>= DOOR_MIN_RELOCATE_DIST` away | **If `THIEF`:** awards `DOOR_POINTS`, extinguishes this door, and lights a new door elsewhere. **If `CHASER` or `THIEF_PHASE`:** no effect. | Mounted on corridor floor. | Never overlaps Vents or another active Lit Door. |
| **Vent (Paired Portal)** | Wall grate `VENT_RADIUS` | Static linked pairs | **If `THIEF` and `vent_cd` is clear:** teleports `THIEF` to linked partner Vent, sets `vent_cd = VENT_COOLDOWN`, and spawns cutout puff at both grates. **If `CHASER` or `THIEF_PHASE`:** no effect. | Mounted on perimeter corridor tiles. | None. |

---

## 6. Spawns & Respawns

- **Initial Roles:** Pick the starting `THIEF` using `rng`. All other seats start as `CHASER`.
- **Initial Player Spawns:**
  - Starting `THIEF` spawns at the maze center plaza.
  - All `CHASER`s spawn evenly across outer corner/perimeter corridor pads at least `INITIAL_CHASE_MIN_DIST` away from the center plaza.
- **Player Respawn:** `None` (no deaths or eliminations; roles rotate live in the maze).
- **Object / Hazard Spawns:**
  - `LIT_DOOR_COUNT` Lit Doors activate on round start at seeded corridor tiles at least `DOOR_MIN_START_DIST` from the starting `THIEF`.
  - `VENT_PAIR_COUNT` Vent pairs sit at fixed symmetrical perimeter coordinates.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `CHASE` | `CHASE_PHASE_DURATION` | Stick for all active states | Active `THIEF` runs through Lit Doors to score `DOOR_POINTS` and escapes via Vents; unscored doors relocate after `DOOR_TIMEOUT_SEC`; `CHASER`s coordinate through corridors to tag and steal the loot bag | `FINAL_HEIST` |
| `FINAL_HEIST` | `FINAL_ESCALATION_SEC` | Stick for all active states | An extra Lit Door activates (`FINAL_LIT_DOOR_COUNT` total) and `THIEF` gains a speed boost (`FINAL_THIEF_SPEED_MULT`) while doors pulse `Red`/`Mustard` at `DOOR_PULSE_HZ` | Round End |

- **Escalation:** In `FINAL_HEIST`, extra active Lit Doors (`FINAL_LIT_DOOR_COUNT`) open aggressive scoring lines so a late bag steal can still swing first or last place.
- **Anti-Stall Rule:** Unscored Lit Doors automatically relocate every `DOOR_TIMEOUT_SEC` so chasers cannot camp them; if the `THIEF` stalls without scoring a door, their speed smoothly tapers down to `THIEF_STALL_MIN_SPEED` over `THIEF_STALL_WINDOW_SEC` (resetting instantly on scoring a door); `VENT_COOLDOWN` prevents vent ping-ponging.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` reaches zero.
- **Bottom `SeatPlate` Metric:** `Score` (total Lit Doors cleared while holding the loot bag).
- **Final Ranking (1st → Last):** Descending by individual door score, passed via `finish_with_sort_keys()` with explicit `Individual` scoring.
- **In-Round Tiebreakers:** Secondary sort key is total time held as `THIEF` (`[doors, thief_sec]`, higher wins); exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `3` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `75.0s` | Total round length |
| `FINAL_ESCALATION_SEC` | `Set` | `15.0s` | Final high-stakes heist window |
| `CHASE_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_ESCALATION_SEC` | Main chase phase (`60.0s`) |
| `MAZE_COLS` / `MAZE_ROWS` | `Set` | `9` / `5` | Wide single-screen grid so characters fit cleanly inside one corridor tile |
| `TILE_SIZE` | `Set` | `148.0 px` | Larger than neutral character height (`136 px`) to prevent row overlap |
| `WALL_BORDER` | `Set` | `24.0 px` | Outer perimeter wall frame thickness |
| `ARENA_WIDTH` | `Derived` | `MAZE_COLS * TILE_SIZE + 2.0 * WALL_BORDER` | Total maze width including outer walls (`1380.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `MAZE_ROWS * TILE_SIZE + 2.0 * WALL_BORDER` | Total maze height including outer walls (`788.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `40.0 px` | Corridor collision circle (leaves `68 px` clearance inside `TILE_SIZE`) |
| `TAG_RADIUS` | `Derived` | `PLAYER_RADIUS * 1.75` | Center-to-center distance for chaser-to-thief tag (`70.0 px`) |
| `THIEF_SPEED` | `Set` | `340.0 px/s` | Base thief corridor speed |
| `THIEF_STALL_MIN_SPEED` | `Set` | `265.0 px/s` | Floor thief speed when stalling without scoring a door |
| `THIEF_STALL_WINDOW_SEC` | `Set` | `9.0s` | Time without scoring a door before hitting `THIEF_STALL_MIN_SPEED` |
| `THIEF_PHASE_SPEED` | `Derived` | `THIEF_SPEED * 1.15` | Brief escape burst while slipping through walls (`391.0 px/s`) |
| `CHASER_SPEED_BASE` | `Set` | `322.0 px/s` | Base chaser speed at `MIN_PLAYERS` |
| `CHASER_SPEED_STEP_PER_PLAYER` | `Set` | `-6.0 px/s` | Slight speed trim per extra chaser above `MIN_PLAYERS` |
| `CHASER_SPEED` | `Derived` | `CHASER_SPEED_BASE + (player_count - MIN_PLAYERS) * CHASER_SPEED_STEP_PER_PLAYER` | Balances 3p (`322 px/s`) to 8p (`292 px/s`) |
| `FINAL_THIEF_SPEED_MULT` | `Set` | `1.08` | Thief speed multiplier during `FINAL_HEIST` |
| `PHASE_ESCAPE_DURATION` | `Set` | `2.0s` | Wall-slip immunity after stealing the loot bag |
| `PHASE_EXIT_GRACE_SEC` | `Set` | `0.4s` | Brief tag immunity after `THIEF_PHASE` ends so exit snap never drops onto an instant tag |
| `STUN_AFTER_TAG_DURATION` | `Set` | `0.65s` | Brief stumble on former thief so instant re-tag cannot happen |
| `DOOR_POINTS` | `Set` | `1` | Points per Lit Door cleared by `THIEF` |
| `DOOR_RADIUS` | `Set` | `46.0 px` | Trigger radius on corridor threshold |
| `DOOR_TIMEOUT_SEC` | `Set` | `6.0s` | Auto-relocation timer on unscored Lit Doors to prevent door camping |
| `LIT_DOOR_COUNT` | `Set` | `2` | Simultaneous Lit Doors during `CHASE` |
| `FINAL_LIT_DOOR_COUNT` | `Set` | `3` | Simultaneous Lit Doors during `FINAL_HEIST` |
| `DOOR_MIN_START_DIST` | `Set` | `320.0 px` | Min initial door distance from starting thief |
| `DOOR_MIN_RELOCATE_DIST` | `Set` | `420.0 px` | Min relocation distance after scoring or timing out |
| `DOOR_PULSE_HZ` | `Set` | `2.0 Hz` | Lit Door urgency pulse in `FINAL_HEIST` (`<= 3.0 Hz`) |
| `VENT_PAIR_COUNT` | `Set` | `2` | Pairs of thief-only shortcut vents |
| `VENT_RADIUS` | `Set` | `42.0 px` | Vent activation radius |
| `VENT_COOLDOWN` | `Set` | `3.0s` | Per-thief delay before reusing any vent |
| `INITIAL_CHASE_MIN_DIST` | `Set` | `360.0 px` | Min spawn separation between chasers and starting thief |
| `THIEF_DISCONNECT_TIMEOUT` | `Set` | `4.0s` | Idle disconnect grace before loot bag transfers to nearest connected chaser |
| `BOT_REPATH_INTERVAL` | `Set` | `0.25s` | Maze pathfinding refresh cadence for bots |
| `BOT_FLANK_SPREAD_TILES` | `Set` | `2` | Lead-tile offset used by flanking chaser bots |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. `CHASER_SPEED` trims slightly via `CHASER_SPEED_STEP_PER_PLAYER` as chaser count grows so a full-room chase stays balanced.
- **Team / Role Markers:**
  - Active `THIEF` wears a bold oversized `Mustard` loot bag + `Red`/`Paper` halo ring + `"THIEF"` crown badge above their `P#` seat tag (keeping their character color).
  - During `THIEF_PHASE` (and `PHASE_EXIT_GRACE_SEC`), the thief shows a dashed `Mustard` phase ring so wall-phasing and tag grace read clearly.
  - All `CHASER`s keep their character color and `P#` tags with a subtle `Dark Teal` floor ring.

---

## 11. Edge Cases

- **Simultaneous Events:** If two `CHASER`s touch the `THIEF` on the same frame, award the loot bag to the chaser with smaller center-to-center distance (tiebreak via `rng`); the second chaser stays `CHASER`. If `THIEF` scores a Lit Door and gets tagged on the exact same frame, same-frame resolution (`_SHARED_RULES.md`) awards `DOOR_POINTS` first, then transfers the loot bag.
- **Phase-Exit Inside Wall:** When `PHASE_ESCAPE_DURATION` ends while `THIEF_PHASE` overlaps an interior wall, snap smoothly to the nearest open corridor tile center and grant `PHASE_EXIT_GRACE_SEC` of tag immunity before switching to `THIEF`.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** If `not is_seat_connected(thief_seat)` persists for `THIEF_DISCONNECT_TIMEOUT`, immediately transfer the loot bag (`THIEF_PHASE`) to the nearest connected `CHASER` so the round never stalls.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd) + [`GridMaze`](../../scripts/shared/grid_maze.gd) (tile wall collision with corridor corner-assist, shortest-path BFS for bots, and nearest-corridor resolver).
- **External Data / Assets:** `None` (maze layout defined as a tile constant array inside the minigame script).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and navigate via `GridMaze` BFS using `rng`.
- **`THIEF`:** Runs grid BFS every `BOT_REPATH_INTERVAL` toward the Lit Door maximizing chaser clearance vs. door distance; routes through an open Vent when `vent_cd` is clear and a chaser closes within `INITIAL_CHASE_MIN_DIST`.
- **`THIEF_PHASE`:** Moves straight across walls toward the open corridor tile farthest from the centroid of all `CHASER`s.
- **`CHASER`:** Even-indexed chaser bots pursue the `THIEF`'s current tile directly via BFS; odd-indexed chaser bots target the open tile `BOT_FLANK_SPREAD_TILES` ahead of the `THIEF`'s velocity vector to cut off escape routes.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Flat `Mustard` + `Paper` starburst cutout when `THIEF` clears a Lit Door, plus rising `"+DOOR_POINTS"` callout.
- Bold `Red` `"TAGGED!"` cutout flash + loot-bag arc transfer + brief micro-shake (`fx_rng`) when a chaser steals the bag.
- Twin `Paper`/`Navy` smoke puffs at entry and exit Vents on thief teleport.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Only a player in `THIEF` scores `DOOR_POINTS` when crossing a Lit Door; `CHASER` and `THIEF_PHASE` crossings award zero points and do not relocate the door.
- [ ] **PASS if:** Unscored Lit Doors automatically relocate after `DOOR_TIMEOUT_SEC`, preventing indefinite door camping.
- [ ] **PASS if:** Two `CHASER`s moving head-on pass straight through one another without blocking.
- [ ] **PASS if:** Tagging the `THIEF` transitions the chaser to `THIEF_PHASE` (wall-phasing for `PHASE_ESCAPE_DURATION`, followed by `PHASE_EXIT_GRACE_SEC` tag immunity) and stuns the old thief for `STUN_AFTER_TAG_DURATION`.
- [ ] **PASS if:** Exiting `THIEF_PHASE` inside an interior wall snaps cleanly to the nearest open corridor tile center and never traps a player.
- [ ] **PASS if:** Entering a Vent as `THIEF` teleports to the partner Vent and enforces `VENT_COOLDOWN`; `CHASER`s touching a Vent do not teleport.
- [ ] **PASS if:** Disconnecting the active `THIEF` transfers the loot bag to the nearest connected `CHASER` after `THIEF_DISCONNECT_TIMEOUT`.
