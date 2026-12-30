# #<IDX> <TITLE>

> Status: `planned` | `prototype` | `playable`  
> Scene: `res://minigames/<NNN>_<slug>/<slug>.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

*Spec rules (Template Locked — change only when a game cannot be described with it):*
- *Write `None` instead of deleting a section.*
- ***Tuning Numbers (Section 9) is the only place gameplay numbers appear.** Every other section references the constant's name.*

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#<IDX>` |
| Title | `<TITLE>` |
| Inspiration | `<Reference game>` |
| Players | `<Allowed headcounts>` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all / Duel / Teams / Pairs / One vs. the rest / All together` |
| Scoring | `Individual / Duel / Fixed Teams / Pairs / Fixed 1vRest / Co-op` *(passed explicitly to `RoundResult`, never inferred from `Format`)* |
| Genre | `<Genre>` |
| Intro Objective | `<10 words maximum — shown on red ribbon>` |
| Controls Hint | `<Controls hint shown on intro ribbon>` |

---

## 2. View & Arena

- **Camera / View:** `Isometric / Overhead / Side-view / UI-only`
- **Arena Geometry:** `<Shape, zones, walls, lanes, or UI panels>`
- **Surface & Palette:** `<Paper/Navy floors, Red/Mustard hazards, Teal walls, Water strictly for water>`

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** `<Behavior per relevant state or role>`
- **Action (`A`):** `<Behavior>`
- **Secondary (`B`):** `<None / Behavior>`
- **Secret Input:** `<None, OR explicitly state: (1) what others see (same neutral cue for every input), (2) absolute non-toggle input mapping + optional rumble confirmation, and (3) when it is revealed>`

---

## 4. Player States

*`Can Do` must explicitly cover **move**, **act**, **affect others**, and **score**.*

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `<STATE_A>` | `<Trigger>` | Move: ... · Act: ... · Affect: ... · Score: ... | `<Hits, hazards, state changes>` | `<Next state trigger>` |

---

## 5. Objects

*Use the **Spatial Collision Matrix** for arena games, OR the **UI Elements Table** for UI-only games. For asymmetric games, prefix role-specific interactions inside `On Touch Player` (e.g., `If THIEF: ... / If CHASER: ...`).*

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| `<Object>` | `<Shape + constant>` | `<Physics / motion>` | `<Effect (role-prefixed if asymmetric)>` | `<Effect>` | `<Effect>` |

### UI Elements Table (UI-only alternative)
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| `<Element>` | `<Content rendered>` | `<Event / phase>` | `<Reveal trigger or Always visible>` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `<None (symmetric), or starting role assignment rule>`
- **Initial Player Spawns:** `<Formation using constants>`
- **Player Respawn:** `<None, or landing zone, reset rules, and shield constant>`
- **Object / Hazard Spawns:** `<Cadence, placement rules, safe spacing constants>`

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `<PHASE_A>` | `<CONSTANT>` | `<Allowed inputs or None>` | `<Phase behavior>` | `<Next phase or Round End>` |

- **Escalation:** `<Halftime / final-stretch ramp-up using constants>`
- **Anti-Stall Rule:** `<What prevents camping or passive play>`

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `<Exact conditions that end the round>`
- **Bottom `SeatPlate` Metric:** `<Score / Lives / Distance / Ammo / Hidden>`
- **Final Ranking (1st → Last):** `<Primary sort order; for Co-op games, explicitly state how match points are awarded since there is no 1st-to-last order>`
- **In-Round Tiebreakers:** `<Secondary sort or shared rank>`

---

## 9. Tuning Numbers

*`Set` rows are independent design parameters. `Derived` rows state their formula and are computed in code, never typed in. Every game must include `Derived` rows for `ARENA_WIDTH` and `ARENA_HEIGHT` (full arena footprint including outer walls / orbit bounds).*

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `ROUND_DURATION` | `Set` / `Derived` | `<value or formula>` | `<notes>` |
| `ARENA_WIDTH` | `Derived` | `<formula>` | Total arena width including outer walls |
| `ARENA_HEIGHT` | `Derived` | `<formula>` | Total arena height including outer walls |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** `<How arena, counts, or layout scale using constants>`
- **Team / Role Markers:** `<FFA color ownership or Team/Role markers preserving character inks>`

---

## 11. Edge Cases

- **Simultaneous Events:** `<Game-specific same-frame interactions beyond _SHARED_RULES.md>`
- **Timer Expiring Mid-Action:** `<Game-specific nuance if any; otherwise inherits _SHARED_RULES.md>`
- **Asymmetric Disconnect Override:** `<None (inherits _SHARED_RULES.md), or role handoff rule>`

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** `<Reused or new modules>`
- **External Data / Assets:** `<None, or schema + filtering rules>`

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- `<Per-state / per-role bot behavior using constant names>`

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- `<Flat cutout FX, squash/stretch, screen shake, callouts>`

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** `<Deterministic verifiable assertion>`
