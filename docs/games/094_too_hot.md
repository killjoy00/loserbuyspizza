# #94 Too Hot!

> Status: `playable`  
> Scene: `res://minigames/094_too_hot/too_hot.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#94` |
| Title | `Too Hot!` |
| Inspiration | Hot Potato |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Chase` |
| Intro Objective | `Bump rivals to pass the sizzling potato before it pops.` |
| Controls Hint | `STICK: Run   A: Dash Pass` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed kitchen floor arena.
- **Arena Geometry:** Single rectangular kitchen arena (`ARENA_WIDTH × ARENA_HEIGHT`) with two low center prep counters (`COUNTER_WIDTH × COUNTER_HEIGHT`) to weave around while dodging the potato holder.
- **Surface & Palette:**
  - Floor: warm `Paper (#FBF4E1)` checkered tile kitchen floor with `Navy (#212F3C)` perimeter walls.
  - Prep Counters: `Dark Teal (#3D7674)` butcher blocks with `Navy` outlines.
  - Hot Potato: oversized sizzling `Red (#D85036)` / `Mustard (#E3A73D)` potato icon pulsing above the holder's head (`FUSE_PULSE_HZ`, never exceeding `<= 3.0 Hz`), accompanied by a glowing danger ring under their feet.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Run freely across the kitchen (`RUNNER_SPEED`; potato holder runs slightly faster at `HOLDER_SPEED_MULT` so chases stay electric!).
- **Action (`A` / `confirm`):** Quick Dash (`DASH_IMPULSE` on `DASH_COOLDOWN`) to lunge into a rival and hand off the potato, or evade the holder.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `SAFE` | Round start (non-holder); or after passing the potato | Move: run at `RUNNER_SPEED` and dash with `A` · Act: evade the holder · Affect: bump pass-lock shields prevent immediate take-back · Score: earn `SAFE_BURST_POINTS` each time the fuse blows while someone else holds it | Touching the potato holder (outside `PASS_BACK_LOCK_SEC`) transfers the potato to you | Receives potato → `HOLDING` |
| `HOLDING` | Seeded start of each burst; or bumped by holder | Move: sprint at `RUNNER_SPEED * HOLDER_SPEED_MULT` and dash with `A` · Act: bump any eligible rival to pass the potato (fuse timer survives the pass!) · Affect: transfers potato on contact · Score: zero on burst if still holding | Fuse pops at a hidden seeded time (`FUSE_MIN_SEC`–`FUSE_MAX_SEC`), giving you a scorch mark | Passes potato → `SAFE` (with `PASS_BACK_LOCK_SEC` protection against previous receiver); fuse blows → scorch mark + next burst |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`SAFE` / `HOLDING`)** | Circle `PLAYER_RADIUS` | Omnidirectional steering + `A` dash (`TopdownMover`) | When `HOLDING` bumps an eligible `SAFE` rival (not pass-back locked), potato transfers instantly with a knockback bounce and `"HOT!"` callout | Clamped inside kitchen walls | Slides cleanly around center Prep Counters |
| **Prep Counter** | Rect `COUNTER_WIDTH` × `COUNTER_HEIGHT` | Static | Smooth circle-vs-rect slide | Inside arena bounds | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** One seeded player starts holding the Hot Potato at the beginning of each burst (cycling fairly away from the last scorched seat when possible).
- **Initial Player Spawns:** Evenly spaced around a center spawn ring (`SPAWN_RING_RADIUS`).
- **Player Respawn:** `None` (all players stay active through all `BURST_COUNT` bursts; scorched players accumulate visible scorch pips).
- **Object / Hazard Spawns:** Two symmetrical Prep Counters sit left and right of center; a fresh seeded fuse (`FUSE_MIN_SEC`–`FUSE_MAX_SEC`) starts for each burst.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `HOT_FUSE` | `FUSE_MIN_SEC`–`FUSE_MAX_SEC` (seeded) | Stick + `A` | Players pass the sizzling potato by bumping rivals; fuse carries over across every pass until it bursts | `BURST_PAUSE` |
| `BURST_PAUSE` | `BURST_HOLD_SEC` | Stick (free movement) | Potato pops on the holder (scorch mark!), every other player scores `SAFE_BURST_POINTS`, and the next burst lights up | Next `HOT_FUSE` or Round End |

- **Escalation:** The potato's warning ring intensifies and pulse rate steps up (`FUSE_WARN_HZ`, strictly `<= 3.0 Hz`) as the fuse enters its final seconds, and final bursts shorten slightly so five pops pack into `ROUND_DURATION`.
- **Anti-Stall Rule:** `HOLDER_SPEED_MULT` guarantees the holder can always catch fleeing players, and `PASS_BACK_LOCK_SEC` stops awkward ping-ponging between two players.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All `BURST_COUNT` bursts resolve, OR `ROUND_DURATION` expires (whichever happens first).
- **Bottom `SeatPlate` Metric:** Safe bursts survived (`SAFE_BURST_POINTS` earned each time you are NOT holding the potato when it bursts — so fewer scorch marks directly equals a higher `SeatPlate` score!).
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact score ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Maximum round clock |
| `BURST_COUNT` | `Set` | `5` | Number of sizzling potato bursts per round |
| `FUSE_MIN_SEC` / `FUSE_MAX_SEC` | `Set` | `5.8s` / `8.2s` | Randomized seeded fuse duration per burst |
| `BURST_HOLD_SEC` | `Set` | `1.1s` | Brief pop celebration before lighting the next potato |
| `ARENA_INNER_WIDTH` | `Set` | `1520.0 px` | Kitchen floor width |
| `ARENA_INNER_HEIGHT` | `Set` | `720.0 px` | Kitchen floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer kitchen wall border |
| `ARENA_WIDTH` | `Derived` | `ARENA_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ARENA_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `COUNTER_WIDTH` / `COUNTER_HEIGHT` | `Set` | `210.0 px` / `110.0 px` | Center kitchen prep counter dimensions |
| `SPAWN_RING_RADIUS` | `Set` | `270.0 px` | Initial spawn ring radius |
| `PLAYER_RADIUS` | `Set` | `36.0 px` | Player collision radius |
| `PASS_RADIUS` | `Set` | `84.0 px` | Contact distance to hand off the potato |
| `RUNNER_SPEED` | `Set` | `365.0 px/s` | Base running speed for safe players |
| `HOLDER_SPEED_MULT` | `Set` | `1.14` | Speed advantage for the potato holder |
| `DASH_IMPULSE` | `Set` | `450.0 px/s` | Dash impulse on `A` |
| `DASH_COOLDOWN` | `Set` | `1.05s` | Cooldown between dashes |
| `PASS_BACK_LOCK_SEC` | `Set` | `1.0s` | Prevents immediate pass-back to the previous holder |
| `SAFE_BURST_POINTS` | `Set` | `1` | Points awarded to every non-holder on each burst |
| `FUSE_PULSE_HZ` | `Set` | `1.8 Hz` | Base potato warning pulse (`<= 3.0 Hz`) |
| `FUSE_WARN_HZ` | `Set` | `2.8 Hz` | Imminent burst warning pulse (`<= 3.0 Hz`) |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales cleanly from `MIN_PLAYERS` to `MAX_PLAYERS`; in two-player rounds, `PASS_BACK_LOCK_SEC` creates tense cat-and-mouse jukes before each handoff.
- **Team / Role Markers:** Free-for-all; the holder displays a pulsing `Red`/`Mustard` danger ring, floating sizzling potato above `rig.get_tag_top()`, and scorch pips under scorched players.

---

## 11. Edge Cases

- **Holder Leaves Mid-Fuse:** `_on_seat_leaving()` immediately reassigns the potato to the nearest remaining active seat (preserving fuse momentum) without awarding a false burst.
- **Pass-Back Lock At Two Players:** Only blocks the immediate handoff back for `PASS_BACK_LOCK_SEC`, after which the holder can bump right back cleanly.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural kitchen floor, counters, and sizzling potato FX + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- When `HOLDING`, a bot sprints aggressively toward the nearest eligible (non-locked) rival around counters and dashes via `bot_play()` within strike range.
- When `SAFE`, a bot flees away from the holder using the prep counters for cover and dashes away if the holder closes in.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Big `"POP!"` / `"SCORCHED!"` explosion ring + screen shake on each burst, `"HOT!"` callout on every handoff, and a `"BURST X / Y"` badge in the upper-left corner.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Passing the potato preserves the active fuse timer and enforces `PASS_BACK_LOCK_SEC` against immediate return passes.
- [ ] **PASS if:** Five bursts resolve cleanly within `ROUND_DURATION` and fewer scorch marks strictly yields a higher final rank.
