# #3 Getaway!

> Status: `planned`  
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
- **Arena Geometry:** Single symmetrical tile-grid maze (`MAZE_COLS × MAZE_ROWS` cells of size `TILE_SIZE`, total footprint `ARENA_WIDTH × ARENA_HEIGHT` including outer solid perimeter walls) with low interior corridor blocks, `LIT_DOOR_COUNT` active scoring door thresholds inside corridors, and `VENT_PAIR_COUNT` pairs of linked wall vents on opposite sides of the maze.
- **Surface & Palette:**
  - Walkable maze corridors: `Paper (#FBF4E1)` with subtle grid seams.
  - Interior & perimeter walls: `Dark Teal (#3D7674)` / `Light Teal (#549798)` low blocks with crisp `Navy (#212F3C)` outlines (kept low so characters never hide behind walls).
  - Lit scoring doors: bright `Mustard (#E3A73D)` striped floor threshold with `Red (#D85036)` goal posts.
  - Thief-only vents: `Navy` grate frames with `Mustard` directional chevrons.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - **Thief (`THIEF` / `THIEF_PHASE`):** Runs continuously through corridors at `THIEF_SPEED` (with slight corner-assist snapping toward corridor centerlines).
  - **Chaser (`CHASER`):** Runs through corridors at `CHASER_SPEED` (passes through other chasers unimpeded).
- **Action (`A`):** `None` (pure stick chase; vents and lit doors trigger automatically on contact).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `THIEF` | Round start (for initial thief); or `THIEF_PHASE` ends | Move: run corridors at `THIEF_SPEED` and warp through Vents · Act: none (auto-triggers Doors/Vents) · Affect: none · Score: gain `DOOR_POINTS` by passing through any active Lit Door | Collides with walls; tagged by any `CHASER` touching within `TAG_RADIUS` → loses loot bag and enters `CHASER_STUNNED` | Tagged by a `CHASER` → `CHASER_STUNNED` |
| `THIEF_PHASE` | A `CHASER` tags the `THIEF` and steals the loot bag | Move: run at `THIEF_PHASE_SPEED` **straight through interior maze walls** (bounded only by outer perimeter) · Act: none (Vents & Lit Doors disabled while phasing) · Affect: none · Score: cannot score Lit Doors while phasing | Immune to tags and interior walls; on exit, if overlapping an interior wall, snaps smoothly to nearest open corridor center | `PHASE_ESCAPE_DURATION` expires → `THIEF` |
| `CHASER` | Round start (all non-thief seats); or `CHASER_STUNNED` ends | Move: run corridors at `CHASER_SPEED`, passing freely through other `CHASER`s · Act: none · Affect: touching `THIEF` within `TAG_RADIUS` steals the loot bag · Score: none while chaser | Blocked by maze walls and Vents (cannot use Vents) | Touches `THIEF` → `THIEF_PHASE` |
| `CHASER_STUNNED` | Former `THIEF` just tagged by a `CHASER` | Move: none (brief stumble in place) · Act: none · Affect: cannot tag or block · Score: none | Immune to hits; other chasers pass through them | `STUN_AFTER_TAG_DURATION` expires → `CHASER` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`THIEF` / `THIEF_PHASE`)** | Circle `PLAYER_RADIUS` | Stick movement (`THIEF_SPEED` / `THIEF_PHASE_SPEED`) with corridor corner assist | **If `THIEF` touches `CHASER` within `TAG_RADIUS`:** chaser steals loot bag (`CHASER` → `THIEF_PHASE`, old `THIEF` → `CHASER_STUNNED`). **If `THIEF_PHASE`:** passes through chasers unimpeded. | **`THIEF`:** slides along interior & outer walls. **`THIEF_PHASE`:** passes through interior walls; clamps inside outer perimeter. | **`THIEF` only:** touching active Lit Door awards `DOOR_POINTS`; touching open Vent warps to linked Vent. |
| **Player (`CHASER` / `CHASER_STUNNED`)** | Circle `PLAYER_RADIUS` | Stick movement (`CHASER_SPEED`); stationary while `CHASER_STUNNED` | **If `CHASER` touches `CHASER`:** pass straight through one another (zero collision). **If `CHASER` touches `THIEF`:** triggers tag steal. | Slides along interior & outer walls. | Ignores Lit Doors and Vents (Vents are non-interactive to chasers). |
| **Interior Maze Wall** | Grid block `TILE_SIZE × TILE_SIZE` | Static | **If `THIEF` / `CHASER` / `CHASER_STUNNED`:** blocks movement. **If `THIEF_PHASE`:** permeable. | Static. | None. |
| **Lit Door** | Corridor threshold `TILE_SIZE × DOOR_THICKNESS` | Static until scored; immediately relocates to another open corridor threshold `>= DOOR_MIN_RELOCATE_DIST` away | **If `THIEF`:** awards `DOOR_POINTS`, extinguishes this door, and lights a new door elsewhere. **If `CHASER` or `THIEF_PHASE`:** no effect. | Mounted across corridor walls. | Never overlaps Vents or another active Lit Door. |
| **Vent (Paired Portal)** | Wall grate `VENT_RADIUS` | Static linked pairs | **If `THIEF` and `vent_cd` is clear:** teleports `THIEF` to linked partner Vent, sets `vent_cd = VENT_COOLDOWN`, and spawns cutout puff at both grates. **If `CHASER` or `THIEF_PHASE`:** no effect. | Mounted on maze walls. | None. |

---

## 6. Spawns & Respawns

- **Initial Roles:** Pick the starting `THIEF` using the round seed (or lowest cumulative match-standings seat if in a multi-round match, seeded tiebreak). All other seats start as `CHASER`.
- **Initial Player Spawns:**
  - Starting `THIEF` spawns at the maze center plaza.
  - All `CHASER`s spawn evenly across the outer corner/perimeter corridor pads at least `INITIAL_CHASE_MIN_DIST` away from the center plaza.
- **Player Respawn:** `None` (no deaths or eliminations; roles rotate live in the maze).
- **Object / Hazard Spawns:**
  - `LIT_DOOR_COUNT` Lit Doors activate on round start at seeded corridor thresholds at least `DOOR_MIN_START_DIST` from the starting `THIEF`.
  - `VENT_PAIR_COUNT` Vent pairs sit at fixed symmetrical maze coordinates.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `CHASE` | `CHASE_PHASE_DURATION` | Stick for all active states | Active `THIEF` runs through Lit Doors to score `DOOR_POINTS` and escapes via Vents; `CHASER`s coordinate through corridors to tag and steal the loot bag | `FINAL_HEIST` |
| `FINAL_HEIST` | `FINAL_ESCALATION_SEC` | Stick for all active states | An extra Lit Door activates (`FINAL_LIT_DOOR_COUNT` total) and `THIEF` gains a small speed boost (`FINAL_THIEF_SPEED_MULT`) while doors pulse `Red`/`Mustard` at `DOOR_PULSE_HZ` | Round End |

- **Escalation:** In `FINAL_HEIST`, extra active Lit Doors (`FINAL_LIT_DOOR_COUNT`) open aggressive scoring lines so a late bag steal can still swing first or last place.
- **Anti-Stall Rule:** Lit Doors relocate at least `DOOR_MIN_RELOCATE_DIST` away after each pass, and `VENT_COOLDOWN` prevents the thief from ping-ponging back and forth through a single vent pair.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` reaches zero.
- **Bottom `SeatPlate` Metric:** `Score` (total Lit Doors cleared while holding the loot bag).
- **Final Ranking (1st → Last):** Descending by individual door score (passed to `RoundResult` with explicit `Individual` scoring).
- **In-Round Tiebreakers:** Secondary tiebreak by total time held as `THIEF` (higher wins); exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `3` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `75.0s` | Total round length |
| `FINAL_ESCALATION_SEC` | `Set` | `15.0s` | Final high-stakes heist window |
| `CHASE_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_ESCALATION_SEC` | Main chase phase (`60.0s`) |
| `MAZE_COLS` / `MAZE_ROWS` | `Set` | `15` / `9` | Single-screen overhead grid dimensions (including outer walls) |
| `TILE_SIZE` | `Set` | `84.0 px` | Grid cell size chosen so full maze fits inside `playable_rect` |
| `ARENA_WIDTH` | `Derived` | `MAZE_COLS * TILE_SIZE` | Total maze width including outer walls (`1260.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `MAZE_ROWS * TILE_SIZE` | Total maze height including outer walls (`756.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `30.0 px` | Corridor collision circle (leaves `24px` corridor clearance inside `TILE_SIZE`) |
| `TAG_RADIUS` | `Derived` | `PLAYER_RADIUS * 1.9` | Center-to-center distance for chaser-to-thief tag (`57.0 px`) |
| `THIEF_SPEED` | `Set` | `320.0 px/s` | Base thief corridor speed |
| `THIEF_PHASE_SPEED` | `Derived` | `THIEF_SPEED * 1.15` | Brief escape burst while slipping through walls (`368.0 px/s`) |
| `CHASER_SPEED_BASE` | `Set` | `310.0 px/s` | Base chaser speed at `MIN_PLAYERS` |
| `CHASER_SPEED_STEP_PER_PLAYER` | `Set` | `-6.0 px/s` | Slight speed trim per extra chaser above `MIN_PLAYERS` |
| `CHASER_SPEED` | `Derived` | `CHASER_SPEED_BASE + (player_count - MIN_PLAYERS) * CHASER_SPEED_STEP_PER_PLAYER` | Balances 3p (`310 px/s`) to 8p (`280 px/s`) |
| `FINAL_THIEF_SPEED_MULT` | `Set` | `1.08` | Thief speed multiplier during `FINAL_HEIST` |
| `PHASE_ESCAPE_DURATION` | `Set` | `2.0s` | Wall-slip immunity after stealing the loot bag |
| `STUN_AFTER_TAG_DURATION` | `Set` | `0.65s` | Brief stumble on former thief so instant re-tag cannot happen |
| `DOOR_POINTS` | `Set` | `1` | Points per Lit Door cleared by `THIEF` |
| `DOOR_THICKNESS` | `Set` | `22.0 px` | Trigger band across corridor threshold |
| `LIT_DOOR_COUNT` | `Set` | `2` | Simultaneous Lit Doors during `CHASE` |
| `FINAL_LIT_DOOR_COUNT` | `Set` | `3` | Simultaneous Lit Doors during `FINAL_HEIST` |
| `DOOR_MIN_START_DIST` | `Set` | `280.0 px` | Min initial door distance from starting thief |
| `DOOR_MIN_RELOCATE_DIST` | `Set` | `360.0 px` | Min relocation distance after scoring a door |
| `DOOR_PULSE_HZ` | `Set` | `2.0 Hz` | Lit Door urgency pulse in `FINAL_HEIST` (`<= 3.0 Hz`) |
| `VENT_PAIR_COUNT` | `Set` | `2` | Pairs of thief-only shortcut vents |
| `VENT_RADIUS` | `Set` | `34.0 px` | Vent activation radius |
| `VENT_COOLDOWN` | `Set` | `3.0s` | Per-thief delay before reusing any vent |
| `INITIAL_CHASE_MIN_DIST` | `Set` | `340.0 px` | Min spawn separation between chasers and starting thief |
| `THIEF_DISCONNECT_TIMEOUT` | `Set` | `4.0s` | Idle disconnect grace before loot bag transfers to nearest chaser |
| `BOT_REPATH_INTERVAL` | `Set` | `0.25s` | Maze pathfinding refresh cadence for bots |
| `BOT_FLANK_SPREAD_TILES` | `Set` | `3` | Lead-tile offset used by flanking chaser bots |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. `CHASER_SPEED` trims slightly via `CHASER_SPEED_STEP_PER_PLAYER` as chaser count grows so a full-room chase lasts long enough to matter while smaller groups stay tense.
- **Team / Role Markers:**
  - Active `THIEF` wears a bold oversized `Mustard` loot bag + `Red`/`Paper` halo ring + `"THIEF"` crown pip above their `P#` seat tag (while keeping their character color).
  - During `THIEF_PHASE`, the thief's outline switches to dashed `Mustard` + cream ghost trail so everyone immediately reads wall-phasing immunity.
  - All `CHASER`s keep their normal character color and `P#` tags with a subtle `Dark Teal` floor ring showing they are hunting together.

---

## 11. Edge Cases

- **Simultaneous Events:** If two `CHASER`s touch the `THIEF` on the same frame, award the loot bag to the chaser with smaller center-to-center distance (tiebreak by seeded RNG); the second chaser stays `CHASER`. If `THIEF` scores a Lit Door and gets tagged on the exact same frame, same-frame resolution (`_SHARED_RULES.md`) awards `DOOR_POINTS` first, then transfers the loot bag.
- **Phase-Exit Inside Wall:** When `PHASE_ESCAPE_DURATION` ends while `THIEF_PHASE` overlaps an interior wall, push the player out along the shortest axis to the nearest walkable corridor tile center before switching to `THIEF`.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** If the active `THIEF` (or `THIEF_PHASE`) controller disconnects and remains disconnected for `THIEF_DISCONNECT_TIMEOUT`, immediately transfer the loot bag (`THIEF_PHASE`) to the nearest connected `CHASER` so the round never stalls with an idle thief.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd) + new `scripts/shared/grid_maze.gd` (tile wall collision with corridor corner-assist, shortest-path BFS for bots, and wall-exit resolver — reusable across maze/grid games).
- **External Data / Assets:** `None` (maze layout defined as a tile constant array inside the minigame script).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- **`THIEF`:** Runs grid BFS every `BOT_REPATH_INTERVAL` toward the Lit Door maximizing chaser clearance vs. door distance; routes through an open Vent when `vent_cd` is clear and a chaser closes within `INITIAL_CHASE_MIN_DIST`.
- **`THIEF_PHASE`:** Moves straight across walls toward the quadrant farthest from the centroid of all `CHASER`s.
- **`CHASER`:** Even-indexed chaser bots pursue the `THIEF`'s current tile directly via BFS; odd-indexed chaser bots target the tile `BOT_FLANK_SPREAD_TILES` ahead of the `THIEF`'s velocity vector to cut off escape routes.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Flat `Mustard` + `Paper` starburst cutout when `THIEF` clears a Lit Door, plus rising `"+DOOR_POINTS"` callout.
- Bold `Red` `"TAGGED!"` cutout flash + loot-bag arc transfer + brief micro-shake when a chaser steals the bag.
- Twin `Paper`/`Navy` smoke puffs at entry and exit Vents on thief teleport.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Only a player in `THIEF` scores `DOOR_POINTS` when crossing a Lit Door; `CHASER` and `THIEF_PHASE` crossings award zero points and do not relocate the door.
- [ ] **PASS if:** Two `CHASER`s moving head-on in the same corridor pass straight through one another without blocking.
- [ ] **PASS if:** Tagging the `THIEF` transitions the chaser to `THIEF_PHASE` (able to walk through interior walls and immune to re-tag for `PHASE_ESCAPE_DURATION`) and transitions the old thief to `CHASER_STUNNED` for `STUN_AFTER_TAG_DURATION`.
- [ ] **PASS if:** If `PHASE_ESCAPE_DURATION` expires while the thief stands inside an interior wall block, the thief snaps cleanly onto the nearest walkable corridor tile and never gets trapped.
- [ ] **PASS if:** Entering a Vent as `THIEF` teleports to the partner Vent and enforces `VENT_COOLDOWN`; `CHASER`s touching a Vent do not teleport.
- [ ] **PASS if:** If two `CHASER`s touch the `THIEF` on the same frame, exactly one becomes `THIEF_PHASE` (zero duplicate thieves).
- [ ] **PASS if:** Disconnecting the active `THIEF` transfers the loot bag to the nearest connected `CHASER` after `THIEF_DISCONNECT_TIMEOUT`.

---

## Review Notes (Open, Not Applied)

*Suggestions from the pre-game-#2 review. Nothing here is part of the spec until it is moved into a section above.*

*From reading the spec unless marked as measured. Nothing here has been simulated, and replacement values are untested.*

**Rules**

- **Chasers can camp both Lit Doors,** because a door only moves when it is scored. Relocate unscored doors after about `6 s`.
- **The leader can stall.** The thief is faster than every chaser at every player count (`3%` at 3 players, `14%` at 8), only the thief can score, and time held as thief breaks ties. Slow the thief gradually until they reach a door.
- **Leaving wall-phase can drop the thief onto a chaser.** Add about `0.4 s` of tag immunity after `THIEF_PHASE` ends.
- **Phase exit has two rules.** Section 4 says "nearest open corridor center"; Section 11 says "shortest axis". Pick one.

**Layout**

- **Characters are too big for the maze (measured).** At `84 px` tiles, a character is about `1.55` tiles tall and wider than the corridor, so players in neighboring rows overlap heavily. Use fewer, larger tiles.

**Shared code this can now use**

- Secondary tiebreak: `finish_with_sort_keys({seat: [doors, seconds_as_thief]})`.
- `THIEF_DISCONNECT_TIMEOUT`: `is_seat_connected(seat_index)`.

**Before building**

- `data/minigames.json` still has the generic controls hint for this game. Copy the one from Section 1 and add `"intro_objective"`.
