# #97 Last Slice!

> Status: `playable`  
> Scene: `res://minigames/097_last_slice/last_slice.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#97` |
| Title | `Last Slice!` |
| Inspiration | Original · Title-Screen Pizza Arena |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Survival` |
| Intro Objective | `Stay on the giant pizza as slices drop away.` |
| Controls Hint | `STICK: Move   A: Bump Dash` |

---

## 2. View & Arena

- **Camera / View:** `Isometric` fixed single-screen framing over a warm checkered pizza table.
- **Arena Geometry:** Giant circular pizza of radius `PIZZA_RADIUS` with vertical perspective squash `Y_SQUASH` (`ARENA_WIDTH × ARENA_HEIGHT`), divided radially into `SLICE_COUNT` equal triangular wedges (`SOLID` → `CRACKING` → `DROPPED`).
- **Surface & Palette:**
  - Tablecloth backdrop: `Paper (#FBF4E1)` with subtle `Navy (#212F3C)` / `Red (#D85036)` gingham border trim.
  - Pizza crust rim: `Mustard (#E3A73D)` with `Navy` outline; melted cheese interior: `Paper` tinted warm cream with flat `Red` pepperoni circles.
  - Cracking wedge warning: shakes horizontally and flashes `Red` crack seams at `WARNING_FLASH_HZ` (`<= 3.0 Hz`).
  - Dropped slice void: reveals the darker `Navy` table shadow underneath so safe vs. empty wedges read in one glance.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Steer across remaining solid pizza slices with responsive acceleration (`MOVE_ACCEL`), top speed (`MOVE_MAX_SPEED`), and drag (`MOVE_DRAG`).
- **Action (`A` / `confirm`):** Short bump dash (`DASH_IMPULSE`) in stick direction (or facing direction if neutral) on cooldown (`DASH_COOLDOWN`) to shove rivals onto cracking wedges.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ON_PIZZA` | Round start | Move: steer & brake on solid/cracking wedges · Act: bump dash with `A` · Affect: elastic body-bump rivals (stronger while dashing) · Score: accumulate survival time and ring-out credit | Bumped by rivals; if center steps over a `DROPPED` wedge or beyond `PIZZA_RADIUS`, falls off | Steps over void or beyond `PIZZA_RADIUS` → `FALLING` |
| `FALLING` | Center leaves solid/cracking pizza surface | Move: none · Act: none · Affect: none · Score: survival clock freezes; last bumper within `BUMP_CREDIT_WINDOW` earns KO credit | Shrinks and tumbles off the table in `Z_FALLEN` band | `FALL_DURATION` expires → `ELIMINATED` |
| `ELIMINATED` | `FALL_DURATION` completes | Move: none · Act: none · Affect: none · Score: keeps recorded survival time and KO count | Watches remaining players battle for the last slice | Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ON_PIZZA`)** | Circle `PLAYER_RADIUS` | Stick steering + `A` bump dash | Elastic knockback separation (`BUMP_BASE_IMPULSE`, boosted by `DASH_BUMP_MULT` if dashing); records `last_bumped_by` for `BUMP_CREDIT_WINDOW` | Stepping beyond `PIZZA_RADIUS` or onto a `DROPPED` wedge enters `FALLING` | Standing on `CRACKING` wedge is safe until it becomes `DROPPED` |
| **Pizza Slice (`SLICE_COUNT`)** | Radial wedge of radius `PIZZA_RADIUS` | Static until `CRACKING` shake, then drops away | Supports players while `SOLID` or `CRACKING`; drops players when `DROPPED` | Fixed to pizza center | Adjacent wedges drop independently |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced on a ring of radius `SPAWN_RING_RADIUS` around the pizza center so every seat starts squarely on a `SOLID` slice.
- **Player Respawn:** `None` (single-life survival per round).
- **Object / Hazard Spawns:** All `SLICE_COUNT` slices begin `SOLID`. After `INITIAL_GRACE_SEC`, slices enter `CRACKING` one at a time on interval `SLICE_DROP_INTERVAL` (seeded order via `rng`) for `SLICE_WARNING_SEC` before turning `DROPPED`, leaving `FINAL_SLICE_COUNT` slice standing for the climax.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `WARMUP` | `INITIAL_GRACE_SEC` | Stick + `A` dash | Full pizza is intact; players jostle for center position | `CRUMBLING` |
| `CRUMBLING` | `CRUMBLING_PHASE_DURATION` | Stick + `A` dash | One seeded slice cracks for `SLICE_WARNING_SEC` and drops every `SLICE_DROP_INTERVAL` until only `FINAL_SLICE_COUNT` remains | `FINAL_SLICE` (or Round End if `<= MIN_ALIVE_TO_CONTINUE` remain) |
| `FINAL_SLICE` | `FINAL_SLICE_DURATION` | Stick + `A` dash | Single final wedge stays standing while its outer crust trims inward down to `FINAL_RADIUS_MULT` | Round End |

- **Escalation:** Each dropped slice shrinks the safe footing and forces tighter bump exchanges until the final slice showdown.
- **Anti-Stall Rule:** `CRUMBLING` automatically removes wedges down to `FINAL_SLICE_COUNT`, and `FINAL_SLICE` trims the remaining wedge's tip/crust to force contact before `ROUND_DURATION`.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `<= MIN_ALIVE_TO_CONTINUE` player remains `ON_PIZZA` (after a brief `WINNER_HOLD_SEC` victory beat), OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Whole survival seconds while `ON_PIZZA` (stops when eliminated).
- **Final Ranking (1st → Last):** Ordered via `finish_with_sort_keys()` by `[alive_flag, survival_sec, ko_count]` (survivors outrank eliminated players; longer survival beats earlier fall; knockouts break ties).
- **In-Round Tiebreakers:** Players surviving to `ROUND_DURATION` break ties by `ko_count` (rivals bumped off); exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Maximum round length |
| `INITIAL_GRACE_SEC` | `Set` | `3.0s` | Full-pizza opening scramble |
| `SLICE_COUNT` | `Set` | `8` | Equal radial pizza slices |
| `FINAL_SLICE_COUNT` | `Set` | `1` | Slices left standing at climax |
| `DROPPED_SLICE_TOTAL` | `Derived` | `SLICE_COUNT - FINAL_SLICE_COUNT` | Total slices dropped (`7`) |
| `SLICE_DROP_INTERVAL` | `Set` | `4.5s` | Cadence between slice cracks |
| `SLICE_WARNING_SEC` | `Set` | `2.0s` | Shake & crack telegraph before a wedge drops |
| `CRUMBLING_PHASE_DURATION` | `Derived` | `DROPPED_SLICE_TOTAL * SLICE_DROP_INTERVAL` | Crumbling window (`31.5s`) |
| `FINAL_SLICE_DURATION` | `Derived` | `ROUND_DURATION - INITIAL_GRACE_SEC - CRUMBLING_PHASE_DURATION` | Final-slice climax (`10.5s`) |
| `WINNER_HOLD_SEC` | `Set` | `1.1s` | Brief victory beat when last player stands |
| `WARNING_FLASH_HZ` | `Set` | `2.5 Hz` | Cracking-wedge pulse rate (`<= 3.0 Hz`) |
| `PIZZA_RADIUS` | `Set` | `390.0 px` | Outer crust radius before Y-squash |
| `Y_SQUASH` | `Set` | `0.80` | Isometric vertical compression |
| `ARENA_WIDTH` | `Derived` | `PIZZA_RADIUS * 2.0 + 160.0` | Pizza + tablecloth margin (`940.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `PIZZA_RADIUS * Y_SQUASH * 2.0 + 120.0` | Squashed pizza + margin (`744.0 px <= 820.0 px`) |
| `SPAWN_RING_RADIUS` | `Derived` | `PIZZA_RADIUS * 0.56` | Starting ring radius (`218.4 px`) |
| `FINAL_RADIUS_MULT` | `Set` | `0.78` | Final-slice outer trim factor |
| `PLAYER_RADIUS` | `Set` | `44.0 px` | Collision circle radius |
| `SEAM_FORGIVENESS_PX` | `Derived` | `PLAYER_RADIUS * 0.25` | Forgiving footing margin near slice seams (`11.0 px`) |
| `MOVE_ACCEL` | `Set` | `1600.0 px/s^2` | Stick acceleration |
| `MOVE_MAX_SPEED` | `Set` | `370.0 px/s` | Base top steering speed |
| `MOVE_DRAG` | `Set` | `3.2` | Velocity damping per second |
| `DASH_IMPULSE` | `Set` | `470.0 px/s` | Burst impulse on `A` press |
| `DASH_COOLDOWN` | `Set` | `1.1s` | Delay between bump dashes |
| `BUMP_BASE_IMPULSE` | `Set` | `340.0 px/s` | Standard player-to-player bump velocity |
| `DASH_BUMP_MULT` | `Set` | `1.45` | Extra knockback when bumper is dashing |
| `BUMP_CREDIT_WINDOW` | `Set` | `3.5s` | Attribution window for ring-out KO credit |
| `FALL_DURATION` | `Set` | `0.45s` | Tumble animation before `ELIMINATED` |
| `MIN_ALIVE_TO_CONTINUE` | `Set` | `1` | Round finishes once at most this many stand |
| `BOT_DASH_RANGE` | `Set` | `155.0 px` | Distance at which bots dash into a nearby rival |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. All seats spawn evenly around `SPAWN_RING_RADIUS`; pizza radius stays constant so small groups feel brisk once early wedges fall and full rooms are pure bumper chaos.
- **Team / Role Markers:** Free-for-all—every character keeps its cast color, full arena scale (per [_SHARED_RULES.md](_SHARED_RULES.md)), and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Falls:** Per [_SHARED_RULES.md](_SHARED_RULES.md), all falls on the same physics tick resolve before checking `<= MIN_ALIVE_TO_CONTINUE`; simultaneous final falls record identical `survival_sec` and share rank unless broken by `ko_count`.
- **Edge Seam Between Two Wedges:** A player's slice index is computed from `atan2(local_y, local_x)`; standing within `SEAM_FORGIVENESS_PX` of a `SOLID` slice keeps footing forgiving near seams.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (disconnected seats drift passively and can be bumped off or dropped by cracking slices).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural screen-print pizza & tablecloth + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` presses and steer directly via `rng`-seeded personality weights.
- Each bot computes the centroid of the safest `SOLID` slice (avoiding `CRACKING` and `DROPPED` wedges with high urgency), steers inward toward safe cheese, and triggers `A` bump dash when a rival sits between the bot and the nearest void within `BOT_DASH_RANGE`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Shaking slice outline with pulsing `Red` crack lines during `SLICE_WARNING_SEC`, then downward drop trail when `DROPPED`.
- Crisp `Mustard`/`Paper` impact starburst + screen micro-shake (`fx_rng`) on bump-dash collisions.
- Rising `"KO!"` cutout callout when a bumped rival tumbles off the table, and `"LAST SLICE!"` banner on early survival win.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Exactly `DROPPED_SLICE_TOTAL` slices crack (`SLICE_WARNING_SEC`) and drop in seeded order, leaving `FINAL_SLICE_COUNT` standing by `FINAL_SLICE`.
- [ ] **PASS if:** Standing on a `CRACKING` wedge remains safe until it flips `DROPPED`, at which point any player over that wedge enters `FALLING` → `ELIMINATED`.
- [ ] **PASS if:** Bumping a rival off within `BUMP_CREDIT_WINDOW` credits `ko_count` to the bumper.
- [ ] **PASS if:** When `<= MIN_ALIVE_TO_CONTINUE` players remain, the round finishes after `WINNER_HOLD_SEC` with the survivor ranked 1st via `finish_with_sort_keys()`.
- [ ] **PASS if:** Two runs with the same `rng_seed` drop the exact same slice order and produce identical rankings.
