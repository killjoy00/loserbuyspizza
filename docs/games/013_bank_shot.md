# #13 Bank Shot!

> Status: `playable`  
> Scene: `res://minigames/013_bank_shot/bank_shot.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#13` |
| Title | `Bank Shot!` |
| Inspiration | ClusterPuck · Hockey Arena |
| Players | `2, 4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Sports` |
| Intro Objective | `Score the puck. Bank off the lit rail for double.` |
| Controls Hint | `STICK: Skate   A: Shoot / Dash` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed full-rink view.
- **Arena Geometry:** Single rectangular skating rink (`ARENA_WIDTH × ARENA_HEIGHT`) with left and right recessed goal creases (`GOAL_HEIGHT` tall, `GOAL_DEPTH` deep) and four selectable side-rail bonus strips along the top and bottom boards (one lit at a time).
- **Surface & Palette:**
  - Rink Floor: `Paper (#FBF4E1)` ice with subtle center line, faceoff circle, and `Navy (#212F3C)` outer boards.
  - Goals: left Red crease (`Red (#D85036)`) defended by Red Team, right Teal crease (`Dark Teal (#3D7674)`) defended by Teal Team.
  - Lit Bonus Rail: bright `Mustard (#E3A73D)` strip pulsing gently at `BONUS_RAIL_PULSE_HZ` along the active top or bottom rail quadrant.
  - Oversized Puck: crisp `Navy` disc with `Paper` center dot, rimmed in `Mustard` while bank-charged.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Skate smoothly with low-friction momentum (`SKATE_SPEED`) and steer shot aim while carrying the puck.
- **Action (`A` / `confirm`):** While carrying the puck, fire a fast shot (`SHOT_SPEED`) along your facing direction. Without the puck, trigger a quick check dash (`DASH_IMPULSE`) on cooldown (`DASH_COOLDOWN`) to intercept or steal the puck.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `SKATING` | Round start; goal reset; or stun ends | Move: skate at `SKATE_SPEED` · Act: dash with `A` or pick up loose puck · Affect: steal from carrier on dash/body check · Score: deflect or shoot puck into enemy goal | Can be bumped back by a dashing rival; picks up loose puck on contact | Touches loose puck → `CARRYING`; hit by dashing rival → `STUNNED` |
| `CARRYING` | Picks up loose puck or steals it | Move: skate at `SKATE_SPEED * CARRY_SPEED_MULT` · Act: press `A` to shoot at `SHOT_SPEED` · Affect: shield puck with body · Score: shoot into rival goal | A dashing rival within `STEAL_RADIUS` knocks the puck loose and triggers `STUNNED` | Fires shot → `SKATING`; stolen → `STUNNED` |
| `STUNNED` | Checked while carrying or hit by enemy dash | Move: slide decay only · Act: none · Affect: none · Score: none | Brief knockback slide with immunity to repeat stuns | `STUN_DURATION` expires → `SKATING` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player** | Circle `PLAYER_RADIUS` | Low-friction skating (`TopdownMover`) | Soft separation; dashing rival steals puck from carrier and stuns them | Clamped inside rink boards | Picks up loose puck when `pickup_cd` is zero |
| **Oversized Puck** | Circle `PUCK_RADIUS` | Slides at velocity with gentle ice drag (`PUCK_DRAG`), or follows carrier nose | Uncarried puck attaches to touching player unless pickup cooldown is active | Elastic bounce (`WALL_BOUNCE`); hitting the active lit bonus rail arms bank-shot charge (`BANK_BONUS_POINTS`) | Entering left/right goal opening awards `GOAL_POINTS` (or `BANK_GOAL_POINTS` if bank-charged) to the attacking team |
| **Bonus Rail Strip** | Segment `BONUS_RAIL_WIDTH` along top or bottom wall | Static until a goal rotates it to a new quadrant | None | Fixed to rink board | Charges a loose bouncing puck for double goal points |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating teams via `seat_teams` (`Team Zero` Red on left attacking right; `Team One` Teal on right attacking left).
- **Initial Player Spawns:** Symmetric team formation on each team's defensive half.
- **Player Respawn:** `None` (players reset to kickoff formation after each goal during `GOAL_RESET_SEC`).
- **Object / Hazard Spawns:** Puck spawns at center faceoff dot on start and after each goal; initial active Bonus Rail quadrant is seeded via `rng`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `PLAYING` | `MAIN_PLAY_DURATION` | Stick + `A` | Teams battle for the puck, line up bank shots off the lit rail, and score in the rival goal | `FINAL_BUZZER` |
| `FINAL_BUZZER` | `FINAL_BUZZER_SEC` | Stick + `A` | Puck drag tightens for faster breakaways and a `FINAL BURST!` callout highlights the closing stretch | Round End |

- **Escalation:** `FINAL_BUZZER` slightly boosts shot velocity (`FINAL_SHOT_MULT`) so trailing teams can stage rapid comeback bank shots.
- **Anti-Stall Rule:** A carrier who holds the puck too long is easily converged on by dashing defenders, and a loose puck never stops completely near a corner wall due to elastic bounce.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team goal total synced to each teammate's seat plate.
- **Final Ranking (1st → Last):** Team totals passed explicitly to `finish_with_team_totals(_team_scores)` (`Fixed Teams` scoring).
- **In-Round Tiebreakers:** Equal team totals tie cleanly.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported even headcounts (`2, 4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `60.0s` | Total round length |
| `FINAL_BUZZER_SEC` | `Set` | `15.0s` | Closing high-tempo window |
| `MAIN_PLAY_DURATION` | `Derived` | `ROUND_DURATION - FINAL_BUZZER_SEC` | Main play phase (`45.0s`) |
| `RINK_INNER_WIDTH` | `Set` | `1520.0 px` | Playable rink floor width |
| `RINK_INNER_HEIGHT` | `Set` | `720.0 px` | Playable rink floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer board frame width |
| `ARENA_WIDTH` | `Derived` | `RINK_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `RINK_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `GOAL_HEIGHT` | `Set` | `230.0 px` | Goal mouth opening height |
| `GOAL_DEPTH` | `Set` | `38.0 px` | Recessed crease depth |
| `BONUS_RAIL_WIDTH` | `Set` | `460.0 px` | Width of the lit double-point rail strip |
| `BONUS_RAIL_PULSE_HZ` | `Set` | `2.0 Hz` | Lit rail glow pulse (`<= 3.0 Hz`) |
| `PLAYER_RADIUS` | `Set` | `36.0 px` | Skater collision radius |
| `PUCK_RADIUS` | `Set` | `24.0 px` | Oversized puck radius |
| `SKATE_SPEED` | `Set` | `390.0 px/s` | Base skating top speed |
| `CARRY_SPEED_MULT` | `Set` | `0.86` | Speed multiplier while carrying puck |
| `DASH_IMPULSE` | `Set` | `460.0 px/s` | Dash check impulse on `A` |
| `DASH_COOLDOWN` | `Set` | `0.95s` | Cooldown between dashes |
| `STEAL_RADIUS` | `Set` | `84.0 px` | Distance within which a dash check steals the puck |
| `STUN_DURATION` | `Set` | `0.65s` | Knockback stun duration after being checked |
| `SHOT_SPEED` | `Set` | `880.0 px/s` | Puck launch velocity on shot |
| `FINAL_SHOT_MULT` | `Set` | `1.15` | Extra shot velocity during `FINAL_BUZZER` |
| `PUCK_DRAG` | `Set` | `0.42` | Exponential ice friction coefficient |
| `WALL_BOUNCE` | `Set` | `0.92` | Restitution on rink boards |
| `GOAL_POINTS` | `Set` | `1` | Standard goal value |
| `BANK_GOAL_POINTS` | `Set` | `2` | Goal value after bouncing off the lit bonus rail |
| `GOAL_RESET_SEC` | `Set` | `1.1s` | Celebration freeze before center faceoff |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales cleanly across even headcounts (`MIN_PLAYERS` to `MAX_PLAYERS`) with kickoff spacing adapting to team size.
- **Team / Role Markers:** Crisp team color rings under skaters (`Red` vs `Dark Teal`), plus diamond/circle shape markers when `SessionManager.pattern_markers` is enabled, preserving character inks and `P1`–`P8` tags.

---

## 11. Edge Cases

- **Simultaneous Steal & Shot:** Shot input executes before passive pickup so a carrier tapping `A` releases cleanly without immediately re-grabbing (`pickup_cd`).
- **Own-Goal Bank:** Bank-charge resets whenever a team steals or picks up the puck, and goals credit whichever side's goal was entered.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (no goals awarded after timer hits zero).
- **Asymmetric Disconnect Override:** `None`; if a carrier leaves via `_on_seat_leaving()`, the puck drops cleanly at their last position.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural flat rink, rails, and puck + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- When carrying the puck, bots skate toward the rival goal and fire through `bot_play()` once aligned, occasionally banking off the lit bonus rail when open.
- When the puck is loose, the nearest teammate chases it while others cover midfield; when a rival carries it, bots skate to intercept and dash-steal via `bot_play()`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Puck glows with a `Mustard` halo and spark trail once bank-charged off the lit rail.
- Goal horn burst ring, screen shake, `"BANK SHOT!"` / `"GOAL!"` callout, and brief kickoff reset.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** A puck bouncing off the lit bonus rail before entering the enemy goal awards `BANK_GOAL_POINTS` and rotates the lit rail.
- [ ] **PASS if:** Short-handed team rounds award match points to the team with higher `_team_scores` via `finish_with_team_totals()`.
