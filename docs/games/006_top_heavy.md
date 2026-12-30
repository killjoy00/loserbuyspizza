# #6 Top Heavy!

> Status: `playable`  
> Scene: `res://minigames/006_top_heavy/top_heavy.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#6` |
| Title | `Top Heavy!` |
| Inspiration | Tricky Towers · Shared-Job Furniture Stack |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Pairs` |
| Scoring | `Pairs` |
| Genre | `Building` |
| Intro Objective | `Drop odd furniture, slide the base, swap every three pieces.` |
| Controls Hint | `DROPPER: Stick, A Drop, B Rotate   SLIDER: Stick Slide Base` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` split vertical tower bays (up to `MAX_BAYS` side-by-side bays inside one TV screen).
- **Arena Geometry:** Horizontal row of equal tower bays (`ARENA_WIDTH × ARENA_HEIGHT`, scaling cleanly up to `MAX_BAYS` side-by-side bays so all towers fit on one TV). Each bay has a sliding wheeled cart at the bottom, an overhead furniture crane at the top, a live role badge (`DROPPER` / `SLIDER`) with a countdown to the next `PIECES_PER_SWAP` role swap, and a live height ruler!
- **Surface & Palette:**
  - Backdrop: `Paper (#FBF4E1)` with crisp height ruler ticks along each bay wall.
  - Cart base: `Dark Teal (#3D7674)` / `Navy (#212F3C)` wheeled dolly; odd-shaped furniture blocks in `Mustard (#E3A73D)`, `Red (#D85036)`, `Light Teal (#549798)`, and warm cream (`SOFA`, `FRIDGE`, `TABLE`, `LAMP`, `CRATE`).
  - Tower wobble: bottom-up sway angle bends the whole stack visibly when off-center, flashing `Red` warning chevron when tilt approaches `TOPPLING_ANGLE_DEG`!

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - **Dropper (`DROPPER`):** Steer overhead furniture crane left/right (`CRANE_SPEED`) to line up the next piece.
  - **Slider (`SLIDER`):** Slide the bottom wheeled foundation cart left/right (`CART_SPEED`) to catch falling pieces and counter bottom-up sway!
  - *(Solo tower fallback at odd headcounts or two players: stick moves crane while piece is held, and slides the cart while piece is falling!)*
- **Action (`A` / `confirm`):** Dropper releases the current furniture piece (`DROP_GRAVITY`); tapping `B` rotates the held piece one quarter-turn.
- **Secondary (`B` / `cancel`):** Dropper rotates held furniture piece between horizontal and vertical orientation.
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `DROPPER` | Round start (first partner of pair); or after `PIECES_PER_SWAP` pieces dropped | Move: steer overhead crane left/right · Act: press `A` to drop piece, `B` to rotate · Affect: adds mass and height to pair's tower · Score: pair's peak/current stable tower height | Swaps to `SLIDER` every `PIECES_PER_SWAP` pieces | `PIECES_PER_SWAP` drops complete → `SLIDER` |
| `SLIDER` | Round start (second partner of pair); or after `PIECES_PER_SWAP` pieces dropped | Move: slide bottom wheeled cart left/right to catch drops and damp tower sway · Act: none · Affect: keeps pair's tower upright · Score: pair's stable tower height | Swaps to `DROPPER` every `PIECES_PER_SWAP` pieces | `PIECES_PER_SWAP` drops complete → `DROPPER` |
| `SOLO_BUILDER` | Two-player match or odd unpaired seat | Move: steers crane while holding, slides cart while piece falls · Act: press `A` to drop, `B` to rotate · Affect: builds solo tower · Score: own stable tower height | Same topple physics as paired towers | Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Foundation Cart** | Rect `CART_WIDTH × CART_HEIGHT` | Slides horizontally inside bay (`CART_SPEED`) | Driven by `SLIDER` | Clamped inside bay walls | Supports first furniture block; cart acceleration counters tower wobble tilt! |
| **Furniture Block** | Rect `piece_w × piece_h` (odd furniture silhouettes) | Held by crane, drops vertically (`DROP_GRAVITY`), then locks onto stack if center lands within support overhang | Non-blocking | Missed drops clear cleanly at floor | Landing off-center adds tilt torque; exceeding `TOPPLING_ANGLE_DEG` sheds the unstable upper pieces (`TOPPLE_LOSS_PIECES`) with a dramatic crash! |

---

## 6. Spawns & Respawns

- **Initial Roles:** At even team counts above `MIN_PLAYERS`, seats form equal pairs (`Pairs` scoring up to `MAX_BAYS` bays), the first partner starting as `DROPPER` and the second as `SLIDER`. At `MIN_PLAYERS` or odd headcounts, unpaired seats run as `SOLO_BUILDER` and scoring uses `Individual` so solo and paired towers compare fairly.
- **Initial Player Spawns:** Mini [`CharacterRig`](../../scenes/components/character_rig.gd) portraits sit in the bay header beside their live role pill (`DROP` / `SLIDE`).
- **Player Respawn:** `None` (a toppled tower sheds unstable top pieces and lets the team keep stacking immediately).
- **Object / Hazard Spawns:** Every bay draws from the same seeded furniture queue (`rng`) so every team faces the exact same fair sequence of odd-shaped pieces!

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `STACKING` | `MAIN_STACK_DURATION` | Dropper stick + `A`/`B`; Slider stick | Teams drop odd furniture onto sliding carts, swapping jobs every `PIECES_PER_SWAP` drops while balancing bottom-up sway | `GUSTY_FINISH` |
| `GUSTY_FINISH` | `FINAL_GUST_SEC` | Dropper stick + `A`/`B`; Slider stick | Periodic wind gusts nudge tall stacks (`WIND_TORQUE`) while piece auto-drop timer tightens (`FINAL_AUTO_DROP_SEC`) | Round End |

- **Escalation:** `GUSTY_FINISH` adds gentle visible wind streaks so tall precarious towers must actively counter-slide their foundation to keep standing at the buzzer.
- **Anti-Stall Rule:** Held pieces auto-drop after `AUTO_DROP_SEC` (`FINAL_AUTO_DROP_SEC` in the finale) so a team cannot freeze forever once ahead.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Current stable tower height in centimeters (`height_cm`, live-updated as pieces stack or topple).
- **Final Ranking (1st → Last):** Descending by stable tower height at the buzzer (with `peak_height_cm` as secondary sort when tied at zero). Uses `Pairs` scoring at even counts above `MIN_PLAYERS` and `Individual` scoring at `MIN_PLAYERS` or odd headcounts so every headcount ranks cleanly.
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `90.0s` | Total building round length |
| `FINAL_GUST_SEC` | `Set` | `20.0s` | Final windy stretch |
| `MAIN_STACK_DURATION` | `Derived` | `ROUND_DURATION - FINAL_GUST_SEC` | Main building phase (`70.0s`) |
| `MAX_BAYS` | `Set` | `4` | Up to four wide towers side by side |
| `BAY_GAP` | `Set` | `24.0 px` | Horizontal gap between tower bays |
| `BAY_WIDTH_4` | `Set` | `372.0 px` | Width per bay at four towers |
| `BAY_HEADER_HEIGHT` | `Set` | `92.0 px` | Role badge & partner portrait header |
| `BAY_PLAY_HEIGHT` | `Set` | `668.0 px` | Crane-to-cart vertical build shaft |
| `ARENA_WIDTH` | `Derived` | `MAX_BAYS * BAY_WIDTH_4 + (MAX_BAYS - 1) * BAY_GAP` | Total tower row width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `BAY_HEADER_HEIGHT + BAY_PLAY_HEIGHT` | Total bay height (`760.0 px <= 820.0 px`) |
| `CART_WIDTH` / `HEIGHT` | `Set` | `124.0 px` / `28.0 px` | Sliding foundation cart |
| `CART_SPEED` | `Set` | `290.0 px/s` | Foundation horizontal slide speed |
| `CRANE_SPEED` | `Set` | `260.0 px/s` | Overhead crane horizontal speed |
| `DROP_GRAVITY` | `Set` | `980.0 px/s^2` | Falling furniture gravity |
| `PIECES_PER_SWAP` | `Set` | `3` | Drops before partners swap Dropper/Slider jobs |
| `AUTO_DROP_SEC` | `Set` | `6.5s` | Max crane hold before auto-drop |
| `FINAL_AUTO_DROP_SEC` | `Set` | `4.5s` | Faster auto-drop during `GUSTY_FINISH` |
| `TOPPLING_ANGLE_DEG` | `Set` | `20.0` | Tilt angle threshold that topples unstable top pieces |
| `TOPPLE_LOSS_PIECES` | `Set` | `3` | Top pieces shed when a tower loses balance |
| `WIND_TORQUE` | `Set` | `4.8` | Gentle gust sway force in `GUSTY_FINISH` |
| `CM_PER_PIXEL` | `Set` | `0.5` | Display scale from stacked pixels to cm |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Renders equal wide tower bays up to `MAX_BAYS` cleanly across `ARENA_WIDTH`; at even headcounts above `MIN_PLAYERS`, every bay is a paired tower with a live swap counter, while at `MIN_PLAYERS` or odd headcounts unpaired seats seamlessly act as `SOLO_BUILDER`.
- **Team / Role Markers:** Each bay header shows both partners' mini `CharacterRig` portraits, `P#` badges, and bold `DROP` (`Red`) vs `SLIDE` (`Dark Teal`) pills that visibly flip every `PIECES_PER_SWAP` pieces!

---

## 11. Edge Cases

- **Missed Drop Off Cart:** If a dropped piece misses the top of the stack completely, it tumbles off the bottom harmlessly (`"MISS!"`) without damaging the existing tower, and still counts toward the swap cadence.
- **Topple Recovery:** Shedding `TOPPLE_LOSS_PIECES` resets wobble tilt cleanly so the team can immediately keep building back up.
- **Timer Expiring Mid-Drop:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (in-flight pieces do not count; stable stacked height settles immediately).
- **Asymmetric Disconnect Override:** `None` (auto-drop ensures a disconnected Dropper still releases pieces for their Slider partner to catch!).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural odd-furniture blocks, swaying stacks, wheeled carts + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and cooperate/stack via `rng`.
- **`DROPPER` bots:** Align the crane with the tower's current top center (plus small seeded offset that grows slightly with stack height) and tap `A` to drop.
- **`SLIDER` bots:** Track the falling piece's X position while in flight, and nudge the cart into the lean direction to counter wobble tilt whenever the tower sways.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Bottom-up wobble sway curving visibly from the foundation cart up through every furniture block.
- Bold `"SWAP JOBS!"` banner flash inside a bay every `PIECES_PER_SWAP` pieces, and dramatic `"TOPPLED!"` crash particles (`fx_rng`) when tilt exceeds `TOPPLING_ANGLE_DEG`.
- Live height ruler and `"LEADER"` crown marker on the tallest bay.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every bay receives the exact same seeded furniture sequence and swaps `DROPPER`/`SLIDER` roles every `PIECES_PER_SWAP` drops in paired bays.
- [ ] **PASS if:** Stacking off-center increases visible wobble tilt, and exceeding `TOPPLING_ANGLE_DEG` sheds top pieces cleanly without freezing the tower.
- [ ] **PASS if:** Works cleanly at both `MIN_PLAYERS` (solo bays) and `MAX_PLAYERS` (paired `MAX_BAYS` bays) at `1920x1080` and `1280x720`.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical final rankings.
