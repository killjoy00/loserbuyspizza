# #17 Wet Paint!

> Status: `playable`  
> Scene: `res://minigames/017_wet_paint/wet_paint.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#17` |
| Title | `Wet Paint!` |
| Inspiration | Move or Die · Color Craze |
| Players | `2, 4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Territory` |
| Intro Objective | `Paint the floor before each strip dries and locks.` |
| Controls Hint | `STICK: Move   A: Paint Dash` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed grid floor view.
- **Arena Geometry:** Rectangular gallery floor (`ARENA_WIDTH × ARENA_HEIGHT`) divided into `GRID_COLS × GRID_ROWS` square tiles (`TILE_SIZE`), grouped into `STRIP_COUNT` vertical drying strips (`STRIP_COLS` columns each) that dry and lock sequentially from left to right.
- **Surface & Palette:**
  - Unpainted Floor: `Paper (#FBF4E1)` tiles with faint `Navy (#212F3C)` grid seams.
  - Red Team Paint: `Red (#D85036)` fill with crisp diagonal stripe pattern; darkened border & corner rivets when dried/locked.
  - Teal Team Paint: `Dark Teal (#3D7674)` fill with crisp polka-dot pattern; darkened border & corner rivets when dried/locked.
  - Active Drying Strip: bold `Mustard (#E3A73D)` top header bar + warning border flashing at `DRY_WARN_HZ` in its final `DRY_WARN_SEC`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Run freely across the floor (`PLAYER_SPEED`), painting every unlocked tile you step on.
- **Action (`A` / `confirm`):** Paint Dash (`DASH_IMPULSE` on `DASH_COOLDOWN`) that briefly widens your brush splash (`DASH_SPLASH_RADIUS`) and bumps rival painters aside (`BUMP_IMPULSE`).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `PAINTING` | Round start | Move: run at `PLAYER_SPEED` and dash with `A` · Act: paint unlocked tiles underfoot (and splash adjacent tiles while dashing) · Affect: bump rivals away during a dash · Score: raise team tile count | Can be knocked aside by a rival's Paint Dash | Round ends |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Painter** | Circle `PLAYER_RADIUS` | Free omnidirectional movement (`TopdownMover`) | Soft separation; dashing painter pushes rivals by `BUMP_IMPULSE` | Clamped inside floor bounds (`ARENA_WIDTH × ARENA_HEIGHT`) | Paints overlapping unlocked tiles to player's team color |
| **Floor Tile** | Square `TILE_SIZE` | Static | If unlocked, switches owner to touching player's team | Inside grid bounds | Locks permanently when its vertical strip finishes drying (`DRY_INTERVAL_SEC`) |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating teams via `seat_teams` (`Team Zero` Red vs `Team One` Teal).
- **Initial Player Spawns:** Evenly spaced along left and right edges of the floor facing inward.
- **Player Respawn:** `None` (continuous territory battle).
- **Object / Hazard Spawns:** All tiles start unpainted; strips dry sequentially from left to right every `DRY_INTERVAL_SEC`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `STRIP_DRYING` | `STRIP_LOCK_PHASE_DURATION` | Stick + `A` | Players race to paint the active drying strip before its timer expires and locks permanently; remaining strips stay repaintable | `FINAL_DRY` |
| `FINAL_DRY` | `FINAL_STRIP_DURATION` | Stick + `A` | Final strip counts down with `DRY_WARN_HZ` flash until round end locks all remaining tiles | Round End |

- **Escalation:** Each locked strip compresses the remaining contestable canvas, funneling both teams into high-intensity skirmishes on the last strip.
- **Anti-Stall Rule:** The drying countdown forces teams to rotate together into the next strip rather than repainting safe backfield tiles.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team's current painted tile total (locked plus wet).
- **Final Ranking (1st → Last):** Team totals passed explicitly to `finish_with_team_totals(_team_scores)` (`Fixed Teams` scoring).
- **In-Round Tiebreakers:** Exact tile ties share the draw.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported even headcounts (`2, 4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `DRY_INTERVAL_SEC` | `Set` | `10.0s` | Time before each of the first three strips locks |
| `STRIP_COUNT` | `Set` | `4` | Total vertical drying strips across the floor |
| `STRIP_LOCK_PHASE_DURATION` | `Derived` | `DRY_INTERVAL_SEC * (STRIP_COUNT - 1)` | First three strip lock windows (`30.0s`) |
| `FINAL_STRIP_DURATION` | `Derived` | `ROUND_DURATION - STRIP_LOCK_PHASE_DURATION` | Final strip battle (`15.0s`) |
| `DRY_WARN_SEC` | `Set` | `3.0s` | Flashing warning before a strip locks |
| `DRY_WARN_HZ` | `Set` | `2.4 Hz` | Strip lock warning flash rate (`<= 3.0 Hz`) |
| `GRID_COLS` | `Set` | `20` | Floor tile columns (`4` strips × `5` cols) |
| `GRID_ROWS` | `Set` | `10` | Floor tile rows |
| `STRIP_COLS` | `Derived` | `GRID_COLS / STRIP_COUNT` | Columns per drying strip (`5`) |
| `TILE_SIZE` | `Set` | `72.0 px` | Square tile dimension |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border frame width |
| `ARENA_WIDTH` | `Derived` | `GRID_COLS * TILE_SIZE + 2.0 * WALL_PAD` | Total arena width (`1480.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `GRID_ROWS * TILE_SIZE + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `34.0 px` | Painter collision radius |
| `PLAYER_SPEED` | `Set` | `390.0 px/s` | Base running speed |
| `DASH_IMPULSE` | `Set` | `470.0 px/s` | Paint Dash impulse on `A` |
| `DASH_COOLDOWN` | `Set` | `1.05s` | Cooldown between dashes |
| `DASH_ACTIVE_SEC` | `Set` | `0.24s` | Duration of widened splash brush and bump force |
| `DASH_SPLASH_RADIUS` | `Set` | `66.0 px` | Paint splash radius while dashing |
| `BUMP_IMPULSE` | `Set` | `360.0 px/s` | Knockback dealt to rivals during Paint Dash |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported for even headcounts (`MIN_PLAYERS` to `MAX_PLAYERS`); larger teams split between contesting the drying strip and prepping the next strip.
- **Team / Role Markers:** Built-in Red stripes vs Teal dots keep territory legible in grayscale; optional `SessionManager.pattern_markers` adds diamond/circle seat badges under characters.

---

## 11. Edge Cases

- **Simultaneous Tile Stepping:** If rivals from opposite teams overlap the same unlocked tile on the same tick, the dashing player takes precedence; otherwise ownership alternates deterministically without bias.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md); final strip locks at buzzer and exact counts decide the winner.
- **Asymmetric Disconnect Override:** `None`; painted tiles remain on the floor when a player leaves.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural flat patterned tile grid + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots prioritize unpainted or rival-owned tiles inside the **currently drying strip** (with highest priority during `DRY_WARN_SEC`), falling back to the next unlocked strip once the active strip is secured.
- Bots trigger Paint Dash via `bot_play()` when diving across rival clusters or rushing to flip tiles before lock.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp `"STRIP LOCKED!"` banner callout, subtle screen shake, and locked corner rivets each time a strip dries.
- Paint-splash rings on dash and top strip scoreboard showing live Red vs Teal tile counts.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Once a strip locks after `DRY_INTERVAL_SEC`, stepping or dashing across its tiles never changes their owner.
- [ ] **PASS if:** Short-handed team rounds rank teams by `_team_scores` via `finish_with_team_totals()`.
