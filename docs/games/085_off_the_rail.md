# #85 Off the Rail!

> Status: `playable`  
> Scene: `res://minigames/085_off_the_rail/off_the_rail.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#85` |
| Title | `Off the Rail!` |
| Inspiration | Air Hockey |
| Players | `2, 4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Sports` |
| Intro Objective | `Deflect fast pucks past rivals. Watch the second puck.` |
| Controls Hint | `STICK: Slide Striker   A: Slap Dash` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed full-table air hockey view.
- **Arena Geometry:** Single rectangular air-hockey table (`ARENA_WIDTH × ARENA_HEIGHT`) divided down the vertical center line into left (Red Team) and right (Teal Team) halves, with centered goal slots (`GOAL_HEIGHT` tall) on the left and right rails.
- **Surface & Palette:**
  - Table Surface: smooth `Paper (#FBF4E1)` air deck with perforated-dot center circle, crisp `Red (#D85036)` / `Dark Teal (#3D7674)` half-court markings, and heavy `Navy (#212F3C)` bumper rails.
  - Strikers: each player carries a flat circular mallet ring under their feet colored by team (`Red` vs `Dark Teal`).
  - Pucks: primary `Navy` puck with `Paper` ring; second `Mustard (#E3A73D)` puck drops from center at `MULTI_PUCK_SEC` remaining.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Slide your striker smoothly anywhere on your team's half of the table (`STRIKER_SPEED`).
- **Action (`A` / `confirm`):** Quick Slap Dash (`SLAP_IMPULSE` on `SLAP_COOLDOWN`) to lunge forward and hammer the puck at high speed (`MAX_PUCK_SPEED`).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `PLAYING` | Round start | Move: slide freely within own team half and slap-dash with `A` · Act: block incoming shots and strike pucks across the table · Affect: coordinate with teammates covering top/bottom lanes · Score: knock pucks into rival goal slot for `GOAL_POINTS` | Soft teammate separation; clamped cleanly to own table half | Round ends |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Striker (Player)** | Circle `STRIKER_RADIUS` | Responsive air-hockey sliding + `A` slap burst | Soft separation between teammates | Clamped to own half (`mid_x` boundary + outer rails) | Transfers elastic impulse + striker velocity to puck (`PUCK_HIT_BOOST`) |
| **Air Hockey Puck** | Circle `PUCK_RADIUS` | Low-friction glide (`PUCK_DRAG`) capped at `MAX_PUCK_SPEED` | Elastic reflection + striker velocity transfer | Elastic wall bounce (`WALL_BOUNCE`); crossing left/right goal mouth scores `GOAL_POINTS` and resets that puck at center after `PUCK_RESPAWN_SEC` | Clean puck-vs-puck elastic collision when two pucks are active |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating teams via `seat_teams` (`Team Zero` Red on left half; `Team One` Teal on right half).
- **Initial Player Spawns:** Evenly spaced vertically on each team's defensive half.
- **Player Respawn:** `None` (strikers stay live throughout).
- **Object / Hazard Spawns:** Primary puck launches gently from center on start; second puck drops from center when `MULTI_PUCK_SEC` remains (`"SECOND PUCK!"` callout).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `SINGLE_PUCK` | `SINGLE_PUCK_DURATION` | Stick + `A` | Teams rally one fast puck across the table, banking shots off top and bottom rails | `DOUBLE_PUCK` |
| `DOUBLE_PUCK` | `MULTI_PUCK_SEC` | Stick + `A` | Second Mustard puck joins the table simultaneously, turning defense and counter-attacks frantic | Round End |

- **Escalation:** `DOUBLE_PUCK` doubles active pucks on the table simultaneously so teams must split defensive lanes.
- **Anti-Stall Rule:** Gentle minimum puck drift keeps any slow puck moving away from exact wall corners (`MIN_PUCK_SPEED`), preventing deadlocks.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team goal score synced to each teammate's seat plate.
- **Final Ranking (1st → Last):** Team totals passed explicitly to `finish_with_team_totals(_team_scores)` (`Fixed Teams` scoring).
- **In-Round Tiebreakers:** Equal goal totals tie cleanly.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported even headcounts (`2, 4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `MULTI_PUCK_SEC` | `Set` | `15.0s` | Closing two-puck frenzy window |
| `SINGLE_PUCK_DURATION` | `Derived` | `ROUND_DURATION - MULTI_PUCK_SEC` | Single-puck phase (`30.0s`) |
| `TABLE_INNER_WIDTH` | `Set` | `1520.0 px` | Playable table deck width |
| `TABLE_INNER_HEIGHT` | `Set` | `720.0 px` | Playable table deck height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer table bumper rail width |
| `ARENA_WIDTH` | `Derived` | `TABLE_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `TABLE_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `GOAL_HEIGHT` | `Set` | `240.0 px` | Goal mouth height on left and right rails |
| `STRIKER_RADIUS` | `Set` | `42.0 px` | Striker mallet collision radius |
| `PUCK_RADIUS` | `Set` | `24.0 px` | Air-hockey puck radius |
| `STRIKER_SPEED` | `Set` | `460.0 px/s` | Base striker sliding speed |
| `SLAP_IMPULSE` | `Set` | `480.0 px/s` | Slap Dash burst on `A` |
| `SLAP_COOLDOWN` | `Set` | `0.8s` | Cooldown between slap bursts |
| `PUCK_START_SPEED` | `Set` | `360.0 px/s` | Initial faceoff serve velocity |
| `PUCK_HIT_BOOST` | `Set` | `520.0 px/s` | Minimum impulse imparted on crisp striker hit |
| `MAX_PUCK_SPEED` | `Set` | `1020.0 px/s` | Puck speed cap so saves remain readable |
| `MIN_PUCK_SPEED` | `Set` | `160.0 px/s` | Gentle air-jet floor so pucks never stall |
| `PUCK_DRAG` | `Set` | `0.18` | Very low air-table friction |
| `WALL_BOUNCE` | `Set` | `0.95` | Crisp rail restitution |
| `GOAL_POINTS` | `Set` | `1` | Points per goal |
| `PUCK_RESPAWN_SEC` | `Set` | `0.75s` | Delay before a scored puck re-serves from center |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales cleanly across even headcounts (`MIN_PLAYERS` to `MAX_PLAYERS`); teammates start in distributed vertical defense lanes so pairs naturally split top and bottom coverage.
- **Team / Role Markers:** Colored striker mallet rings under players (`Red` vs `Dark Teal`) plus optional diamond/circle markers under `SessionManager.pattern_markers`.

---

## 11. Edge Cases

- **Puck Pinned Between Striker and Wall:** Striker-vs-puck resolution projects the puck outward from the rail normal so pucks never tunnel outside the table or pin permanently.
- **Simultaneous Goals (Double Puck):** Both goals register cleanly on the same tick and each puck independently respawns after `PUCK_RESPAWN_SEC`.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural air-hockey table, strikers, and pucks + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Each bot tracks the most threatening puck in its vertical lane/half, positions defensively between the puck and its own goal, and fires a Slap Dash via `bot_play()` to drive pucks on goal when in strike range.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp puck impact spark rings, goal flash + screen shake + `"GOAL!"` callout, and `"DOUBLE PUCK!"` banner at `MULTI_PUCK_SEC`.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Strikers stay strictly inside their team's half while pucks cross freely and score `GOAL_POINTS` into the opposing goal mouth.
- [ ] **PASS if:** A second puck spawns cleanly at `MULTI_PUCK_SEC` and short-handed team rounds rank teams by `_team_scores`.
