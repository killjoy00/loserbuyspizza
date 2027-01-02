# #92 Open Season!

> Status: `playable`  
> Scene: `res://minigames/092_open_season/open_season.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#92` |
| Title | `Open Season!` |
| Inspiration | Halo · Juggernaut |
| Players | `3–8` |
| Duration | `ROUND_DURATION` |
| Format | `One vs. the rest` |
| Scoring | `Individual` |
| Genre | `Chase` |
| Intro Objective | `Tag runners as the Hunter, or ambush from behind.` |
| Controls Hint | `STICK: Move   A: Lunge / Ambush` |

---

## 2. View & Arena

- **Camera / View:** `Overhead` fixed open-field chase arena.
- **Arena Geometry:** Single rectangular walled arena (`ARENA_WIDTH × ARENA_HEIGHT`) containing four symmetrical stone cover pillars (`PILLAR_SIZE`) that let runners break line-of-sight and double back behind the Hunter.
- **Surface & Palette:**
  - Arena Floor: `Paper (#FBF4E1)` with subtle compass markings and `Navy (#212F3C)` outer walls.
  - Cover Pillars: `Dark Teal (#3D7674)` rounded blocks with `Navy` outlines.
  - Hunter Marker: bold `Red (#D85036)` forward charge cone + `Mustard (#E3A73D)` rear vulnerability arc behind the Hunter, plus a `"HUNTER"` crown badge above the Hunter's seat tag.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):**
  - **Hunter:** High straight-line speed (`HUNTER_SPEED`) with deliberately heavy turn inertia (`HUNTER_TURN_RATE`), creating thrilling wide arcs runners can sidestep.
  - **Runner:** Nimble instant-turning steering (`RUNNER_SPEED`) to weave around pillars and slip behind the Hunter's back.
- **Action (`A` / `confirm`):**
  - **Hunter:** Forward Bull Charge burst (`HUNTER_LUNGE_IMPULSE` on `HUNTER_LUNGE_CD`).
  - **Runner:** Quick Ambush Dash (`RUNNER_DASH_IMPULSE` on `RUNNER_DASH_CD`) to close in behind the Hunter's rear arc or dodge a charge.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `HUNTER` | Seeded start; or ambushing the previous Hunter from behind | Move: fast forward sprint with heavy turning (`HUNTER_TURN_RATE`) · Act: press `A` to Bull Charge · Affect: touching any unshielded Runner from front/side scores a tag · Score: `TAG_POINTS` per tag (`FINAL_TAG_POINTS` during `FRENZY`) | A Runner striking inside the rear ambush arc (`AMBUSH_DOT_MAX`) steals the Hunter role once `HANDOFF_SHIELD_SEC` expires | Ambush from behind → `RUNNER` (with `STUN_DURATION` stagger) |
| `RUNNER` | Round start (non-Hunter); or after being ambushed | Move: agile omnidirectional steering (`RUNNER_SPEED`) · Act: press `A` to Ambush Dash · Affect: touch the Hunter's back arc to stun them and claim the Hunter role (`AMBUSH_POINTS`) · Score: earn `AMBUSH_POINTS` on stealing the Hunter role | Being tagged by Hunter knocks runner back with `RUNNER_SHIELD_SEC` immunity | Ambushes Hunter from behind → `HUNTER` with `HANDOFF_SHIELD_SEC` head start |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Hunter** | Circle `HUNTER_RADIUS` (`HUNTER_SCALE` rig) | Fast momentum steering (`HUNTER_SPEED`, `HUNTER_TURN_RATE`) | **If touching Runner from front/side:** tags Runner (`TAG_POINTS`) and launches Runner away with `RUNNER_SHIELD_SEC`. **If Runner hits rear arc (`AMBUSH_DOT_MAX`) after `HANDOFF_SHIELD_SEC`:** role transfers to Runner with `AMBUSH_POINTS`. | Clamped inside outer walls | Slides cleanly around Cover Pillars |
| **Runner** | Circle `RUNNER_RADIUS` | Agile steering (`TopdownMover`) | Soft separation with fellow Runners | Clamped inside outer walls | Slides cleanly around Cover Pillars |
| **Cover Pillar** | Square `PILLAR_SIZE` | Static | Blocks movement smoothly via circle-vs-rect push-out | Inside arena bounds | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** One seeded Hunter chosen via `rng`; all other active seats start as Runners.
- **Initial Player Spawns:** Hunter starts at arena center; Runners spawn evenly around an outer ring (`SPAWN_RING_RADIUS`) with initial `RUNNER_SHIELD_SEC` grace.
- **Player Respawn:** `None` (tagged Runners stay in play with `RUNNER_SHIELD_SEC` immunity and knockback).
- **Object / Hazard Spawns:** Four symmetrical Cover Pillars sit in the four arena quadrants.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `HUNT` | `MAIN_HUNT_DURATION` | Stick + `A` | Hunter sprints after Runners for `TAG_POINTS` while Runners bait charges and ambush the Hunter's back to steal the role | `FRENZY` |
| `FRENZY` | `FRENZY_SEC` | Stick + `A` | Tags double to `FINAL_TAG_POINTS` and Hunter speed nudges up slightly (`FRENZY_SPEED_MULT`) | Round End |

- **Escalation:** `FRENZY` doubles tag scoring so a late ambush and two clutch tags can steal first place.
- **Anti-Stall Rule:** Only the Hunter can rack up rapid tags, incentivizing every Runner to actively stalk the Hunter's rear arc instead of hiding in corners.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Total tag and ambush score.
- **Final Ranking (1st → Last):** Descending by individual score via `finish_with_current_scores()` (`Individual` scoring, matching rotating-role chase games like Getaway!).
- **In-Round Tiebreakers:** Exact ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `3` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `75.0s` | Total round length |
| `FRENZY_SEC` | `Set` | `15.0s` | Closing double-tag frenzy |
| `MAIN_HUNT_DURATION` | `Derived` | `ROUND_DURATION - FRENZY_SEC` | Main hunt phase (`60.0s`) |
| `ARENA_INNER_WIDTH` | `Set` | `1520.0 px` | Playable floor width |
| `ARENA_INNER_HEIGHT` | `Set` | `720.0 px` | Playable floor height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer wall border |
| `ARENA_WIDTH` | `Derived` | `ARENA_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ARENA_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `PILLAR_SIZE` | `Set` | `112.0 px` | Square cover pillar side length |
| `SPAWN_RING_RADIUS` | `Set` | `300.0 px` | Initial Runner spawn distance |
| `HUNTER_RADIUS` | `Set` | `44.0 px` | Oversized Hunter hitbox radius |
| `RUNNER_RADIUS` | `Set` | `34.0 px` | Runner hitbox radius |
| `HUNTER_SCALE` | `Set` | `1.14` | Visual rig scale for the Hunter |
| `HUNTER_SPEED` | `Set` | `435.0 px/s` | Fast straight-line Hunter speed |
| `HUNTER_TURN_RATE` | `Set` | `3.2 rad/s` | Deliberately heavy Hunter turning rate |
| `RUNNER_SPEED` | `Set` | `360.0 px/s` | Agile Runner running speed |
| `FRENZY_SPEED_MULT` | `Set` | `1.10` | Hunter speed bump during `FRENZY` |
| `HUNTER_LUNGE_IMPULSE` | `Set` | `420.0 px/s` | Hunter Bull Charge burst |
| `HUNTER_LUNGE_CD` | `Set` | `1.5s` | Hunter charge cooldown |
| `RUNNER_DASH_IMPULSE` | `Set` | `460.0 px/s` | Runner Ambush Dash burst |
| `RUNNER_DASH_CD` | `Set` | `1.15s` | Runner dash cooldown |
| `AMBUSH_DOT_MAX` | `Set` | `-0.35` | Dot product threshold defining the Hunter's rear ambush arc |
| `HANDOFF_SHIELD_SEC` | `Set` | `1.6s` | Brief rear-ambush immunity for a newly crowned Hunter |
| `RUNNER_SHIELD_SEC` | `Set` | `1.5s` | Post-tag immunity for tagged Runners |
| `STUN_DURATION` | `Set` | `1.0s` | Stagger duration for an ambushed ex-Hunter |
| `TAG_POINTS` | `Set` | `1` | Points per Hunter tag in `HUNT` |
| `FINAL_TAG_POINTS` | `Set` | `2` | Points per Hunter tag in `FRENZY` |
| `AMBUSH_POINTS` | `Set` | `1` | Bonus point for ambushing the Hunter from behind |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales cleanly across `MIN_PLAYERS` to `MAX_PLAYERS`; with more Runners, rear ambushes happen frequently so the Hunter crown passes briskly.
- **Team / Role Markers:** Hunter stands taller (`HUNTER_SCALE`), displays a bold forward charge arrow + rear `Mustard` target arc, and wears a `"HUNTER"` badge above `rig.get_tag_top()`.

---

## 11. Edge Cases

- **Simultaneous Multi-Runner Ambush:** If two Runners enter the rear arc on the same tick, the Runner closest to dead-center behind the Hunter (lowest dot product, tiebroken randomly via `rng`) claims the Hunter role.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md).
- **Asymmetric Disconnect Override:** If the current Hunter leaves via `_on_seat_leaving()`, the Hunter role immediately transfers cleanly to a remaining active seat (silently if pre-start, or with `HANDOFF_SHIELD_SEC` if live).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`TopdownMover`](../../scripts/shared/topdown_mover.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural floor, cover pillars, and directional arcs + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- The Hunter bot pursues the nearest unshielded Runner around pillars and fires Bull Charge via `bot_play()` when lined up.
- Runner bots flank around the Hunter's turning circle to strike the rear ambush arc when `HANDOFF_SHIELD_SEC` is down, or evade wide around cover pillars when the Hunter faces them.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp `"TAG!"`, `"AMBUSH!"`, and `"FRENZY!"` callouts, rear arc flash on steal, screen shake, and squash/stretch bursts.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Touching an unshielded Runner from the Hunter's front awards `TAG_POINTS`, whereas a Runner touching the Hunter's rear arc after `HANDOFF_SHIELD_SEC` steals the Hunter role.
- [ ] **PASS if:** If the Hunter leaves mid-round, a remaining active seat immediately inherits the Hunter role without error.
