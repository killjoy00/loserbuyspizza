# #102 Pull Your Weight!

> Status: `playable`  
> Scene: `res://minigames/102_pull_your_weight/pull_your_weight.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#102` |
| Title | `Pull Your Weight!` |
| Inspiration | Tug-of-War · Rhythm |
| Players | `2, 4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Rhythm` |
| Intro Objective | `Pull the rope in time with the speeding beat bar.` |
| Controls Hint | `A: Pull on the Beat` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` tug-of-war chalk pit (`ARENA_WIDTH × ARENA_HEIGHT`).
- **Arena Geometry:** Single full-screen arena (`PIT_INNER_WIDTH × PIT_INNER_HEIGHT`) with Red Team lined up on the left gripping a horizontal braided rope, Teal Team lined up on the right, a central **Chalk Pit** flanked by left/right win lines (`WIN_PULL_DIST` from center), and a huge **Shared Beat Bar** (`BEAT_BAR_WIDTH × BEAT_BAR_HEIGHT`) centered directly above the rope knot so the entire couch reads the same cadence together.
- **Surface & Palette:**
  - Ground & Pit: `Paper (#FBF4E1)` stadium deck with `Red (#D85036)` left victory chalk line, `Dark Teal (#3D7674)` right victory chalk line, and `Navy (#212F3C)` pit hatchings.
  - Rope & Knot: thick `Mustard (#E3A73D)` braided rope outlined in `Navy` with a prominent `Red`/`Paper` center ribbon knot.
  - Shared Beat Bar: high-contrast `Navy` track with bright `Mustard` beat pips gliding smoothly inward from both ends into a central `Paper`/`Dark Teal` strike ring (beat cadence strictly below `MAX_BEAT_HZ`, `<= 3.0 Hz`).

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** `None` (pure single-button couch rhythm focus!).
- **Action (`A` / `confirm`):** Press in time as beat pips hit the center strike ring!
  - Within `PERFECT_WINDOW_SEC`: strong pull (`PERFECT_PULL`) + `"PERFECT!"` spark.
  - Within `GOOD_WINDOW_SEC`: steady pull (`GOOD_PULL`).
  - Outside window (off-beat mash): grip slips (`SLIP_PENALTY` toward rivals) + brief `SLIP_STAGGER_SEC` lockout!
  - Teammates hitting the same beat together earn an extra `SYNC_SURGE_MULT` team surge!
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `GRIPPING` | Round start; or slip recovery ends | Move: shifts cleanly along the rope as the knot moves · Act: press `A` on the beat to pull the rope · Affect: sync with teammates for `SYNC_SURGE_MULT` surges · Score: pull the knot past your team's chalk line for `PULL_WIN_POINTS` | Off-beat press triggers `SLIPPED` | Off-beat `A` press → `SLIPPED` |
| `SLIPPED` | Presses `A` outside `GOOD_WINDOW_SEC` | Move: shifts with rope · Act: none while regaining grip · Affect: briefly concedes `SLIP_PENALTY` slack · Score: none | Brief `"SLIP!"` callout and recoil squash | `SLIP_STAGGER_SEC` expires → `GRIPPING` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Rope & Center Knot** | Horizontal rope spanning arena; knot displaced `[-WIN_PULL_DIST, +WIN_PULL_DIST]` | Smooth spring motion driven by team beat impulses (normalized by active team size so short-handed teams stay competitive!) | Carries all gripping players laterally along the deck | Reaching `-WIN_PULL_DIST` scores `PULL_WIN_POINTS` for Red Team; `+WIN_PULL_DIST` scores for Teal Team and resets knot after `RESET_HOLD_SEC` | None |
| **Shared Beat Bar** | Centered bar `BEAT_BAR_WIDTH × BEAT_BAR_HEIGHT` above the knot | Spawns paired visual beat pips gliding inward at smoothly accelerating beat frequency (`BASE_BEAT_HZ` → `MAX_BEAT_HZ`) | Evaluates every player's `A` press against the active beat phase | Centered horizontally above arena | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating teams via `seat_teams` (`Team Zero` Red pulling left; `Team One` Teal pulling right).
- **Initial Player Spawns:** Evenly spaced along left and right sides of the rope facing the center knot.
- **Player Respawn:** `None` (all players stay gripping the rope; knot resets to center after each pull win).
- **Object / Hazard Spawns:** Beat generator starts at `BASE_BEAT_HZ` and accelerates smoothly across `ROUND_DURATION` up to `MAX_BEAT_HZ` (`<= 3.0 Hz`).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `TUG_ACTIVE` | `ROUND_DURATION` | `A` on the beat | Teams strike the shared visual beat bar to pull the rope knot across their chalk line for `PULL_WIN_POINTS` per pull | `RESET_HOLD` on line cross, or Round End |
| `RESET_HOLD` | `RESET_HOLD_SEC` | None | Scoring team celebrates with `"RED PULL!"` / `"TEAL PULL!"` banner before rope snaps back to center for the next pull | `TUG_ACTIVE` |

- **Escalation:** Beat cadence ramps steadily from `BASE_BEAT_HZ` up to `MAX_BEAT_HZ` across the round, turning the final stretch into a high-energy crowd chant!
- **Anti-Stall Rule:** If teams are tied on chalk-line pulls when time expires, the side currently ahead on the rope earns a tiebreaker nudge inside `_team_scores` only if displaced beyond `TIEBREAK_MARGIN_PX`, preventing stalled zero-zero rounds when one team dominated the rope.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team pull wins (`_team_scores`) synced to each teammate's seat plate.
- **Final Ranking (1st → Last):** Team totals passed explicitly to `finish_with_team_totals(_team_scores)` (`Fixed Teams` scoring).
- **In-Round Tiebreakers:** Rope displacement beyond `TIEBREAK_MARGIN_PX` awards one clutch tiebreak pull at buzzer if pull wins are tied; dead-center ties share the draw.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported even headcounts (`2, 4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `45.0s` | Total tug-of-war round length |
| `RESET_HOLD_SEC` | `Set` | `1.1s` | Celebration hold after pulling across chalk line |
| `PIT_INNER_WIDTH` | `Set` | `1520.0 px` | Arena deck width |
| `PIT_INNER_HEIGHT` | `Set` | `720.0 px` | Arena deck height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer border trim |
| `ARENA_WIDTH` | `Derived` | `PIT_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `PIT_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `BEAT_BAR_WIDTH` / `BEAT_BAR_HEIGHT` | `Set` | `680.0 px` / `68.0 px` | Shared visual rhythm bar dimensions |
| `WIN_PULL_DIST` | `Set` | `240.0 px` | Knot distance from center needed to score a pull |
| `TIEBREAK_MARGIN_PX` | `Set` | `36.0 px` | Minimum rope lead needed to break a pull-win tie at buzzer |
| `BASE_BEAT_HZ` | `Set` | `1.35 Hz` | Starting beat cadence (`<= 3.0 Hz`) |
| `MAX_BEAT_HZ` | `Set` | `2.25 Hz` | Peak closing beat cadence (`<= 3.0 Hz`) |
| `PERFECT_WINDOW_SEC` | `Set` | `0.11s` | Timing tolerance for a Perfect pull |
| `GOOD_WINDOW_SEC` | `Set` | `0.22s` | Timing tolerance for a Good pull |
| `PERFECT_PULL` | `Set` | `58.0 px` | Base knot pull impulse per team on a Perfect beat |
| `GOOD_PULL` | `Set` | `34.0 px` | Base knot pull impulse per team on a Good beat |
| `SYNC_SURGE_MULT` | `Set` | `1.35` | Multiplier when multiple teammates hit the same beat together |
| `SLIP_PENALTY` | `Set` | `22.0 px` | Backward rope slip on an off-beat mash |
| `SLIP_STAGGER_SEC` | `Set` | `0.55s` | Brief lockout after slipping |
| `PULL_WIN_POINTS` | `Set` | `1` | Team score per chalk-line pull win |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales seamlessly across even headcounts (`MIN_PLAYERS` to `MAX_PLAYERS`); pull impulses normalize cleanly by active team member count so two-player duels, eight-player crowds, and short-handed teams after a leave all stay perfectly balanced!
- **Team / Role Markers:** Red Team grips left side, Teal Team grips right side, with per-team beat feedback flashes and optional diamond/circle markers when `SessionManager.pattern_markers` is enabled.

---

## 11. Edge Cases

- **Double-Pressing Same Beat:** Each seat can score at most one pull per beat index; a second press during the same beat counts as an off-beat slip so mashing `A` cannot cheat the rhythm!
- **Player Leaves Mid-Pull:** Team impulse normalization immediately recalculates from remaining teammates so a short-handed side keeps full rope strength.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural side-view rope, chalk lines, and shared visual beat bar + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots aim for the exact beat strike center and send their `A` tap through `bot_play()`, letting `bot_play()` reaction delay and miss rate naturally separate easy, normal, and hard rhythm timing.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Expanding strike ring on the shared Beat Bar every beat, `"PERFECT!"`, `"TEAM SURGE!"`, and `"SLIP!"` callouts, rope dust bursts, and full-team tug lean squash/stretch.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Pressing `A` within `PERFECT_WINDOW_SEC` pulls the knot toward your team's chalk line, whereas off-beat mashing slips backward and triggers `SLIPPED`.
- [ ] **PASS if:** Short-handed teams retain fair pull balance and rank teams accurately via `finish_with_team_totals(_team_scores)`.
