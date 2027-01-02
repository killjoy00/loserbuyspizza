# #100 You First!

> Status: `playable`  
> Scene: `res://minigames/100_you_first/you_first.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#100` |
| Title | `You First!` |
| Inspiration | Chicken · Cliff Brake |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Bluff` |
| Intro Objective | `Accelerate at the cliff. Brake closest to the edge.` |
| Controls Hint | `A: Slam Brakes (once per heat)` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` parallel cliff-edge racing lanes (`ARENA_WIDTH × ARENA_HEIGHT`).
- **Arena Geometry:** Single full-screen cliffside runway (`RUNWAY_INNER_WIDTH × RUNWAY_INNER_HEIGHT`) divided horizontally into one clear lane per active player, running left to right from the Start Line across distance markers (`ZONE_MARKS`) to the bold Red/Mustard **Cliff Drop** (`CLIFF_DROP_WIDTH` abyss on the right).
- **Surface & Palette:**
  - Runway Lanes: crisp `Paper (#FBF4E1)` lanes alternating subtle tint with `Navy (#212F3C)` lane dividers and progressive `Mustard (#E3A73D)` / `Red (#D85036)` danger chevrons near the cliff edge.
  - Cliff Drop: deep `Navy` chasm with bold hazard stripes along the precipice edge.
  - Braking Skid Marks: bold `Navy` tire tracks trailing behind each character once they slam the brakes, plus a floating bumper distance readout on settle.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** `None` (carts accelerate automatically down their lane so every player faces the exact same nerve test!).
- **Action (`A` / `confirm`):** Press once per heat to **Slam Brakes** (`BRAKE_DECEL`), leaving crisp skid marks as you slide toward the edge!
- **Secondary (`B`):** `None`
- **Secret Input:** `None` (all lanes are visible side-by-side so you can feel rivals holding their nerve!).

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACCELERATING` | Start of each heat | Move: accelerates automatically right at `HEAT_ACCEL` · Act: press `A` once to slam brakes · Affect: hold nerve to pressure rivals · Score: none yet | Crossing `CLIFF_X` launches into `FELL_OFF` | Presses `A` → `BRAKING`; passes `CLIFF_X` → `FELL_OFF` |
| `BRAKING` | Presses `A` while `ACCELERATING` | Move: skids forward while decelerating at `BRAKE_DECEL` · Act: none (committed!) · Affect: visible skid marks raise tension · Score: earns heat points once `STOPPED` | If you braked too late, skid still carries you past `CLIFF_X` → `FELL_OFF` | Velocity reaches zero → `STOPPED`; passes `CLIFF_X` → `FELL_OFF` |
| `STOPPED` | Decelerates to rest before `CLIFF_X` | Move: none · Act: watch rivals brake or plunge · Affect: none · Score: awarded proximity points (`HEAT_BEST_POINTS` down to `HEAT_MIN_POINTS`) when heat settles | Celebratory pose if closest to edge | Next heat starts or Round End |
| `FELL_OFF` | Passes `CLIFF_X` | Move: tumbles down cliff chasm · Act: none · Affect: none · Score: zero for this heat | `"OVER THE EDGE!"` callout + loss pose | Next heat starts or Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player Cart** | Circle `PLAYER_RADIUS` | Auto-accelerates right (`BASE_ACCEL` scaled per heat), then skids to a halt (`BRAKE_DECEL`) on `A` | Runs in dedicated horizontal lane (zero lane collisions) | Crossing `CLIFF_X` enters `FELL_OFF` | None |
| **Cliff Edge** | Vertical drop line at `CLIFF_X` | Static | Any player whose front bumper exceeds `CLIFF_X` tumbles off for zero points | Right edge of runway | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** One horizontal lane per active seat, aligned cleanly at the left Start Line at the start of each heat.
- **Player Respawn:** Automatic clean lane reset at the beginning of each of the `HEATS_PER_ROUND` heats.
- **Object / Hazard Spawns:** Heat speed multiplier (`HEAT_SPEED_STEP`) increases each heat so braking distance subtly grows across the three heats.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `HEAT_RUN` | `HEAT_RUN_SEC` (ends early once all players are `STOPPED` or `FELL_OFF`) | `A` (brake once) | Every lane accelerates together toward the cliff; players press `A` once to skid to a stop as close to the edge as they dare | `HEAT_SETTLE` |
| `HEAT_SETTLE` | `HEAT_SETTLE_SEC` | None | Survivors are ranked by proximity to `CLIFF_X`, scoring up to `HEAT_BEST_POINTS` (with closest bumper crowned `"NERVES OF STEEL!"`) | Next `HEAT_RUN` or Round End |

- **Escalation:** Each successive heat accelerates slightly faster (`HEAT_SPEED_STEP`), demanding earlier nerve calibration on Heat Three (`"FINAL HEAT!"` worth `FINAL_HEAT_MULT`!).
- **Anti-Stall Rule:** Automatic acceleration guarantees every heat resolves briskly even if nobody touches a button.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All `HEATS_PER_ROUND` heats settle, OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Cumulative heat points across all three heats.
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact total score ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `HEATS_PER_ROUND` | `Set` | `3` | Number of cliff-brake heats per round |
| `HEAT_RUN_SEC` | `Set` | `7.5s` | Maximum drive time per heat |
| `HEAT_SETTLE_SEC` | `Set` | `2.5s` | Proximity scoring display pause |
| `HEAT_DURATION` | `Derived` | `HEAT_RUN_SEC + HEAT_SETTLE_SEC` | Length of one full heat (`10.0s`) |
| `ROUND_DURATION` | `Derived` | `HEATS_PER_ROUND * HEAT_DURATION` | Total round length (`30.0s`) |
| `RUNWAY_INNER_WIDTH` | `Set` | `1520.0 px` | Full runway + chasm width |
| `RUNWAY_INNER_HEIGHT` | `Set` | `720.0 px` | Full lane stack height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border frame |
| `ARENA_WIDTH` | `Derived` | `RUNWAY_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `RUNWAY_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `CLIFF_DROP_WIDTH` | `Set` | `240.0 px` | Right-side chasm width past the cliff edge |
| `PLAYER_RADIUS` | `Set` | `34.0 px` | Character bumper radius |
| `BASE_ACCEL` | `Set` | `260.0 px/s^2` | Heat one acceleration |
| `HEAT_SPEED_STEP` | `Set` | `1.18` | Acceleration multiplier per heat |
| `MAX_RUN_SPEED` | `Set` | `660.0 px/s` | Top runway speed cap |
| `BRAKE_DECEL` | `Set` | `520.0 px/s^2` | Skid deceleration once `A` is pressed |
| `HEAT_BEST_POINTS` | `Set` | `5` | Points for closest safe bumper to the cliff |
| `HEAT_MIN_POINTS` | `Set` | `1` | Minimum points for stopping safely on the runway |
| `FINAL_HEAT_MULT` | `Set` | `2` | Point multiplier on the final heat |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported across `MIN_PLAYERS` to `MAX_PLAYERS`; lane pitch scales cleanly across vertical runway height while keeping every character at full arena scale per [_SHARED_RULES.md](_SHARED_RULES.md) with crisp staggered depth.
- **Team / Role Markers:** Free-for-all; every racer retains cast ink and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Everyone Goes Over The Edge:** Heat settles cleanly with zero points awarded and advances to the next heat without stalling.
- **Simultaneous Closest Bumper:** Exact proximity ties both receive `HEAT_BEST_POINTS`.
- **Timer Expiring Mid-Action:** Any unfinished heat settles immediately before emitting `RoundResult`.
- **Asymmetric Disconnect Override:** `None`; disconnected seats coast off cleanly without stalling the heat.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`PhaseTimer`](../../scripts/shared/phase_timer.gd), [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural flat cliffside lanes, tire skids, and danger markers + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Each bot computes exact stopping distance from current velocity and `BRAKE_DECEL` plus a seeded nerve margin (`rng`) and triggers `A` via `bot_play()`—giving bold photo-finish stops and occasional dramatic overshoots at easier bot levels!

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Bold tire skid streaks, `"SKID!"` smoke puffs on brake press, `"OVER THE EDGE!"` tumble animation, and crisp `"CLOSEST!"` / `"FINAL HEAT!"` banners.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Pressing `A` transitions `ACCELERATING` → `BRAKING` → `STOPPED`, awarding higher points the closer a safe bumper rests to `CLIFF_X`, and zero points if it passes `CLIFF_X`.
- [ ] **PASS if:** All three heats resolve automatically even with zero human input.
