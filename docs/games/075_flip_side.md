# #75 Flip Side!

> Status: `playable`  
> Scene: `res://minigames/075_flip_side/flip_side.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#75` |
| Title | `Flip Side!` |
| Inspiration | INVERSUS Deluxe |
| Players | `2, 4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Territory` |
| Intro Objective | `Flip tile lines to move. Hold the center zone.` |
| Controls Hint | `STICK: Move & Aim   A: Flip Shot` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed tactical grid board.
- **Arena Geometry:** Rectangular grid board (`ARENA_WIDTH × ARENA_HEIGHT`) made of `GRID_COLS × GRID_ROWS` square tiles (`TILE_SIZE`). Each tile belongs to either Red Team (`Team Zero`) or Teal Team (`Team One`). A highlighted central **Control Zone** (`ZONE_COLS × ZONE_ROWS` tiles) awards continuous control points.
- **Surface & Palette:**
  - Red Team Tiles: `Red (#D85036)` fill with crisp diagonal white/paper hatch stripes so territory reads clearly even in grayscale.
  - Teal Team Tiles: `Dark Teal (#3D7674)` fill with crisp polka-dot pattern.
  - Control Zone: bold `Mustard (#E3A73D)` perimeter frame around the center tiles (pulses at `DOUBLE_ZONE_HZ` during `FINAL_HOLD`).
  - Flip Bolts: bright `Paper (#FBF4E1)` / `Mustard` square slugs outlined in `Navy (#212F3C)`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Move across your own team's tiles (`MOVE_SPEED`) and steer your cardinal aiming direction (snaps to the dominant horizontal or vertical axis).
- **Action (`A` / `confirm`):** Fire a fast **Flip Bolt** (`BOLT_SPEED`, cooldown `SHOT_COOLDOWN`) along your cardinal aim direction that flips up to `BOLT_RANGE_TILES` rival tiles into your team's tiles and stuns any rival struck along the line!
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start; or recovery ends | Move: walk on your own team's tiles · Act: shoot cardinal Flip Bolts to open paths and cut off rivals · Affect: flip tiles under rivals or stun them with a direct bolt hit · Score: hold majority of Control Zone tiles for periodic `ZONE_TICK_POINTS` plus `STUN_POINTS` | Enemy Flip Bolt hits trigger `STUNNED`; losing footing under your tile pushes you onto a safe friendly neighbor or auto-flips your standing tile after `STUN_DURATION` | Struck by enemy Flip Bolt → `STUNNED` |
| `STUNNED` | Hit by an enemy Flip Bolt | Move: none · Act: none · Affect: none · Score: none | Brief knockback squash + invulnerability upon recovery | `STUN_DURATION` expires → `ACTIVE` with `SHIELD_DURATION` immunity and your standing tile flipped friendly |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE`)** | Circle `PLAYER_RADIUS` | Walks strictly across friendly-owned tiles (`MOVE_SPEED`) | Soft separation with teammates | Clamped inside board and blocked by opposing team tiles | Standing inside Control Zone boosts zone capture; hit by enemy Flip Bolt → `STUNNED` |
| **Flip Bolt** | Circle `BOLT_RADIUS` | Travels straight along cardinal direction at `BOLT_SPEED` up to `BOLT_RANGE_TILES` tiles | Direct hit on unshielded enemy triggers `STUNNED` and awards `STUN_POINTS` to shooter's team | Stops cleanly at board border | Flips every tile it crosses to shooter's team ownership |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating teams via `seat_teams` (`Team Zero` Red on left half; `Team One` Teal on right half).
- **Initial Player Spawns:** Left half columns start Red-owned with Red teammates spawned vertically; right half columns start Teal-owned with Teal teammates spawned vertically.
- **Player Respawn:** `None` (stunned players recover in place with their standing tile guaranteed friendly so nobody is ever softlocked).
- **Object / Hazard Spawns:** Board initializes cleanly split down the vertical midline; shots regenerate on `SHOT_COOLDOWN`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `TERRITORY_BATTLE` | `MAIN_PHASE_DURATION` | Stick + `A` | Teams carve paths with Flip Bolts, cut off rival routes, and score `ZONE_TICK_POINTS` every `ZONE_TICK_SEC` while holding more Control Zone tiles | `FINAL_HOLD` |
| `FINAL_HOLD` | `FINAL_HOLD_SEC` | Stick + `A` | Control Zone ticks double (`FINAL_ZONE_MULT`) and border pulses at `DOUBLE_ZONE_HZ` | Round End |

- **Escalation:** `FINAL_HOLD` doubles Control Zone payouts so a clutch late carve through the center can swing the match.
- **Anti-Stall Rule:** Only the center Control Zone awards continuous tick points, forcing both teams forward into contested tiles.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team score synced to each teammate's seat plate.
- **Final Ranking (1st → Last):** Team totals passed explicitly to `finish_with_team_totals(_team_scores)` (`Fixed Teams` scoring).
- **In-Round Tiebreakers:** If team scores tie at buzzer, total owned board tiles breaks the tie cleanly inside `_team_scores` tie-check before finishing.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported even headcounts (`2, 4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `FINAL_HOLD_SEC` | `Set` | `15.0s` | Closing double-tick zone phase |
| `MAIN_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_HOLD_SEC` | Standard phase (`30.0s`) |
| `GRID_COLS` | `Set` | `16` | Board tile columns |
| `GRID_ROWS` | `Set` | `8` | Board tile rows |
| `TILE_SIZE` | `Set` | `84.0 px` | Square tile dimension |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border frame |
| `ARENA_WIDTH` | `Derived` | `GRID_COLS * TILE_SIZE + 2.0 * WALL_PAD` | Total arena width (`1384.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `GRID_ROWS * TILE_SIZE + 2.0 * WALL_PAD` | Total arena height (`712.0 px <= 820.0 px`) |
| `ZONE_COLS` / `ZONE_ROWS` | `Set` | `4` / `4` | Central Control Zone tile footprint |
| `PLAYER_RADIUS` | `Set` | `30.0 px` | Player collision radius |
| `MOVE_SPEED` | `Set` | `340.0 px/s` | Movement speed on friendly tiles |
| `BOLT_RADIUS` | `Set` | `14.0 px` | Flip Bolt collision radius |
| `BOLT_SPEED` | `Set` | `820.0 px/s` | Flip Bolt travel velocity |
| `BOLT_RANGE_TILES` | `Set` | `5` | Maximum tiles flipped by one Flip Bolt |
| `SHOT_COOLDOWN` | `Set` | `0.48s` | Cooldown between Flip Shots |
| `STUN_DURATION` | `Set` | `1.1s` | Stun duration when hit by an enemy bolt |
| `SHIELD_DURATION` | `Set` | `1.2s` | Post-stun immunity window |
| `ZONE_TICK_SEC` | `Set` | `1.0s` | Cadence for Control Zone point ticks |
| `ZONE_TICK_POINTS` | `Set` | `1` | Team points per tick while holding Control Zone majority |
| `FINAL_ZONE_MULT` | `Set` | `2` | Control Zone multiplier during `FINAL_HOLD` |
| `STUN_POINTS` | `Set` | `1` | Team point for stunning a rival with a Flip Bolt |
| `DOUBLE_ZONE_HZ` | `Set` | `2.0 Hz` | Control Zone border pulse in `FINAL_HOLD` (`<= 3.0 Hz`) |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales cleanly across even headcounts (`MIN_PLAYERS` to `MAX_PLAYERS`); tile size (`TILE_SIZE`) keeps characters readable at full scale with clear sightlines.
- **Team / Role Markers:** High-contrast Red diagonal stripes vs Teal polka dots ensure grayscale readability, plus diamond/circle seat badges when `SessionManager.pattern_markers` is enabled.

---

## 11. Edge Cases

- **Trapped on Enemy Tile:** If an enemy bolt flips the tile directly beneath a player, the player can always fire out in any cardinal direction to reclaim adjacent tiles and is never movement-locked inside their own tile center.
- **Player Leaves:** `_on_seat_leaving()` clears any active bolts owned by the leaving seat.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural patterned tile grid + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots aim toward enemy tiles inside the central Control Zone (or lined-up rivals) and fire Flip Bolts via `bot_play()` to carve paths forward, then walk onto newly flipped tiles to defend the center.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Snappy tile flip pulse, `"ZONE!"` / `"ZAPPED!"` callouts, and bold Control Zone meter at top of board.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Players cannot walk onto opposing team tiles, and firing a Flip Bolt flips enemy tiles along its cardinal path into walkable friendly tiles.
- [ ] **PASS if:** Short-handed team rounds rank teams accurately via `finish_with_team_totals(_team_scores)`.
