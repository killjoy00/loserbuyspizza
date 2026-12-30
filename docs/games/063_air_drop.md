# #63 Air Drop!

> Status: `playable`  
> Scene: `res://minigames/063_air_drop/air_drop.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#63` |
| Title | `Air Drop!` |
| Inspiration | Super Monkey Ball · Monkey Target |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Precision` |
| Intro Objective | `Launch off the ramp, glide onto moving rafts, bump rivals.` |
| Controls Hint | `STICK: Pitch & Steer   A: Open / Close Glider` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` fixed sky-and-ocean landing vista so everyone sees the ramp, wind currents, and all moving rafts at once.
- **Arena Geometry:** Single side-view sky canvas (`ARENA_WIDTH × ARENA_HEIGHT`) with a sloped launch ramp on the left (`RAMP_WIDTH`), open gliding airspace above, and an ocean waterline along the bottom carrying `RAFT_COUNT` oscillating target rafts of three tiers (`BIG`, `MEDIUM`, `TINY`).
- **Surface & Palette:**
  - Sky backdrop: `Paper (#FBF4E1)` with flat print clouds; ocean strip: `Water (#5A9EB1)` with `Navy (#212F3C)` wave crests.
  - Launch ramp: `Mustard (#E3A73D)` / `Navy` checkered ski chute.
  - Rafts: `Dark Teal (#3D7674)` wide raft (`BIG_RAFT_POINTS`), `Mustard` medium raft (`MED_RAFT_POINTS`), and `Red (#D85036)` tiny golden-bullseye raft (`TINY_RAFT_POINTS`).

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - On the ramp (`ROLLING`): push right to tuck for extra launch speed or left to ease back.
  - In the air (`DIVING` / `GLIDING`): steer horizontally and pitch nose up/down (`GLIDE_STEER_ACCEL`) to stretch your glide or dive onto a moving raft.
- **Action (`A` / `confirm`):** Toggle glider wings open (`GLIDING`, slow descent + strong air control) vs closed (`DIVING`, steep fast drop to lock onto a raft right underneath you!). Auto-opens briefly at the ramp lip if untouched.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ROLLING` | Flight enters `FLIGHT_ACTIVE` | Move: adjust launch speed with stick · Act: prepare glider timing · Affect: none on ramp · Score: none | Slides rapidly down left ramp toward launch lip | Passes ramp lip → `GLIDING` |
| `GLIDING` | Launches off ramp lip; or presses `A` while `DIVING` | Move: steer horizontally and flare gently with stick · Act: press `A` to fold into `DIVING` · Affect: bump mid-air rivals away from target rafts · Score: landing on a raft awards its tier points | Bumped by mid-air rivals; touches raft → `LANDED`, touches water → `SPLASHED` | Presses `A` → `DIVING`; touches raft → `LANDED`; touches water → `SPLASHED` |
| `DIVING` | Presses `A` while `GLIDING` | Move: fast steep drop with crisp horizontal nudge · Act: press `A` to re-open `GLIDING` · Affect: stronger downward bump on rivals · Score: landing on a raft awards its tier points | Touches raft → `LANDED`; touches water → `SPLASHED` | Presses `A` → `GLIDING`; touches raft → `LANDED`; touches water → `SPLASHED` |
| `LANDED` | Touches top deck of any moving raft | Move: rides raft deck · Act: none · Affect: none · Score: earns `BIG_RAFT_POINTS`, `MED_RAFT_POINTS`, or `TINY_RAFT_POINTS` (plus `BULLSEYE_BONUS` near raft center) | Celebrates on raft until next flight | Flight `FLIGHT_SCORE` ends → next flight (`ROLLING`) or Round End |
| `SPLASHED` | Touches ocean water (or flight timer ends mid-air) | Move: none · Act: none · Affect: none · Score: `WATER_POINTS` | Bobs in water with splash ring | Flight `FLIGHT_SCORE` ends → next flight (`ROLLING`) or Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Gliding Player** | Circle `PLAYER_RADIUS` | Ramp gravity, glider lift/drag, or fast dive | Mid-air elastic bump (`AIR_BUMP_IMPULSE`) to shove rivals off small rafts before touchdown | Clamped inside sky edges; crossing bottom `WATERLINE_Y` enters `SPLASHED` | Touching top of any Raft enters `LANDED` and awards points |
| **Moving Raft (`RAFT_COUNT`)** | Rect `RAFT_WIDTH × RAFT_HEIGHT` | Oscillates horizontally across the ocean lane (`RAFT_SPEED`) | Catches descending players and carries `LANDED` players | Reverses smoothly within ocean lane | Stays in separate non-overlapping horizontal patrol bands |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** All seats launch simultaneously from staggered spots on the left ski ramp at the start of each flight (`FLIGHTS_PER_ROUND`).
- **Player Respawn:** Every seat resets cleanly to the ramp for the second flight while keeping cumulative score.
- **Object / Hazard Spawns:** `RAFT_COUNT` rafts (`BIG`, `MEDIUM`, `TINY`) oscillate along the bottom ocean with seeded phases (`rng`), speeding up slightly on the second flight (`FLIGHT_TWO_SPEED_MULT`).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `FLIGHT_ACTIVE` | `FLIGHT_FLY_SEC` | Stick + `A` glider toggle | All players launch simultaneously off the ramp, glide/dive, bump rivals mid-air, and touch down on moving rafts | `FLIGHT_SCORE` |
| `FLIGHT_SCORE` | `FLIGHT_SCORE_SEC` | None | Displays flight touchdown totals and celebrates raft winners before resetting to the ramp | Next flight `FLIGHT_ACTIVE`, or Round End after `FLIGHTS_PER_ROUND` |

- **Escalation:** Flight two speeds up the rafts (`FLIGHT_TWO_SPEED_MULT`) and adds a light tailwind so players must time their glider fold sharply for the tiny high-value raft.
- **Anti-Stall Rule:** `PhaseTimer` advances automatically if everyone lands early or when `FLIGHT_FLY_SEC` expires, fitting all `FLIGHTS_PER_ROUND` flights cleanly inside `ROUND_DURATION`.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `FLIGHT_SCORE` completes on the final flight (`ROUND_DURATION` expires).
- **Bottom `SeatPlate` Metric:** Cumulative landing points across both flights.
- **Final Ranking (1st → Last):** Descending by total landing score via `finish_with_current_scores()` (explicit `Individual` scoring).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `FLIGHTS_PER_ROUND` | `Set` | `2` | Two simultaneous flights per round |
| `FLIGHT_FLY_SEC` | `Set` | `12.5s` | Launch, glide, and landing window per flight |
| `FLIGHT_SCORE_SEC` | `Set` | `2.5s` | Touchdown celebration beat per flight |
| `FLIGHT_DURATION` | `Derived` | `FLIGHT_FLY_SEC + FLIGHT_SCORE_SEC` | Total duration per flight (`15.0s`) |
| `ROUND_DURATION` | `Derived` | `FLIGHTS_PER_ROUND * FLIGHT_DURATION` | Total round length (`30.0s`) |
| `SKY_WIDTH` | `Set` | `1520.0 px` | Side-view arena interior width |
| `SKY_HEIGHT` | `Set` | `720.0 px` | Side-view arena interior height |
| `WALL_PAD` | `Set` | `20.0 px` | Perimeter frame border |
| `ARENA_WIDTH` | `Derived` | `SKY_WIDTH + 2.0 * WALL_PAD` | Total width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `SKY_HEIGHT + 2.0 * WALL_PAD` | Total height (`760.0 px <= 820.0 px`) |
| `RAMP_WIDTH` | `Set` | `240.0 px` | Left launch ski ramp span |
| `WATERLINE_Y` | `Derived` | `SKY_HEIGHT - 84.0` | Ocean surface height inside frame (`636.0 px`) |
| `PLAYER_RADIUS` | `Set` | `32.0 px` | Mid-air bump & landing footprint |
| `LAUNCH_SPEED_MIN` / `MAX` | `Set` | `240.0 px/s` / `460.0 px/s` | Horizontal speed leaving the ramp lip |
| `GLIDE_GRAVITY` | `Set` | `135.0 px/s^2` | Gentle downward pull while wings open |
| `GLIDE_MAX_FALL` | `Set` | `115.0 px/s` | Terminal glide sink rate |
| `DIVE_GRAVITY` | `Set` | `860.0 px/s^2` | Fast steep drop with wings folded |
| `GLIDE_STEER_ACCEL` | `Set` | `540.0 px/s^2` | Horizontal air steering acceleration |
| `AIR_BUMP_IMPULSE` | `Set` | `250.0 px/s` | Mid-air player collision knockback |
| `RAFT_COUNT` | `Set` | `3` | Three tiered moving rafts |
| `RAFT_HEIGHT` | `Set` | `26.0 px` | Raft deck thickness |
| `BIG_RAFT_WIDTH` / `POINTS` | `Set` | `240.0 px` / `1` | Wide safe raft |
| `MED_RAFT_WIDTH` / `POINTS` | `Set` | `155.0 px` / `3` | Mid-size raft |
| `TINY_RAFT_WIDTH` / `POINTS` | `Set` | `96.0 px` / `5` | High-value tiny target raft |
| `BULLSEYE_BONUS` | `Set` | `1` | Bonus point for landing near the exact raft center |
| `WATER_POINTS` | `Set` | `0` | Splashdown points |
| `RAFT_SPEED` | `Set` | `130.0 px/s` | Base horizontal raft patrol speed |
| `FLIGHT_TWO_SPEED_MULT` | `Set` | `1.35` | Raft speed boost on flight two |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. All players fly simultaneously across the full sky so 8p creates joyful mid-air bumping battles over the tiny high-point raft.
- **Team / Role Markers:** Free-for-all—glider wings match each player's cast color and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Multiple Players Landing on One Raft:** Every player who touches down on a raft scores its full tier points independently; mid-air bumping happens before touchdown.
- **All Players Land Early:** If every seat reaches `LANDED` or `SPLASHED` with more than `FLIGHT_SCORE_SEC` left in `FLIGHT_ACTIVE`, keep waiting cleanly or jump smoothly to the next flight on clock so timing stays synced to `ROUND_DURATION`.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (disconnected seats auto-glide off the ramp cleanly).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd) + [`PhaseTimer`](../../scripts/shared/phase_timer.gd)
- **External Data / Assets:** `None` (procedural ramp, gliders, moving rafts, ocean + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and aim for rafts using `rng`.
- Each flight, every bot selects a target raft (weighted toward `TINY` or `MEDIUM` based on seeded greed), adjusts ramp launch speed to match the raft's predicted X position, steers smoothly over the raft, and folds its glider (`DIVING`) once vertically aligned above the deck.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp outstretched paper-plane glider wings above `GLIDING` players that tuck tight during `DIVING`.
- Water splash arcs on `SPLASHED`, starburst + rising `"+TINY_RAFT_POINTS"` / `"BULLSEYE!"` stamps on `LANDED`, and live flight counter badge across `FLIGHTS_PER_ROUND`.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Exactly `FLIGHTS_PER_ROUND` simultaneous flights complete inside `ROUND_DURATION` with zero overtime.
- [ ] **PASS if:** Pressing `A` in mid-air toggles cleanly between `GLIDING` (slow descent) and `DIVING` (steep descent).
- [ ] **PASS if:** Touching down on `BIG`, `MEDIUM`, or `TINY` rafts awards the matching tier points, while touching water awards `WATER_POINTS`.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
