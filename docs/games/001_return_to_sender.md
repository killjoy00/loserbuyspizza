# #1 Return to Sender!

> Status: `playable`  
> Scene: `res://minigames/001_return_to_sender/return_to_sender.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#1` |
| Title | `Return to Sender!` |
| Inspiration | Boomerang Fu · Magnetic Disc Recall |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Combat` |
| Intro Objective | `Throw your disc, reposition, then reel it back to score.` |
| Controls Hint | `STICK: Move & Aim   A: Throw / Recall Disc` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed full-arena courtyard.
- **Arena Geometry:** Single rectangular arena (`ARENA_WIDTH × ARENA_HEIGHT`) with two small low bumper posts near midfield that deflect outward discs cleanly.
- **Surface & Palette:**
  - Floor: `Paper (#FBF4E1)` with subtle concentric target rings and `Navy (#212F3C)` outer frame.
  - Magnetic Discs: character-colored rings with `Navy` contours; outward flight shows a calm thin ring, **Recall Telegraph** draws a crisp dashed laser line from disc to owner for `RECALL_TELEGRAPH_SEC`, and **Returning Flight** glows `Mustard (#E3A73D)` / `Red (#D85036)` with a bold streak!

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Move at `PLAYER_SPEED` and aim your throw direction.
- **Action (`A` / `confirm`):**
  - While holding your disc (`HELD`): throws the disc outward at `THROW_SPEED` (harmless on the way out!).
  - While your disc is out (`OUTWARD` or `PLANTED`): begins `RECALL_TELEGRAPH` (`RECALL_TELEGRAPH_SEC` dashed line warning) and then snaps the disc back toward your current position at `RETURN_SPEED`!
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start; or `RESPAWNING` ends | Move: steer freely at `PLAYER_SPEED` to bend your recall angle · Act: throw or recall your disc with `A` · Affect: your `RETURNING` disc knocks out any rival it crosses · Score: `+KO_POINTS` per rival knocked out by your returning disc | Hit by a rival's `RETURNING` disc (when spawn shield is clear) → `RESPAWNING` | Hit by rival `RETURNING` disc → `RESPAWNING` |
| `RESPAWNING` | Knocked out by a rival's `RETURNING` disc | Move: none · Act: none (own disc returns harmlessly to owner) · Affect: none · Score: none | Hidden briefly before re-entering at a safe arena edge with `SHIELD_DURATION` | `RESPAWN_DURATION` expires → `ACTIVE` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE`)** | Circle `PLAYER_RADIUS` | Stick movement (`PLAYER_SPEED`) | Soft separation | Clamped inside arena bounds | Catches own `RETURNING` disc (or `PLANTED` disc on touch); knocked out by rival `RETURNING` disc |
| **Magnetic Disc** | Circle `DISC_RADIUS` | `OUTWARD` (`THROW_SPEED` decelerating to `PLANTED`), then `TELEGRAPH` (`RECALL_TELEGRAPH_SEC`), then `RETURNING` (`RETURN_SPEED` homing to owner) | **`OUTWARD`/`PLANTED`/`TELEGRAPH`:** zero damage to rivals; owner touching `PLANTED` picks it up. **`RETURNING`:** knocks out any rival touched (awards `KO_POINTS`), snaps back into owner's hand on contact! | **`OUTWARD`:** bounces softly and plants. **`RETURNING`:** passes freely straight back to owner. | **`OUTWARD`:** bounces off midfield posts. |
| **Midfield Post** | Circle `POST_RADIUS` | Static | Blocks players cleanly | Static | Deflects `OUTWARD` discs; `RETURNING` discs slice right past |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced around a center ring (`SPAWN_RING_RADIUS`), each holding their own disc with brief `SHIELD_DURATION`.
- **Player Respawn:** Knocked-out players return after `RESPAWN_DURATION` at the arena perimeter point farthest from active threats with `SHIELD_DURATION` protection.
- **Object / Hazard Spawns:** One magnetic disc per active seat; auto-recalls cleanly if `PLANTED` longer than `AUTO_RECALL_SEC` so no disc is ever abandoned.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `CLASH` | `CLASH_PHASE_DURATION` | Stick + `A` throw/recall | Players throw discs past rivals, strafe to line up lethal return paths, and dodge rival recall lines | `OVERDRIVE` |
| `OVERDRIVE` | `OVERDRIVE_SEC` | Stick + `A` throw/recall | Discs fly faster (`OVERDRIVE_SPEED_MULT`) and returning knockouts award `OVERDRIVE_KO_POINTS` | Round End |

- **Escalation:** `OVERDRIVE` speeds up throws/recalls and doubles KO points so late comebacks stay alive to the buzzer.
- **Anti-Stall Rule:** `AUTO_RECALL_SEC` prevents abandoned discs, and short `RESPAWN_DURATION` keeps constant multi-disc action on screen.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** `Score` (knockout points from returning discs).
- **Final Ranking (1st → Last):** Descending by individual knockout score via `finish_with_current_scores()` (`Individual` scoring).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `60.0s` | Total round length |
| `OVERDRIVE_SEC` | `Set` | `15.0s` | Final double-point overdrive window |
| `CLASH_PHASE_DURATION` | `Derived` | `ROUND_DURATION - OVERDRIVE_SEC` | Main clash phase (`45.0s`) |
| `ARENA_INNER_WIDTH` | `Set` | `1520.0 px` | Courtyard floor width |
| `ARENA_INNER_HEIGHT` | `Set` | `720.0 px` | Courtyard floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Perimeter wall border |
| `ARENA_WIDTH` | `Derived` | `ARENA_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ARENA_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `SPAWN_RING_RADIUS` | `Set` | `250.0 px` | Starting ring radius |
| `POST_RADIUS` | `Set` | `36.0 px` | Two midfield deflector posts |
| `PLAYER_RADIUS` | `Set` | `38.0 px` | Player collision circle |
| `PLAYER_SPEED` | `Set` | `365.0 px/s` | Base movement speed |
| `DISC_RADIUS` | `Set` | `24.0 px` | Magnetic disc hit radius |
| `THROW_SPEED` | `Set` | `820.0 px/s` | Outward disc launch speed |
| `THROW_DRAG` | `Set` | `2.8` | Outward deceleration to `PLANTED` |
| `RECALL_TELEGRAPH_SEC` | `Set` | `0.28s` | Visible dashed recall line beat before snap-back |
| `RETURN_SPEED` | `Set` | `980.0 px/s` | High-speed lethal return flight |
| `OVERDRIVE_SPEED_MULT` | `Set` | `1.18` | Speed boost in `OVERDRIVE` |
| `AUTO_RECALL_SEC` | `Set` | `5.5s` | Automatic recall if left planted |
| `RESPAWN_DURATION` | `Set` | `1.4s` | Respawn delay after knockout |
| `SHIELD_DURATION` | `Set` | `1.2s` | Post-respawn invulnerability |
| `KO_POINTS` | `Set` | `1` | Points per return-trip knockout |
| `OVERDRIVE_KO_POINTS` | `Set` | `2` | Points per knockout in `OVERDRIVE` |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. Showing the dashed recall line for `RECALL_TELEGRAPH_SEC` before snap-back keeps full-room arenas readable.
- **Team / Role Markers:** Free-for-all—every disc and recall telegraph line matches its owner's cast color and `P#` tag.

---

## 11. Edge Cases

- **Outward Hit:** An `OUTWARD` or `PLANTED` disc touching a rival deals zero damage—only `RETURNING` discs score.
- **Owner Knocked Out Mid-Return:** If an owner gets knocked out while their disc is `TELEGRAPH` or `RETURNING`, their disc immediately neutralizes and returns to `HELD` for their respawn.
- **Simultaneous Multi-KO:** One `RETURNING` disc slicing through two rivals on the same return trip awards points for each rival hit.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural courtyard, discs, recall lines + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and aim/reposition via `rng`.
- When holding a disc, a bot throws past a rival's flank so the disc plants behind them; while the disc is planted, the bot strafes to pull a rival onto the disc-to-bot line, then presses `A` to recall! Bots also sidestep perpendicular to any rival's active recall telegraph line.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp character-colored dashed recall telegraph line during `RECALL_TELEGRAPH_SEC`, flipping into a glowing `Mustard` streak on `RETURNING`.
- Impact starburst + micro-shake (`fx_rng`) + rising `"+KO_POINTS"` / `"+OVERDRIVE_KO_POINTS"` callout on return-trip knockouts.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** An `OUTWARD` or `PLANTED` disc deals zero damage when touching rivals.
- [ ] **PASS if:** Pressing `A` while the disc is out triggers `RECALL_TELEGRAPH_SEC` telegraph followed by `RETURNING`, and hitting a rival during `RETURNING` scores `KO_POINTS` (or `OVERDRIVE_KO_POINTS`).
- [ ] **PASS if:** Knocked-out players respawn cleanly at the edge with `SHIELD_DURATION` and never lose their disc.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
