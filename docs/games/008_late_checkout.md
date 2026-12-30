# #8 Late Checkout!

> Status: `playable`  
> Scene: `res://minigames/008_late_checkout/late_checkout.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#8` |
| Title | `Late Checkout!` |
| Inspiration | Hidden in Plain Sight · Lobby Blend |
| Players | `3–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Bluff` |
| Intro Objective | `Blend in with guests, reach the exit. One freeze shot.` |
| Controls Hint | `STICK: Walk   HOLD B: Sprint   A: Freeze Shot` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed hotel lobby corridor running left-to-right from the elevator bay (`START_ZONE_WIDTH`) to the revolving checkout doors (`EXIT_ZONE_WIDTH`).
- **Arena Geometry:** Single rectangular lobby carpet (`ARENA_WIDTH × ARENA_HEIGHT`) filled with `NPC_GUEST_COUNT` strolling hotel guests who share the exact same cast silhouettes as the players (with seat tags hidden until a player is frozen or crosses the exit).
- **Surface & Palette:**
  - Lobby carpet: `Paper (#FBF4E1)` with warm `Mustard (#E3A73D)` art-deco runner stripes and `Navy (#212F3C)` border trim.
  - Left elevator wall: `Dark Teal (#3D7674)` door panels; right `"CHECKOUT"` exit mat: `Red (#D85036)` / `Mustard` checkered threshold.
  - Freeze spotlight: `Light Teal (#549798)` frost ring + `"FROZEN!"` stamp revealing the caught rival's `P#` tag.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Walk smoothly at `WALK_SPEED` (matching NPC hotel guests identically so you blend into the crowd).
- **Action (`A` / `confirm`):** Fire your **single** Freeze Shot (`FREEZE_USES_PER_ROUND`) targeting the closest other character within `FREEZE_RANGE` in your facing cone. Hitting a rival freezes them for `FREEZE_DURATION` and exposes their `P#` tag; hitting an NPC wastes the shot cleanly with `"GUEST!"`.
- **Secondary (`B` / `cancel`, held):** Sprint at `RUN_SPEED` to break away toward the exit (spawning subtle dust puffs that tip off observant rivals).
- **Secret Input:** `None` (bluffing happens visually through movement; seat tags stay hidden on the lobby floor while moving normally).

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `BLENDING` | Round start; or `FROZEN` ends | Move: walk at `WALK_SPEED` or hold `B` to sprint at `RUN_SPEED` · Act: spend single `A` Freeze Shot if unused · Affect: freeze one rival for `FREEZE_DURATION` · Score: progress % climbs toward exit; crossing `EXIT_LINE` checks out | Can be hit by a rival's `A` Freeze Shot → `FROZEN` | Hit by rival Freeze Shot → `FROZEN`; or crosses `EXIT_LINE` → `CHECKED_OUT` |
| `FROZEN` | Hit by a rival's `A` Freeze Shot | Move: none · Act: none · Affect: none · Score: pauses progress | `P#` tag revealed inside a `Light Teal` frost ring; immune to additional freeze shots while frozen | `FREEZE_DURATION` expires → `BLENDING` |
| `CHECKED_OUT` | Crosses right-hand `EXIT_LINE` | Move: none (stands proudly past exit with `P#` tag shown) · Act: none · Affect: none · Score: locks finish order at `MAX_PROGRESS_SCORE` | Immune to freeze shots | Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`BLENDING` / `FROZEN`)** | Circle `CHARACTER_RADIUS` | `WALK_SPEED` or `RUN_SPEED` (stationary while `FROZEN`) | Passes softly through other characters (crowd overlap) so nobody can body-block the exit; `A` Freeze Shot checks nearest target within `FREEZE_RANGE` | Clamped inside lobby walls (`ARENA_WIDTH × ARENA_HEIGHT`); reaching right `EXIT_LINE` enters `CHECKED_OUT` | Passes softly through NPC guests |
| **NPC Hotel Guest (`NPC_GUEST_COUNT`)** | Circle `CHARACTER_RADIUS` | Seeded right-bound stroll at `WALK_SPEED` with brief lobby pauses and gentle lane weaves | Passes softly through players; absorbs wasted `A` Freeze Shots with `"GUEST!"` puff | Wraps cleanly back to left elevator bay after exiting right so crowd density stays lively | Passes softly through other NPCs |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Players and initial NPC guests are shuffled via `rng` into mixed starting positions across the left lobby zone (`START_ZONE_WIDTH`) with seat tags hidden so nobody knows who is who from spawn order.
- **Player Respawn:** `None` (players who get frozen thaw in place after `FREEZE_DURATION`).
- **Object / Hazard Spawns:** `NPC_GUEST_COUNT` NPC guests spawn at round start using random cast silhouettes (`show_seat_tag = false`) and recycle from the left elevators whenever they cross the right exit.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `LOBBY_BLEND` | `BLEND_PHASE_DURATION` | Stick, hold `B` sprint, single `A` freeze | Players mingle with strolling NPCs heading toward the right Checkout doors, deciding when to sprint or burn their single Freeze Shot | `LAST_CALL` (or Round End if all players check out) |
| `LAST_CALL` | `LAST_CALL_SEC` | Stick, hold `B` sprint, single `A` freeze | `"LAST CALL!"` bell banner flashes at `BELL_FLASH_HZ` and NPC guests pick up speed (`LAST_CALL_NPC_MULT`), pushing remaining blenders toward the doors | Round End |

- **Escalation:** During `LAST_CALL`, the exit mat pulses and NPC crowd pace nudges upward, forcing uncommitted players to make their sprint before the bell.
- **Anti-Stall Rule:** Fixed `ROUND_DURATION` ends the round automatically (and once the first player checks out, a `POST_FIRST_CHECKOUT_SEC` countdown caps stragglers) and ranks any remaining players by distance reached toward `EXIT_LINE`.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All active players enter `CHECKED_OUT`, `POST_FIRST_CHECKOUT_SEC` expires after the first player checks out, OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Progress percentage toward the Checkout exit (up to `MAX_PROGRESS_SCORE`).
- **Final Ranking (1st → Last):** Ordered via `finish_with_sort_keys()` by `[checked_out_flag, -finish_time, x_progress]` so first out takes 1st, subsequent checkouts fill 2nd/3rd, and remaining lobby players rank by farthest horizontal progress.
- **In-Round Tiebreakers:** Exact simultaneous exit crossings or identical X progress share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `3` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `60.0s` | Maximum round length |
| `LAST_CALL_SEC` | `Set` | `15.0s` | Final bell escalation window |
| `BLEND_PHASE_DURATION` | `Derived` | `ROUND_DURATION - LAST_CALL_SEC` | Main blend phase (`45.0s`) |
| `POST_FIRST_CHECKOUT_SEC` | `Set` | `12.0s` | Countdown cap once the 1st player checks out so stragglers still battle for not-last |
| `BELL_FLASH_HZ` | `Set` | `2.0 Hz` | Last-call border pulse (`<= 3.0 Hz`) |
| `LOBBY_INNER_WIDTH` | `Set` | `1520.0 px` | Walkable lobby length |
| `LOBBY_INNER_HEIGHT` | `Set` | `720.0 px` | Walkable lobby height |
| `WALL_PAD` | `Set` | `20.0 px` | Perimeter lobby frame |
| `ARENA_WIDTH` | `Derived` | `LOBBY_INNER_WIDTH + 2.0 * WALL_PAD` | Total lobby width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `LOBBY_INNER_HEIGHT + 2.0 * WALL_PAD` | Total lobby height (`760.0 px <= 820.0 px`) |
| `START_ZONE_WIDTH` | `Set` | `240.0 px` | Left elevator spawn zone |
| `EXIT_ZONE_WIDTH` | `Set` | `140.0 px` | Right checkout exit mat width |
| `CHARACTER_RADIUS` | `Set` | `36.0 px` | Soft crowd footprint |
| `NPC_GUEST_COUNT` | `Set` | `18` | Background hotel guests matching cast shapes |
| `WALK_SPEED` | `Set` | `115.0 px/s` | Standard NPC & blending walk speed |
| `RUN_SPEED` | `Set` | `295.0 px/s` | Sprint speed while holding `B` |
| `LAST_CALL_NPC_MULT` | `Set` | `1.25` | Mild NPC speed bump during `LAST_CALL` |
| `FREEZE_USES_PER_ROUND` | `Set` | `1` | Freeze shots available per player |
| `FREEZE_RANGE` | `Set` | `175.0 px` | Maximum distance to tag a suspect with `A` |
| `FREEZE_DURATION` | `Set` | `3.0s` | Duration a frozen rival stays locked and exposed |
| `MAX_PROGRESS_SCORE` | `Set` | `100` | Progress score shown on `SeatPlate` on checkout |
| `BOT_SUSPECT_SPEED_RATIO` | `Set` | `1.35` | Speed multiple above `WALK_SPEED` that triggers bot freeze shots |
| `BOT_SPRINT_MIN_PROGRESS` / `MAX` | `Set` | `0.48` / `0.82` | Lobby progress band where cautious bots break into a sprint |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. `NPC_GUEST_COUNT` stays constant so the lobby always feels bustling from `MIN_PLAYERS` up to `MAX_PLAYERS`.
- **Team / Role Markers:** Free-for-all—tags stay hidden on the lobby floor while blending, then snap cleanly visible (`P1`–`P8`) when frozen or checked out; every character uses full arena scale per [_SHARED_RULES.md](_SHARED_RULES.md).

---

## 11. Edge Cases

- **Simultaneous Freeze Shots:** Both shots resolve on the same physics tick before state locking, so two rivals facing each other can freeze each other simultaneously.
- **Empty Freeze Shot:** Pressing `A` with nobody inside `FREEZE_RANGE` still spends the shot (showing `"MISS!"` puff) so players cannot spam `A` as a free radar.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** `None` (disconnected seats remain stationary in the lobby and finish last on X-progress).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural hotel lobby + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and choose movement/freeze behavior via `rng`.
- Each bot draws a personal breakaway threshold in `BOT_SPRINT_MIN_PROGRESS..BOT_SPRINT_MAX_PROGRESS` and a subtle lane-drift rhythm mimicking NPCs, blending at `WALK_SPEED` early before holding `B` to sprint when nearing their breakaway point (or during `LAST_CALL` / after someone checks out).
- If an unused Freeze Shot is available and any other character within `FREEZE_RANGE` moves faster than `WALK_SPEED * BOT_SUSPECT_SPEED_RATIO`, the bot fires its freeze shot.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Subtle `Paper` dust puffs behind anyone sprinting with `B`.
- Bright `Light Teal` frost ring + `"FROZEN!"` stamp + exposed `P#` badge when a rival is caught; muted `"GUEST!"` or `"MISS!"` puff on a wasted freeze shot.
- Celebratory `"CHECKED OUT!"` stamp + `1st` / `2nd` / `3rd` ribbon beside the revolving exit doors.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every player and NPC uses `CharacterRig` with `show_seat_tag = false` while `BLENDING`, and tags appear when `FROZEN` or `CHECKED_OUT`.
- [ ] **PASS if:** Each seat can fire `A` Freeze Shot at most `FREEZE_USES_PER_ROUND` times; hitting a rival freezes them for `FREEZE_DURATION`, while hitting an NPC or empty air consumes the shot without freezing any rival.
- [ ] **PASS if:** Holding `B` increases movement speed from `WALK_SPEED` to `RUN_SPEED` cleanly.
- [ ] **PASS if:** First player to cross `EXIT_LINE` ranks 1st, subsequent checkouts rank in order, and remaining players rank by X progress via `finish_with_sort_keys()`.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical rankings.
