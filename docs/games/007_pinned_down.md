# #7 Pinned Down!

> Status: `playable`  
> Scene: `res://minigames/007_pinned_down/pinned_down.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#7` |
| Title | `Pinned Down!` |
| Inspiration | TowerFall Ascension · Versus |
| Players | `4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Combat` |
| Intro Objective | `Pin rivals with one arrow. Tug teammates free to reload.` |
| Controls Hint | `STICK: Move & Aim   A: Shoot Arrow` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed single-screen archery arena with symmetrical cover pillars.
- **Arena Geometry:** Single rectangular courtyard (`ARENA_WIDTH × ARENA_HEIGHT`) with outer stone walls and four symmetrical cover blocks that catch missed arrows and anchor pinned rivals.
- **Surface & Palette:**
  - Floor: `Paper (#FBF4E1)` with subtle tile seams; cover blocks in `Navy (#212F3C)`-outlined cream stone.
  - Team indicators: **Red Team** (`Red #D85036` floor ring & fletching) vs **Teal Team** (`Dark Teal #3D7674` floor ring & fletching).
  - Pinned rivals show a bright `Mustard (#E3A73D)` arrow shaft + shrinking release ring so teammates spot rescues immediately.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Move at `PLAYER_SPEED` and aim your bow in your movement direction.
- **Action (`A` / `confirm`):** Fire your arrow at `ARROW_SPEED` while armed.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start; or `PINNED` freed/expired | Move: steer & aim at `PLAYER_SPEED` · Act: shoot arrow with `A` if armed; pick up lodged wall arrows on touch; touch pinned teammate to rescue and claim arrow · Affect: pin rival on arrow hit · Score: `+PIN_POINTS` for pinning a rival | Hit by enemy arrow (while `invuln` clear) → `PINNED` | Hit by enemy arrow → `PINNED` |
| `PINNED` | Struck by an enemy arrow | Move: none (pinned in place / pushed to nearest wall surface) · Act: none · Affect: none · Score: none | Teammate touching within `RESCUE_RADIUS` immediately frees them and steals the arrow; otherwise auto-frees after `PIN_DURATION` with brief `INVULN_DURATION` | Rescued by teammate OR `PIN_DURATION` expires → `ACTIVE` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE` / `PINNED`)** | Circle `PLAYER_RADIUS` | Stick steering (stationary while `PINNED`) | **If `ACTIVE` touches `PINNED` teammate:** frees teammate, reloads rescuer up to `MAX_ARROWS`, spawns `"RESCUED!"`. **If `ACTIVE` touches rival:** soft separation. | Slides along walls and cover blocks | **If `ACTIVE` with empty quiver touches `LODGED` arrow:** picks up arrow immediately |
| **Arrow (`FLYING` / `LODGED`)** | Capsule `ARROW_RADIUS` | Flies straight at `ARROW_SPEED` until hitting rival or wall, then turns `LODGED` | **If `FLYING` hits enemy `ACTIVE` (invuln clear):** pins enemy for `PIN_DURATION`, awards `PIN_POINTS` to shooter, attaches arrow to pin. **If `LODGED` touched by any `ACTIVE` without arrow:** picked up cleanly. | Sticks into wall/pillar as `LODGED` | Ignores other arrows |
| **Cover Pillar** | Rect `PILLAR_SIZE × PILLAR_SIZE` | Static | Blocks players cleanly | Static | Catches `FLYING` arrows as `LODGED` |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating seats join **Red Team** and **Teal Team** (`Fixed Teams`).
- **Initial Player Spawns:** Red Team spawns evenly along the left courtyard edge; Teal Team spawns evenly along the right courtyard edge; every archer starts armed with `STARTING_ARROWS`.
- **Player Respawn:** `None` (pinned players free via teammate tug or `PIN_DURATION` timeout with `INVULN_DURATION` shield).
- **Object / Hazard Spawns:** Every archer starts with one arrow (`MAX_ARROWS`); arrows remain in circulation (never deleted permanently — if an expired pin frees automatically, the arrow drops `LODGED` right there for pickup).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `SKIRMISH` | `SKIRMISH_PHASE_DURATION` | Stick + `A` shoot | Teams trade single-arrow shots, tug pinned allies free to reload, and recover lodged arrows | `FINAL_VOLLEY` |
| `FINAL_VOLLEY` | `FINAL_VOLLEY_SEC` | Stick + `A` shoot | Two bonus loose arrows drop at midfield and pins award `FINAL_PIN_POINTS` | Round End |

- **Escalation:** `FINAL_VOLLEY` drops bonus midfield arrows and boosts pin points so a trailing team can mount a comeback.
- **Anti-Stall Rule:** Arrows never vanish permanently (always lodged on walls or dropped when a pin expires), ensuring ammo is always recoverable.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Individual pin points scored (top scoreboard displays live **Red Team vs Teal Team** totals).
- **Final Ranking (1st → Last):** Team total comparison via `finish_with_current_scores()` using explicit `Fixed Teams` scoring (`RoundResult` sums team members' scores and awards winning team match points).
- **In-Round Tiebreakers:** Equal team totals tie cleanly under `Fixed Teams`.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `4` / `8` | Even team counts (`4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `60.0s` | Total round length |
| `FINAL_VOLLEY_SEC` | `Set` | `15.0s` | Final comeback window |
| `SKIRMISH_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_VOLLEY_SEC` | Main skirmish (`45.0s`) |
| `ARENA_INNER_WIDTH` | `Set` | `1520.0 px` | Courtyard floor width |
| `ARENA_INNER_HEIGHT` | `Set` | `720.0 px` | Courtyard floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Perimeter wall border |
| `ARENA_WIDTH` | `Derived` | `ARENA_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ARENA_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `PILLAR_SIZE` | `Set` | `104.0 px` | Square cover pillar side length |
| `PLAYER_RADIUS` | `Set` | `38.0 px` | Archer collision circle |
| `PLAYER_SPEED` | `Set` | `355.0 px/s` | Base movement speed |
| `STARTING_ARROWS` / `MAX_ARROWS` | `Set` | `1` / `1` | Single-arrow quiver |
| `ARROW_SPEED` | `Set` | `860.0 px/s` | Arrow flight speed |
| `ARROW_RADIUS` | `Set` | `14.0 px` | Arrow hit/pickup radius |
| `PIN_DURATION` | `Set` | `3.0s` | Auto-release timer on a pin |
| `RESCUE_RADIUS` | `Set` | `76.0 px` | Distance to tug a pinned teammate free |
| `INVULN_DURATION` | `Set` | `1.1s` | Post-release protection window |
| `PIN_POINTS` | `Set` | `1` | Points per pin during `SKIRMISH` |
| `FINAL_PIN_POINTS` | `Set` | `2` | Points per pin during `FINAL_VOLLEY` |
| `BOT_SHOOT_RANGE` | `Set` | `540.0 px` | Distance within which armed bots fire |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Plays even team headcounts from `MIN_PLAYERS` to `MAX_PLAYERS` cleanly (`2v2`, `3v3`, `4v4`).
- **Team / Role Markers:** Bold `Red` vs `Dark Teal` floor rings, matching bow/arrow fletching, and top team score banner make teams unmistakable from across the room while preserving each player's cast silhouette and `P#` tag.

---

## 11. Edge Cases

- **Simultaneous Mutual Pins:** Both arrows resolve on the same tick, awarding both teams points and pinning both archers cleanly.
- **Rescuer Already Armed:** Freeing a pinned teammate when the rescuer already holds an arrow still frees the teammate and drops the enemy arrow `LODGED` at their feet so no arrow is ever lost.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural courtyard, pillars, bows & arrows + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and steer/fire using `rng`.
- **Rescue first:** If a teammate is `PINNED`, unarmed (or closest) allies sprint directly to tug them free and claim the arrow.
- **Reload next:** If unarmed, bots path to the nearest `LODGED` arrow.
- **Hunt when armed:** Bots line up a clear shot on the nearest unpinned enemy within `BOT_SHOOT_RANGE` and press `A`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp bow-draw indicator and colored arrow trail (`Red` vs `Dark Teal`).
- Bold `"PINNED!"` flash + shrinking `3s` ring around pinned archers; `"RESCUED +ARROW!"` pop when a teammate tugs them free.
- Top team scoreboard (`RED TEAM` vs `TEAL TEAM`) updating live on every pin.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every archer starts with `STARTING_ARROWS`, fires on `A`, and cannot fire again until picking up a `LODGED` arrow or rescuing a pinned teammate.
- [ ] **PASS if:** Hitting an enemy pins them for `PIN_DURATION` and scores `PIN_POINTS` (or `FINAL_PIN_POINTS` during `FINAL_VOLLEY`).
- [ ] **PASS if:** Touching a `PINNED` teammate immediately frees them and awards an arrow cleanly without ever losing arrows from the arena.
- [ ] **PASS if:** `Fixed Teams` scoring awards equal winning match points to every member of the higher-scoring team.
