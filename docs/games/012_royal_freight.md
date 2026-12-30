# #12 Royal Freight!

> Status: `playable`  
> Scene: `res://minigames/012_royal_freight/royal_freight.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#12` |
| Title | `Royal Freight!` |
| Inspiration | Killer Queen · Multi-Wincon Team Strategy |
| Players | `4, 6, 8` |
| Duration | `ROUND_DURATION` |
| Format | `Teams` |
| Scoring | `Fixed Teams` |
| Genre | `Strategy` |
| Intro Objective | `Deliver crates, push the cart home, or win captain duels.` |
| Controls Hint | `STICK: Move   A: Carry/Drop (Runner) or Strike (Captain)` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed single-screen symmetrical freight yard so every win condition reads in one glance.
- **Arena Geometry:** Single rectangular freight yard (`ARENA_WIDTH × ARENA_HEIGHT`) with:
  - Top HUD strip inside the yard frame displaying live win-condition progress bars for **Red Team** (left) vs **Teal Team** (right): **Crates (`CRATES_TO_WIN`)**, **Freight Cart** percentage, and at `>= DUEL_MIN_PLAYERS` **Captain Duels (`DUELS_TO_WIN`)**!
  - Left Red Home Depot & right Teal Home Depot (`DEPOT_WIDTH`).
  - Central horizontal Freight Cart track along the bottom lane (`CART_TRACK_Y`).
  - Midfield Supply Crate pads along the upper lane (`CRATE_LANE_Y`).
  - Central Captain Duel Ring at `>= DUEL_MIN_PLAYERS` (omitted on the simpler two-goal `MIN_PLAYERS` map).
- **Surface & Palette:**
  - Yard floor: `Paper (#FBF4E1)` with crisp blueprint lane markers and `Navy (#212F3C)` border.
  - **Red Team** (`Red #D85036`) left base vs **Teal Team** (`Dark Teal #3D7674`) right base.
  - Freight Cart: bold `Mustard (#E3A73D)` / `Navy` railcar with team-colored push ring; Supply Crates: `Mustard` wood boxes with `Navy` cross-braces.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Move around the freight yard at `RUNNER_SPEED` (Runners) or `CAPTAIN_SPEED` (Captains).
- **Action (`A` / `confirm`):**
  - **Runner (`RUNNER`):** Pick up a nearby midfield Supply Crate (or drop it early if needed); carrying a crate back into your Home Depot automatically scores a delivery! Runners can also stand in the Freight Cart ring to push it toward their own home base.
  - **Captain (`CAPTAIN`):** Swing a crisp sword strike (`STRIKE_RANGE`, `STRIKE_COOLDOWN`) that knocks back/stuns enemy Runners (making them drop carried crates!) and duels the enemy Captain (at `>= DUEL_MIN_PLAYERS`, defeating the enemy Captain awards a Captain Duel win!).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `RUNNER` | Round start (non-captain seats); or `STUNNED` ends | Move: run yard (slightly slower at `CARRY_SPEED_MULT` while holding a crate) · Act: pick up crates (`A`), deliver to Home Depot, push Freight Cart · Affect: advance team Crate and Cart win bars · Score: contributes directly to team win progress | Hit by enemy Captain's `A` strike → drops crate and enters `STUNNED` | Hit by enemy Captain strike → `STUNNED` |
| `CAPTAIN` | Round start (lead seat of each team); or `STUNNED` ends | Move: run yard at `CAPTAIN_SPEED` · Act: `A` sword strike (`STRIKE_RANGE`) and push Freight Cart · Affect: stun enemy Runners (dropping crates) and defeat enemy Captain (scoring a Captain Duel at `>= DUEL_MIN_PLAYERS`) · Score: advances Captain Duel / Cart bars | Hit by enemy Captain strike → enters `STUNNED` (and concedes a Duel point at `>= DUEL_MIN_PLAYERS`) | Hit by enemy Captain strike → `STUNNED` |
| `STUNNED` | Struck by enemy Captain's sword | Move: none · Act: none · Affect: none · Score: none | Recovers in place after `STUN_DURATION` with brief `INVULN_DURATION` shield | `STUN_DURATION` expires → `RUNNER` or `CAPTAIN` |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`RUNNER` / `CAPTAIN`)** | Circle `PLAYER_RADIUS` | Stick steering | Soft separation; Captain `A` strike stuns enemies within `STRIKE_RANGE` | Clamped inside freight yard | Runners pick up Crates; standing inside Cart push ring pushes Cart toward own depot |
| **Supply Crate (`CRATE_SPAWN_COUNT`)** | Square `CRATE_SIZE` | Static on upper pad until carried by a Runner, then follows carrier; drops in place if carrier is stunned | Runner presses `A` (or walks over unarmed) to grab; entering carrier's Home Depot scores a Crate delivery and respawns crate at midfield | Clamped inside yard | None |
| **Freight Cart** | Rect `CART_WIDTH × CART_HEIGHT` | Slides horizontally along bottom rail (`CART_PUSH_SPEED`) toward whichever team has more active pushers in its ring | Pushed left by Red Team, right by Teal Team; reaching a team's home end wins immediately! | Rail stops at each team's goal line | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** Alternating seats join **Red Team** (left) and **Teal Team** (right). The first seat on each team is its **Captain** (bold crown + sword); all remaining teammates are **Runners** (scaling cleanly across `2v2`, `3v3`, and `4v4`).
- **Initial Player Spawns:** Red Team spawns near the left depot; Teal Team spawns near the right depot.
- **Player Respawn:** `None` (stunned players recover in place after `STUN_DURATION` with `INVULN_DURATION` protection).
- **Object / Hazard Spawns:** `CRATE_SPAWN_COUNT` Supply Crates spawn across the upper midfield pads; Freight Cart begins centered at midfield.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `OPERATIONS` | `MAIN_OPS_DURATION` | Stick + `A` carry/strike | Teams split effort across Crate deliveries, Cart pushing, and (at `>= DUEL_MIN_PLAYERS`) Captain Duels; first team to finish ANY win bar wins immediately! | `FINAL_PUSH` (or immediate Round End on win condition) |
| `FINAL_PUSH` | `FINAL_PUSH_SEC` | Stick + `A` carry/strike | Cart push speed increases (`FINAL_CART_MULT`) and extra midfield crate spawns so close games swing dramatically before the buzzer | Round End |

- **Escalation:** `FINAL_PUSH` accelerates the Freight Cart and adds a bonus crate so neither team can comfortably sit on a slim bar lead.
- **Anti-Stall Rule:** If neither team hits a full win condition before `ROUND_DURATION`, the round settles cleanly by comparing each team's **highest progress bar percentage**!

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** Either team delivers `CRATES_TO_WIN` crates, pushes the Freight Cart all the way home, or wins `DUELS_TO_WIN` captain duels (at `>= DUEL_MIN_PLAYERS` only) — followed by a crisp `WIN_HOLD_SEC` banner beat — OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Team's highest win-condition progress percentage (up to `MAX_BAR_PERCENT`).
- **Final Ranking (1st → Last):** Explicit `Fixed Teams` scoring via `finish_with_current_scores()` (winning team gets `MAX_BAR_PERCENT` vs losing team's best progress bar), or `finish_with_sort_keys()` on timeout (best bar, then second-highest bar; `RoundResult` awards standard `Fixed Teams` match points).
- **In-Round Tiebreakers:** On timeout, if both teams' highest progress bars tie, second-highest bar breaks the tie before sharing a draw.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `4` / `8` | Even team counts (`4, 6, 8`) |
| `ROUND_DURATION` | `Set` | `90.0s` | Maximum round length |
| `FINAL_PUSH_SEC` | `Set` | `20.0s` | Final high-tempo push window |
| `MAIN_OPS_DURATION` | `Derived` | `ROUND_DURATION - FINAL_PUSH_SEC` | Main operations phase (`70.0s`) |
| `WIN_HOLD_SEC` | `Set` | `1.3s` | Victory banner beat on immediate win-con |
| `YARD_INNER_WIDTH` | `Set` | `1520.0 px` | Freight yard interior width |
| `YARD_INNER_HEIGHT` | `Set` | `720.0 px` | Freight yard interior height |
| `WALL_PAD` | `Set` | `20.0 px` | Perimeter frame border |
| `ARENA_WIDTH` | `Derived` | `YARD_INNER_WIDTH + 2.0 * WALL_PAD` | Total width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `YARD_INNER_HEIGHT + 2.0 * WALL_PAD` | Total height (`760.0 px <= 820.0 px`) |
| `DEPOT_WIDTH` | `Set` | `175.0 px` | Left Red and right Teal home depots |
| `PLAYER_RADIUS` | `Set` | `36.0 px` | Character collision circle |
| `RUNNER_SPEED` | `Set` | `345.0 px/s` | Base runner movement speed |
| `CARRY_SPEED_MULT` | `Set` | `0.82` | Slight speed trim while carrying a crate |
| `CAPTAIN_SPEED` | `Set` | `365.0 px/s` | Captain movement speed |
| `STRIKE_RANGE` | `Set` | `96.0 px` | Captain sword strike radius |
| `STRIKE_COOLDOWN` | `Set` | `0.75s` | Delay between captain sword swings |
| `STUN_DURATION` | `Set` | `1.8s` | Recovery stun on sword hit |
| `INVULN_DURATION` | `Set` | `1.4s` | Post-stun shield |
| `CRATES_TO_WIN` | `Set` | `3` | Crate deliveries required for Crate Victory |
| `DUELS_TO_WIN` | `Set` | `2` | Captain duel wins required at 6p/8p |
| `MAX_BAR_PERCENT` | `Set` | `100` | Full win-bar percentage |
| `CRATE_SPAWN_COUNT` | `Set` | `3` | Simultaneous midfield supply crates |
| `CRATE_SIZE` | `Set` | `40.0 px` | Supply crate square size |
| `CART_WIDTH` / `HEIGHT` | `Set` | `104.0 px` / `64.0 px` | Freight cart railcar dimensions |
| `CART_PUSH_RADIUS` | `Set` | `118.0 px` | Push zone around cart center |
| `CART_PUSH_SPEED` | `Set` | `86.0 px/s` | Cart travel speed per net pusher advantage |
| `FINAL_CART_MULT` | `Set` | `1.4` | Cart speed boost during `FINAL_PUSH` |
| `DUEL_MIN_PLAYERS` | `Set` | `6` | Minimum headcount enabling the Captain Duel win bar |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** At `MIN_PLAYERS` (`2v2`), uses the cleaner two-goal map (**Crates** + **Cart**); at `>= DUEL_MIN_PLAYERS` (`3v3`, `4v4`), activates the midfield **Captain Duel Ring** and third win bar (**Captain Duels**).
- **Team / Role Markers:** Strong `Red` (left) vs `Dark Teal` (right) floor rings, home depots, and top progress bars; Captains wear an unmistakable `Mustard` crown and carry a visible sword while Runners carry crates overhead!

---

## 11. Edge Cases

- **Simultaneous Captain Strikes:** If both captains strike each other on the exact same tick, they clash with a `Mustard` `"PARRY!"` spark and mutual knockback (no duel point awarded).
- **Runner Stunned While Carrying Crate:** The crate drops cleanly on the floor right where they stood so either team can grab it next!
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (compares highest progress bars at zero).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural freight yard, rail cart, crates, captain swords, win progress bars + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and play roles via `rng`.
- **Captains:** Intercept enemy crate carriers first, contest the enemy Captain in the Duel Ring (at `>= DUEL_MIN_PLAYERS`), and push the cart when the yard is clear.
- **Runners:** Split between crate running (grabbing nearest loose crate and returning to Home Depot) and pushing the Freight Cart toward their own goal!

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Bold top progress bars showing live **Crates**, **Cart**, and (at `>= DUEL_MIN_PLAYERS`) **Captain Duels** for both teams!
- Crisp captain sword slash arcs, crate drop puffs, cart rail sparks, and oversized `"RED TEAM WINS — CRATES!"` / `"TEAL TEAM WINS — FREIGHT CART!"` / `"CAPTAIN DUELS!"` victory stamp.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Delivering `CRATES_TO_WIN` crates or pushing the Freight Cart to home immediately wins the round for that team.
- [ ] **PASS if:** At `MIN_PLAYERS`, only Crates and Cart win bars appear; at `>= DUEL_MIN_PLAYERS`, Captain Duels activate and winning `DUELS_TO_WIN` duels immediately wins the round.
- [ ] **PASS if:** Stunning an enemy Runner makes them drop their carried crate cleanly on the floor.
- [ ] **PASS if:** On timeout, the team with the higher top progress bar wins `Fixed Teams` match points, and two runs with the same `rng_seed` produce identical results.
