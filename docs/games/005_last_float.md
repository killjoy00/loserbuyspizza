# #5 Last Float!

> Status: `playable`  
> Scene: `res://minigames/005_last_float/last_float.tscn`  
> Script: `res://minigames/005_last_float/last_float.gd`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#5` |
| Title | `Last Float!` |
| Inspiration | Fuzion Frenzy · Sumo |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Survival` |
| Intro Objective | `Bump rivals overboard. Fallen players steer revenge waves.` |
| Controls Hint | `STICK: Roll & Aim Wave   A: Bump Lunge / Fire Wave` |

---

## 2. View & Arena

- **Camera / View:** `Isometric` (fixed squashed overhead view using `Y_SQUASH`).
- **Arena Geometry:** Single shrinking circular deck centered in the playable rect (vertical offset `CENTER_OFFSET_Y`) with an isometric deck wall (`RIM_HEIGHT`) and decorative inner ring (`INNER_RING_RATIO`).
- **Surface & Palette:**
  - Water: `Water (#5A9EB1)` with drifting horizontal `Paper` foam dashes.
  - Deck top: `Paper (#FBF4E1)` with `Mustard (#E3A73D)` outer hazard stripe, switching to `Red (#D85036)` during `FINAL_STRETCH`.
  - Deck wall: `Dark Teal (#3D7674)` normally, flashing `Red (#D85036)` at `WARNING_FLASH_HZ` during `FINAL_STRETCH`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - In `ON_PLATFORM`: momentum-based rolling movement (`ROLL_ACCEL`, `ROLL_MAX_SPEED`, `ROLL_DRAG`). Stick alone plays the full round.
  - In `WAVE_AIM`: steers around the outer water perimeter at `WAVE_ORBIT_TURN_SPEED` to aim the inward wave.
- **Action (`A`):**
  - In `ON_PLATFORM`: optional bump lunge (`DASH_IMPULSE`, cooldown `DASH_COOLDOWN`).
  - In `WAVE_AIM`: launches the revenge wave early (auto-launches when `WAVE_AIM_DURATION` expires).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ON_PLATFORM` | Round start; or `SPLASH_IN` ends | Move: roll across deck with stick · Act: trigger `A` bump lunge off cooldown · Affect: collide and knock back rivals · Score: gain `RING_OUT_POINTS` when a bumped rival falls off | Collide with players and waves; take knockback and record `last_bumped_by` (unless `shield` active); fall overboard past `current_radius + RING_OUT_MARGIN` | Distance from center `> current_radius + RING_OUT_MARGIN` → `FALLING` |
| `FALLING` | Crossed platform edge from `ON_PLATFORM` | Move: none (coasts outward at `FALL_VEL_SCALE`) · Act: none · Affect: none · Score: none | Awards `RING_OUT_POINTS` to `last_bumped_by` if bump age `<= BUMP_CREDIT_WINDOW`; immune to further hits | `FALL_DURATION` expires → `WAVE_AIM` |
| `WAVE_AIM` | `FALLING` ends | Move: orbit outer water ring (`current_radius + WAVE_ORBIT_OFFSET`) · Act: press `A` to fire wave early · Affect: none until launch · Score: none | Immune to collisions, waves, and ring-outs | Press `A` or `WAVE_AIM_DURATION` expires → spawns Revenge Wave and enters `WAVE_SURGE` |
| `WAVE_SURGE` | Wave launched from `WAVE_AIM` | Move: none (rig hidden) · Act: none · Affect: spawned Revenge Wave shoves rivals across deck · Score: gain `RING_OUT_POINTS` for any rival knocked off by their wave | Immune to collisions and hazards | `WAVE_WAIT_SEC` expires → `SPLASH_IN` |
| `SPLASH_IN` | `WAVE_SURGE` wait ends | Move: none (arcs `SPLASH_ARC_HEIGHT` to landing spot) · Act: none · Affect: none · Score: none | Immune to collisions while airborne | `SPLASH_IN_DURATION` expires → `ON_PLATFORM` with zero velocity, cleared `last_bumped_by`, and `SPAWN_SHIELD_DURATION` shield |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ON_PLATFORM`)** | Circle `PLAYER_COLLISION_RADIUS` (deck space) | Momentum roll (`ROLL_ACCEL`, `ROLL_MAX_SPEED`, `ROLL_DRAG`) + optional `DASH_IMPULSE` | Elastic separation (`COLLISION_SEPARATION_FACTOR` each) + knockback (`BASE_BUMP_IMPULSE` / `REL_SPEED_BUMP_MULT`, clamped `SPEED_RATIO_MIN..SPEED_RATIO_MAX`). Shielded targets ignore knockback. Sets `last_bumped_by` on unshielded victim. | Crossing `current_radius + RING_OUT_MARGIN` enters `FALLING`. | Hit by non-owner **Revenge Wave** (unshielded) → adds `WAVE_PUSH_IMPULSE` along wave dir and sets `last_bumped_by = wave.owner`. |
| **Floating Platform** | Shrinking circle `start_radius` → `MIN_RADIUS` | Static center; radius contracts on `SHRINK_CURVE_EXP` over `ROUND_DURATION` | Walkable while `dist <= current_radius + RING_OUT_MARGIN`. | Static inside playable rect. | Revenge Waves sweep over deck unimpeded. |
| **Revenge Wave** | Sweeping front (`WAVE_HALF_WIDTH` half-width, `WAVE_DEPTH_HALF` depth) | Straight inward line from `current_radius + WAVE_LAUNCH_OFFSET` at `WAVE_SPEED` | Shoves any unshielded `ON_PLATFORM` player (excluding owner; once per seat per wave) by `WAVE_PUSH_IMPULSE` and credits owner in `last_bumped_by`. | Expires after `WAVE_SURGE_DURATION`. | Passes through other Revenge Waves without cancelling. |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced ring at `SPAWN_RING_RATIO * start_radius` starting from top (`-PI / 2`), zero velocity, no shield, all seats in `ON_PLATFORM`.
- **Player Respawn:** After `WAVE_SURGE`, player arcs from launch perimeter to an interior spot at opposite angle `± LAND_ANGLE_JITTER` and radius `LAND_RADIUS_MIN..LAND_RADIUS_MAX * current_radius`, landing with `SPAWN_SHIELD_DURATION` knockback immunity.
- **Object / Hazard Spawns:** Revenge Waves spawn exclusively from players exiting `WAVE_AIM` (no ambient random hazards).

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `ACTIVE` | `ACTIVE_PHASE_DURATION` | Full stick + `A` per player state | Platform shrinks steadily; players roll, bump, fall, steer revenge waves, and score ring-outs | `FINAL_STRETCH` |
| `FINAL_STRETCH` | `FINAL_ESCALATION_SEC` | Full stick + `A` per player state | Platform reaches tightest radius (`MIN_RADIUS`); outer rim turns `Red` and deck wall flashes at `WARNING_FLASH_HZ` | Round End |

- **Escalation:** Platform radius contracts continuously on `SHRINK_CURVE_EXP` into `FINAL_STRETCH`, compressing everyone onto a tight deck where every bump or wave threatens a ring-out.
- **Anti-Stall Rule:** Shrinking deck forces contact; fallen players aiming waves through center punish passive center-campers.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` reaches zero.
- **Bottom `SeatPlate` Metric:** `Score` (cumulative ring-outs).
- **Final Ranking (1st → Last):** Descending by ring-out score.
- **In-Round Tiebreakers:** Equal scores share rank (converted via `RoundResult` using explicit `Individual` scoring).

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `45.0s` | Total round length |
| `FINAL_ESCALATION_SEC` | `Set` | `15.0s` | Final flashing-rim escalation window |
| `ACTIVE_PHASE_DURATION` | `Derived` | `ROUND_DURATION - FINAL_ESCALATION_SEC` | Normal play before flashing rim |
| `WARNING_FLASH_HZ` | `Set` | `2.5 Hz` | Deck wall flash rate (`<= 3.0 Hz` limit) |
| `Y_SQUASH` | `Set` | `0.78` | Isometric vertical compression |
| `CENTER_OFFSET_Y` | `Set` | `+12.0 px` | Vertical bias inside playable rect |
| `RIM_HEIGHT` | `Set` | `34.0 px` | Isometric vertical wall height |
| `INNER_RING_RATIO` | `Set` | `0.45` | Decorative inner sumo ring ratio |
| `START_RADIUS_BASE` | `Set` | `320.0 px` | Starting float radius at `MIN_PLAYERS` |
| `START_RADIUS_PER_EXTRA_PLAYER` | `Set` | `14.0 px` | Added radius per player above `MIN_PLAYERS` |
| `START_RADIUS_MAX` | `Derived` | `START_RADIUS_BASE + (MAX_PLAYERS - MIN_PLAYERS) * START_RADIUS_PER_EXTRA_PLAYER` | Cap at `MAX_PLAYERS` (`404.0 px`) |
| `MIN_RADIUS` | `Set` | `175.0 px` | Final float radius at round end |
| `SHRINK_CURVE_EXP` | `Set` | `1.25` | Mild shrink acceleration exponent |
| `RING_OUT_MARGIN` | `Set` | `10.0 px` | Grace lip outside `current_radius` |
| `SPAWN_RING_RATIO` | `Set` | `0.56` | Initial spawn ring fraction of `start_radius` |
| `PLAYER_COLLISION_RADIUS` | `Set` | `48.0 px` | Sumo bumper collision radius |
| `COLLISION_SEPARATION_FACTOR` | `Set` | `0.52` | Overlap separation share per player |
| `ROLL_ACCEL` | `Set` | `1350.0 px/s²` | Stick rolling acceleration |
| `ROLL_MAX_SPEED` | `Set` | `470.0 px/s` | Self-propelled speed cap |
| `ROLL_DRAG` | `Set` | `2.6 /s` | Friction decay when stick released |
| `DASH_IMPULSE` | `Set` | `430.0 px/s` | Optional `A` bump lunge impulse |
| `DASH_COOLDOWN` | `Set` | `1.15s` | Delay between bump lunges |
| `BASE_BUMP_IMPULSE` | `Set` | `260.0 px/s` | Minimum collision knockback |
| `REL_SPEED_BUMP_MULT` | `Set` | `1.15` | Relative speed multiplier on collision |
| `SPEED_RATIO_MIN` / `MAX` | `Set` | `0.55` / `1.75` | Striker-vs-victim momentum clamp |
| `BUMP_CREDIT_WINDOW` | `Set` | `3.5s` | Max bump age to award ring-out credit |
| `RING_OUT_POINTS` | `Set` | `1` | Points awarded per credited ring-out |
| `FALL_DURATION` | `Set` | `0.45s` | Overboard splash-down duration |
| `FALL_VEL_SCALE` | `Set` | `0.55` | Outward drift factor during `FALLING` |
| `WAVE_ORBIT_OFFSET` | `Set` | `92.0 px` | Water orbit distance outside `current_radius` |
| `ARENA_WIDTH` | `Derived` | `2 * (START_RADIUS_MAX + WAVE_ORBIT_OFFSET)` | Full active footprint width including water orbit (`992.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `2 * (START_RADIUS_MAX + WAVE_ORBIT_OFFSET) * Y_SQUASH` | Full active footprint height including water orbit (`773.8 px <= 820.0 px`) |
| `WAVE_ORBIT_TURN_SPEED` | `Set` | `3.4 rad/s` | Aiming orbit angular speed |
| `WAVE_AIM_DURATION` | `Set` | `2.1s` | Max water aim time before auto-launch |
| `WAVE_LAUNCH_OFFSET` | `Set` | `68.0 px` | Wave start offset outside `current_radius` |
| `WAVE_SURGE_DURATION` | `Set` | `0.92s` | Wave travel lifetime |
| `WAVE_WAIT_RATIO` | `Set` | `0.78` | Fraction of wave surge spent waiting |
| `WAVE_WAIT_SEC` | `Derived` | `WAVE_SURGE_DURATION * WAVE_WAIT_RATIO` | Wait time before `SPLASH_IN` |
| `WAVE_SPAN_MULT` | `Set` | `2.35` | Wave travel span in current radii |
| `WAVE_SPEED` | `Derived` | `(WAVE_SPAN_MULT * current_radius) / WAVE_SURGE_DURATION` | Dynamic wave speed across current float |
| `WAVE_HALF_WIDTH` | `Set` | `96.0 px` | Half-width of sweeping wave crest |
| `WAVE_DEPTH_HALF` | `Set` | `46.0 px` | Half-depth along travel direction |
| `WAVE_PUSH_IMPULSE` | `Set` | `640.0 px/s` | Knockback applied by revenge wave |
| `SPLASH_IN_DURATION` | `Set` | `0.55s` | Re-entry arc duration |
| `SPLASH_ARC_HEIGHT` | `Set` | `210.0 px` | Re-entry vertical jump peak |
| `LAND_ANGLE_JITTER` | `Set` | `0.45 rad` | Random landing angle spread |
| `LAND_RADIUS_MIN` / `MAX` | `Set` | `0.15` / `0.42` | Landing radius fraction of `current_radius` |
| `SPAWN_SHIELD_DURATION` | `Set` | `1.0s` | Post-landing knockback immunity |
| `BOT_EDGE_RETREAT_RATIO` | `Set` | `0.70` | Bot steers inward past this radius ratio |
| `BOT_DASH_SAFE_RATIO` | `Set` | `0.62` | Max radius ratio where bot uses `A` lunge |
| `BOT_DASH_RANGE` | `Set` | `165.0 px` | Max rival distance for bot lunge |
| `BOT_WAVE_FIRE_REMAINING` | `Set` | `0.75s` | Remaining aim timer when bot fires wave |
| `BURST_DURATION` | `Set` | `0.28s` | Impact / splash cutout lifetime |
| `CALLOUT_DURATION` | `Set` | `0.95s` | Rising score callout lifetime |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** `start_radius` scales via `clamp(START_RADIUS_BASE + (player_count - MIN_PLAYERS) * START_RADIUS_PER_EXTRA_PLAYER, START_RADIUS_BASE, START_RADIUS_MAX)` and converges to `MIN_RADIUS` for all headcounts.
- **Team / Role Markers:** Free-for-all—each player's bumper ring, seat tag, and revenge-wave crest stripe use their character ink.

---

## 11. Edge Cases

- **Simultaneous Events:** Mutual same-frame ring-outs resolve independently; if each had the other in `last_bumped_by`, both receive `RING_OUT_POINTS`. A single Revenge Wave tracks `hit_seats` so it can shove multiple rivals while hitting any one seat at most once, and always skips its own owner. Self ring-outs with expired/empty `last_bumped_by` award zero points.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (scoring stops at zero; in-flight waves and falling players do not score after time-up).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md); auto-launch after `WAVE_AIM_DURATION` prevents stalled fallen seats).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd).
- **External Data / Assets:** `None` (procedural screen-print drawing + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- **`ON_PLATFORM`:** If `dist > BOT_EDGE_RETREAT_RATIO * current_radius`, steer straight toward center. Otherwise chase the on-deck rival maximizing proximity and edge exposure, triggering `A` lunge when aligned within `BOT_DASH_RANGE` and inside `BOT_DASH_SAFE_RATIO * current_radius`.
- **`WAVE_AIM`:** Orbit opposite the on-deck rival closest to the rim and fire once `state_timer < BOT_WAVE_FIRE_REMAINING`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Flat `Red` + `Mustard` star cutout burst with `Navy` outline on bumper impacts (`BURST_DURATION`); concentric `Paper`/`Navy` rings on water splashes.
- Squash-and-stretch on lunge, impact, fall, and landing; brief screen micro-shake on impacts/ring-outs.
- Rising `"P# +RING_OUT_POINTS!"` (attacker ink) or `"SPLASH!"` (red) callouts (`CALLOUT_DURATION`).

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** A player using only the stick (never pressing `A`) can bump a rival off, steer a revenge wave after falling, auto-launch the wave, and splash back onto the deck.
- [ ] **PASS if:** Knocking a rival off within `BUMP_CREDIT_WINDOW` adds `RING_OUT_POINTS` to the attacker's `SeatPlate`; walking off unbumped awards zero points to all seats.
- [ ] **PASS if:** A fallen player's revenge wave knocks an on-deck rival overboard and credits `RING_OUT_POINTS` to the wave's owner.
- [ ] **PASS if:** Two players mutually bumping each other off on the same frame both score `RING_OUT_POINTS` with zero errors.
- [ ] **PASS if:** A freshly landed player takes zero knockback during `SPAWN_SHIELD_DURATION` and resumes normal collisions immediately after.
- [ ] **PASS if:** An airborne `SPLASH_IN` player always draws in front of a grounded `ON_PLATFORM` player positioned at the bottom edge of the float.

---

## Review Notes (Open, Not Applied)

*Suggestions from the pre-game-#2 review. Nothing here is part of the spec until it is moved into a section above.*

**What matches:** all `16` named constants in `last_float.gd` agree with Section 9. The other `39` values are typed inline in the script and match by reading.

**Layout (measured at 8 players)**

- **Aimers at the back cover players on deck.** `WAVE_AIM` draws at `Z_FOREGROUND`, so a fallen player at the top of the orbit hides whoever is standing behind the rim. Their seat tag also sits under the stopwatch, and an aimer at the bottom touches the seat plates.
- **`check_specs.py` cannot catch this:** its fit test measures where feet go and ignores sprite and seat-tag height.
- **Suggested fix (tried in a scratch copy, clears the stopwatch and plates with no slack left):** `Y_SQUASH` `0.70`, `CENTER_OFFSET_Y` `+50 px`, `WAVE_ORBIT_OFFSET` `78 px`, and in the `WAVE_AIM` branch of `_sync_all_rig_transforms()`:

  ```gdscript
  rig.z_index = ArenaController.character_z(world_pos.y)
  ```

**In the code but not in this spec**

- `180 px/s` friction, the `5.0` decay on speed above the cap, and the fixed `140 px/s` fall launch (the spec implies knockback carries over; the code overwrites velocity).

**Cleanup now that the shared code has changed**

- Use `rng` for landing spots and `fx_rng` for screen shake from `MinigameBase`, then delete this script's own `round_seed` and `_rng`. Shake currently draws from the same stream as gameplay.
- Delete `rig.visual_scale = 0.96`. Characters are now the same height at scale `1.0`.
- Add `"intro_objective"` to this game's entry in `data/minigames.json` so the ribbon shows the short line from Section 1 instead of the full rule.
