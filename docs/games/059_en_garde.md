# #59 En Garde!

> Status: `playable`  
> Scene: `res://minigames/059_en_garde/en_garde.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#59` |
| Title | `En Garde!` |
| Inspiration | Nidhogg · Bridge Fencing Tug-of-War |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Combat` |
| Intro Objective | `Win a clash for right of way, then advance.` |
| Controls Hint | `STICK: Move & Guard   A: Lunge   B: Throw Sword` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` single-screen stone fencing bridge.
- **Arena Geometry:** Horizontal bridge deck (`ARENA_WIDTH × ARENA_HEIGHT`) divided into `ZONE_COUNT` marked territory lines with a central midfield crest and crisp banner posts at each territory line.
- **Surface & Palette:**
  - Sky backdrop: `Paper (#FBF4E1)` with subtle arches below the bridge deck.
  - Bridge floor: `Navy (#212F3C)`-trimmed warm stone with `Mustard (#E3A73D)` / `Red (#D85036)` territory pennants.
  - Active Right-of-Way holder shows an unmistakable bold `"ADVANCE!"` chevron banner above their head and glowing `Mustard` foil!

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Run left/right at `MOVE_SPEED`; tilt up/down to shift sword guard (`HIGH` vs `LOW`) so opposing stances beat or clash cleanly.
- **Action (`A` / `confirm`):** Crisp forward fencing lunge (`LUNGE_SPEED`, `LUNGE_DURATION`, `LUNGE_COOLDOWN`) extending your foil tip to defeat an unguarded rival (or parry if guards match!).
- **Secondary (`B` / `cancel`):** Throw your sword horizontally (`THROW_SPEED`) for a dramatic long-range disarm/strike (leaves you unarmed until you respawn or reclaim a dropped sword after `SWORD_REGEN_SEC`).
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `DUELING` | Round start; or respawn ends | Move: run along bridge and shift High/Low guard · Act: `A` lunge or `B` throw sword · Affect: defeat rival to steal Right of Way · Score: while holding Right of Way, crossing each territory line scores `ZONE_POINTS` | Defeated by rival lunge or thrown sword → `RESPAWNING` | Hit by rival blade → `RESPAWNING` |
| `LUNGING` | Pressing `A` while armed and cooldown clear | Move: forward lunge burst · Act: none until lunge finishes · Affect: active blade hitbox beats rival in different guard (matching guards clash & bounce both back!) · Score: can cross territory line while lunging | Matching enemy guard triggers mutual parry knockback | `LUNGE_DURATION` expires → `DUELING` |
| `RESPAWNING` | Defeated by a rival lunge or thrown sword | Move: none · Act: none · Affect: none · Score: none | Returns with fresh sword ahead of the Right-of-Way holder after `RESPAWN_DURATION` | `RESPAWN_DURATION` expires → `DUELING` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Fencer (`DUELING` / `LUNGING`)** | Box `PLAYER_HALF_W × PLAYER_HEIGHT` | Horizontal bridge run + forward lunge | **Matching guards lunging:** crisp parry spark & mutual knockback. **Unmatched guard or unarmed rival:** defeats rival, grants winner Right of Way! | Clamped to bridge ends (at `MIN_PLAYERS`, reaching the opponent's end wins immediately!) | Crossing the next territory line while holding Right of Way awards `ZONE_POINTS` |
| **Thrown Sword** | Capsule `SWORD_LENGTH × SWORD_THICKNESS` | Flies horizontally at `THROW_SPEED` | Defeats any rival struck and claims Right of Way for thrower | Stops at bridge edge | Clashes cleanly off another thrown sword |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (no one starts with Right of Way until the first clash is won).
- **Initial Player Spawns:** At `MIN_PLAYERS`, P1 spawns left of midfield and P2 right of midfield facing each other; at larger counts, players spawn evenly spaced along the bridge facing midfield.
- **Player Respawn:** Defeated fencers respawn after `RESPAWN_DURATION` with a fresh sword and brief `SPAWN_SHIELD_SEC`, positioned to intercept the Right-of-Way holder.
- **Object / Hazard Spawns:** Territory flags sit at fixed bridge intervals; above `MIN_PLAYERS`, the active Right-of-Way holder advances toward the alternating highlighted end-banner to score territory gates continuously.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `BRIDGE_DUEL` | `MAIN_DUEL_DURATION` | Stick, `A` lunge, `B` throw | Fencers clash for Right of Way and sprint past territory lines before rivals respawn | `SUDDEN_PRESS` (or Round End on end-zone reach at `MIN_PLAYERS`) |
| `SUDDEN_PRESS` | `FINAL_PRESS_SEC` | Stick, `A` lunge, `B` throw | Shorter lunge cooldown (`FINAL_LUNGE_CD_MULT`) and double territory points (`FINAL_ZONE_POINTS`) for last-second sword-throw comebacks | Round End |

- **Escalation:** `SUDDEN_PRESS` speeds up lunges and doubles territory gates so a late sword throw at midfield can flip the round.
- **Anti-Stall Rule:** Fixed `ROUND_DURATION` ends the round cleanly and ranks by territory gates crossed (with duel wins breaking ties).

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** At `MIN_PLAYERS`, either fencer pushes Right of Way all the way past the final end-zone line (`DUEL_WIN_ZONES` territory lead); at all counts, `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Territory points scored.
- **Final Ranking (1st → Last):** Ordered via `finish_with_sort_keys([territory_points, kills])` (explicit `Individual` scoring).
- **In-Round Tiebreakers:** Duel knockouts break ties on territory points; exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `FINAL_PRESS_SEC` | `Set` | `12.0s` | Final high-tempo fencing stretch |
| `MAIN_DUEL_DURATION` | `Derived` | `ROUND_DURATION - FINAL_PRESS_SEC` | Main bridge duel (`33.0s`) |
| `BRIDGE_LENGTH` | `Set` | `1520.0 px` | Horizontal playable bridge span |
| `BRIDGE_HEIGHT` | `Set` | `660.0 px` | Sky + bridge + arch frame |
| `WALL_PAD` | `Set` | `20.0 px` | Side margin frame |
| `ARENA_WIDTH` | `Derived` | `BRIDGE_LENGTH + 2.0 * WALL_PAD` | Total width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `BRIDGE_HEIGHT + 2.0 * WALL_PAD` | Total height (`700.0 px <= 820.0 px`) |
| `ZONE_COUNT` | `Set` | `6` | Territory intervals across bridge |
| `DUEL_WIN_ZONES` | `Set` | `3` | Zones from midfield to reach end zone at 2p |
| `PLAYER_HALF_W` / `HEIGHT` | `Set` | `32.0 px` / `110.0 px` | Side-view fencer collider |
| `MOVE_SPEED` | `Set` | `340.0 px/s` | Base footwork speed |
| `ADVANCE_SPEED_MULT` | `Set` | `1.14` | Slight sprint bonus when holding Right of Way |
| `LUNGE_SPEED` | `Set` | `640.0 px/s` | Forward burst during `LUNGING` |
| `LUNGE_DURATION` | `Set` | `0.22s` | Active strike window |
| `LUNGE_COOLDOWN` | `Set` | `0.55s` | Recovery between lunges |
| `FINAL_LUNGE_CD_MULT` | `Set` | `0.75` | Snappier lunges during `SUDDEN_PRESS` |
| `FOIL_REACH` | `Set` | `96.0 px` | Horizontal blade strike reach |
| `SWORD_LENGTH` / `THICKNESS` | `Set` | `68.0 px` / `14.0 px` | Thrown sword dimensions |
| `THROW_SPEED` | `Set` | `760.0 px/s` | Thrown sword speed |
| `SWORD_REGEN_SEC` | `Set` | `2.4s` | Auto-draw fresh foil if unarmed |
| `RESPAWN_DURATION` | `Set` | `1.4s` | Time defeated fencer stays out |
| `SPAWN_SHIELD_SEC` | `Set` | `0.6s` | Brief post-respawn grace |
| `ZONE_POINTS` | `Set` | `1` | Points per territory gate crossed |
| `FINAL_ZONE_POINTS` | `Set` | `2` | Points per gate in `SUDDEN_PRESS` |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** At `MIN_PLAYERS`, plays pure duel tug-of-war toward opposite ends of the bridge; at larger headcounts up to `MAX_PLAYERS`, plays as a lively King-of-the-Bridge Right-of-Way scramble where the crown holder races toward the highlighted target gate while challengers intercept.
- **Team / Role Markers:** Free-for-all—Right-of-Way holder wears a bright `Mustard` crown & `"ADVANCE!"` banner with a drawn directional arrow showing which way to run.

---

## 11. Edge Cases

- **Simultaneous Clash:** Two fencers lunging in matching guard trigger a crisp parry knockback (`Mustard` spark); unmatched guards resolve in favor of the active lunger (or simultaneous KO on exact identical tick, leaving Right of Way contested).
- **Unarmed Clash:** An unarmed fencer can still dodge and automatically draws a spare foil after `SWORD_REGEN_SEC` so nobody gets stranded weaponless.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural bridge, foils, parry sparks + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and fence using `rng`.
- If holding Right of Way, bots sprint toward their target territory gate and lunge/throw through any blocker in their path; if challenging, bots close in on the Right-of-Way holder (or nearest rival), mix High/Low guards, lunge inside `FOIL_REACH`, and occasionally throw their sword at mid-range.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp `Navy`-outlined foils tilted High or Low so guard stance reads clearly.
- Bright `Mustard` `"PARRY!"` sparks on matched clashes, `"TOUCH!"` cutout burst + micro-shake (`fx_rng`) on hits, and `"ADVANCE!"` arrow over the Right-of-Way leader.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Defeating a rival grants Right of Way and crossing territory lines while holding Right of Way awards `ZONE_POINTS` (or `FINAL_ZONE_POINTS`).
- [ ] **PASS if:** Pressing `B` launches a thrown sword that can defeat a rival at range, and unarmed players automatically recover a foil after `SWORD_REGEN_SEC`.
- [ ] **PASS if:** At `MIN_PLAYERS`, pushing Right of Way past the opponent's end line ends the round cleanly with the pusher ranked 1st.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
