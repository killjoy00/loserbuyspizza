# #61 Recruit Rush!

> Status: `playable`  
> Scene: `res://minigames/061_recruit_rush/recruit_rush.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#61` |
| Title | `Recruit Rush!` |
| Inspiration | Last War · Lane Auto-Shooter |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Shooter` |
| Intro Objective | `Shoot squad gates to grow, then deal most boss damage.` |
| Controls Hint | `STICK: Steer Lanes   (Auto-Fire Upward)` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` scrolling three-lane highway framed inside a fixed single-screen roadbed.
- **Arena Geometry:** Centered vertical road (`ARENA_WIDTH × ARENA_HEIGHT`) divided into `LANE_COUNT` equal lanes (`LANE_WIDTH` each). Players strafe along the lower firing zone while squad gates and risky weapon barrels roll downward from the top until the final boss arrives.
- **Surface & Palette:**
  - Roadbed: `Paper (#FBF4E1)` with crisp `Navy (#212F3C)` lane dashes and `Dark Teal (#3D7674)` shoulder curbs.
  - Squad gates: `Dark Teal` banners with bold recruit count (`+RECRUIT_MIN..+RECRUIT_MAX`) and live damage-leader tag.
  - Risky weapon barrels: `Mustard (#E3A73D)` power barrels (boost fire rate) and `Red (#D85036)` hazard barrels (trim bonus recruits if touched while keeping `BASE_SQUAD_SIZE`).
  - Boss truck: giant `Red`/`Navy` armored pizza van spanning the top road with a live health bar.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Steer horizontally (and subtly vertically inside the firing zone) at `PLAYER_SPEED` to line up your upward auto-fire stream with a lane's gate, barrel, or the boss.
- **Action (`A`):** `None` (everyone auto-fires continuously upward).
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ADVANCING` | Round start | Move: steer freely inside firing zone · Act: auto-fire shots scaled by squad count and weapon tier · Affect: out-damage rivals on a gate to steal its recruits · Score: none until `BOSS_PHASE` | Touching a hazard barrel reduces bonus recruits (never below `BASE_SQUAD_SIZE`) | `GATE_PHASE_DURATION` expires → `BOSS_FIGHT` |
| `BOSS_FIGHT` | `GATE_PHASE_DURATION` expires | Move: steer across road to track boss weak points · Act: auto-fire full squad volley into the boss · Affect: compete for weak-spot bonus · Score: every shot hitting the boss adds damage points | Boss sweeps left/right across the top road | `ROUND_DURATION` expires → Round End |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player Squad** | Circle `PLAYER_RADIUS` (one rig + bold squad count badge) | Stick movement inside firing zone | Soft horizontal separation | Clamped inside firing zone | Touching a hazard barrel sheds bonus recruits down to `BASE_SQUAD_SIZE`; touching a weapon barrel boosts fire rate |
| **Auto-Fire Shot** | Circle `BULLET_RADIUS` | Straight upward at `BULLET_SPEED` | None | Removed at top road edge | Damages first Squad Gate, Barrel, or Boss hit (recording shooter damage share) |
| **Squad Gate** | Rect `GATE_WIDTH × GATE_HEIGHT` | Scrolls downward at `SCROLL_SPEED` | Clears cleanly if passed | Despawns at bottom edge | Breaks at `GATE_HP` damage; player who dealt the most damage claims its recruits |
| **Weapon / Hazard Barrel** | Circle `BARREL_RADIUS` | Scrolls downward at `SCROLL_SPEED` | Hazard trims recruits; boost upgrades fire rate | Despawns at bottom edge | Shooting a weapon barrel to zero HP grants the top damager `WEAPON_TIER_BONUS` fire rate |
| **Pizza Truck Boss** | Rect `BOSS_WIDTH × BOSS_HEIGHT` | Sweeps left-to-right across top road during `BOSS_FIGHT` | Stays above firing zone | Reverses at road shoulders | Absorbs shots and awards `BOSS_HIT_POINTS` (or `WEAKSPOT_MULT` on the glowing center hatch) |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** Evenly spaced across the firing zone with `BASE_SQUAD_SIZE` squad size and `BASE_FIRE_RATE`.
- **Player Respawn:** `None` (no eliminations; everyone keeps at least `BASE_SQUAD_SIZE` shooter).
- **Object / Hazard Spawns:** During `ADVANCING`, waves of `LANE_COUNT` gates/barrels spawn every `WAVE_INTERVAL` using `rng`. At `GATE_PHASE_DURATION`, remaining gates clear and the Boss rolls onto the top road.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `ADVANCING` | `GATE_PHASE_DURATION` | Stick steering (auto-fire active) | Squad gates and risky weapon barrels scroll down the lanes; top damager on each broken gate claims its recruits | `BOSS_FIGHT` |
| `BOSS_FIGHT` | `BOSS_PHASE_DURATION` | Stick steering (auto-fire active) | Gates clear; giant Pizza Boss sweeps across the top with a glowing `WEAKSPOT_MULT` center hatch; every hit adds damage score | Round End |

- **Escalation:** Later gate waves offer larger recruit bounties and high-value weapon barrels that let a smaller squad overtake a bigger one before the boss arrives.
- **Anti-Stall Rule:** Auto-fire guarantees continuous damage; fixed phase clocks advance straight into the boss climax and finish cleanly at `ROUND_DURATION`.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Boss damage dealt during `BOSS_FIGHT` (shows current squad count during `ADVANCING`, then switches to boss damage).
- **Final Ranking (1st → Last):** Descending by total boss damage dealt (`finish_with_sort_keys([boss_damage, squad_size])`, explicit `Individual` scoring).
- **In-Round Tiebreakers:** Higher final `squad_size` breaks ties; exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `30.0s` | Total round length |
| `GATE_PHASE_DURATION` | `Set` | `20.0s` | Lane gate & barrel rush phase |
| `BOSS_PHASE_DURATION` | `Derived` | `ROUND_DURATION - GATE_PHASE_DURATION` | Final boss DPS showdown (`10.0s`) |
| `LANE_COUNT` | `Set` | `3` | Vertical highway lanes |
| `LANE_WIDTH` | `Set` | `340.0 px` | Width per lane |
| `SHOULDER_WIDTH` | `Set` | `40.0 px` | Road curb border each side |
| `ARENA_WIDTH` | `Derived` | `LANE_COUNT * LANE_WIDTH + 2.0 * SHOULDER_WIDTH` | Total road width (`1100.0 px <= 1728.0 px`) |
| `ROAD_INNER_HEIGHT` | `Set` | `720.0 px` | Playable vertical road interior |
| `ROAD_BORDER_PAD` | `Set` | `20.0 px` | Top/bottom frame trim |
| `ARENA_HEIGHT` | `Derived` | `ROAD_INNER_HEIGHT + 2.0 * ROAD_BORDER_PAD` | Total road height (`760.0 px <= 820.0 px`) |
| `PLAYER_RADIUS` | `Set` | `36.0 px` | Firing zone footprint |
| `PLAYER_SPEED` | `Set` | `430.0 px/s` | Horizontal/vertical lane strafe speed |
| `BASE_SQUAD_SIZE` | `Set` | `1` | Minimum squad size (never drops below base shooter) |
| `MAX_SQUAD_SIZE` | `Set` | `30` | Visual/DPS cap per player |
| `RECRUIT_MIN` / `MAX` | `Set` | `2` / `6` | Recruits granted by a broken squad gate |
| `BASE_FIRE_RATE` | `Set` | `5.0` | Shots per second at tier zero |
| `WEAPON_TIER_BONUS` | `Set` | `2.6` | Extra fire rate per weapon barrel claimed |
| `BULLET_SPEED` | `Set` | `940.0 px/s` | Upward projectile speed |
| `BULLET_RADIUS` | `Set` | `8.0 px` | Projectile hit radius |
| `SCROLL_SPEED` | `Set` | `135.0 px/s` | Downward lane scroll speed |
| `WAVE_INTERVAL` | `Set` | `3.3s` | Time between gate/barrel waves |
| `GATE_WIDTH` / `HEIGHT` | `Set` | `290.0 px` / `68.0 px` | Squad gate hitbox |
| `GATE_HP` | `Set` | `18.0` | Base damage needed to break a gate |
| `BARREL_RADIUS` | `Set` | `38.0 px` | Weapon/hazard barrel footprint |
| `BOSS_WIDTH` / `HEIGHT` | `Set` | `520.0 px` / `148.0 px` | Pizza Truck Boss footprint |
| `BOSS_SWEEP_SPEED` | `Set` | `210.0 px/s` | Horizontal boss sweep speed |
| `BOSS_HIT_POINTS` | `Set` | `1` | Damage score per normal boss shot |
| `WEAKSPOT_MULT` | `Set` | `2` | Bonus multiplier on boss center hatch |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Supported from `MIN_PLAYERS` to `MAX_PLAYERS`. Each player renders as one full-scale `CharacterRig` with an oversized bold squad number (`BASE_SQUAD_SIZE..MAX_SQUAD_SIZE`) so even full rooms stay uncluttered.
- **Team / Role Markers:** Free-for-all—character ink colors match their shot colors and gate damage-leader tags (`P1`–`P8`).

---

## 11. Edge Cases

- **Tied Gate Damage:** If two seats tie for highest damage when a gate breaks, the seat that landed the breaking shot claims the recruits.
- **Multiple Hazard Hits:** Hazard barrels clamp squad size at `BASE_SQUAD_SIZE` so nobody ever loses the ability to shoot.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (in-flight shots stop scoring at zero).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd)
- **External Data / Assets:** `None` (procedural road, gates, barrels, boss + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and steer using `rng`-seeded lane priorities.
- During `ADVANCING`, each bot scores every visible gate/barrel lane (favoring high-recruit gates and weapon barrels while dodging hazard barrels) and strafes into its top lane; during `BOSS_FIGHT`, bots track the boss's glowing center weak spot with small seeded jitter.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Color-coded upward shot streams + live leader tag (`P#`) stamped on each active gate.
- Bold `"+N SQUAD!"` / `"2X RATE!"` burst when breaking a gate or weapon barrel.
- Giant boss hit flash + weak-spot `Mustard` sparks + live boss damage numbers on `SeatPlate`s.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every seat auto-fires continuously and maintains at least `BASE_SQUAD_SIZE` shooter throughout the round.
- [ ] **PASS if:** Breaking a Squad Gate awards its recruits exclusively to the highest-damage seat on that gate.
- [ ] **PASS if:** At `GATE_PHASE_DURATION`, gates vanish and the Boss arrives; only boss hits add to final ranking damage.
- [ ] **PASS if:** Two runs with the same `rng_seed` produce identical final rankings.
