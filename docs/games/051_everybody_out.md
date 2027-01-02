# #51 Everybody Out!

> Status: `playable`  
> Scene: `res://minigames/051_everybody_out/everybody_out.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#51` |
| Title | `Everybody Out!` |
| Inspiration | PICO PARK |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `All together` |
| Scoring | `Co-op` |
| Genre | `Co-op` |
| Intro Objective | `Stack to grab the key, then get everyone out.` |
| Controls Hint | `STICK: Run   A: Jump` |

---

## 2. View & Arena

- **Camera / View:** `Side-view` single-room cooperative puzzle platformer.
- **Arena Geometry:** Single walled puzzle room (`ARENA_WIDTH × ARENA_HEIGHT`) with a recessed central floor pit, a high **Key Alcove** on the upper-left (reachable by jumping off a teammate's shoulders or activating the lift), a mid-level **Lift Switch** on the lower floor that raises a helper elevator platform for the last player, and the **Locked Exit Door** on the upper-right balcony.
- **Surface & Palette:**
  - Room Interior: `Paper (#FBF4E1)` framed in `Navy (#212F3C)` stone trim.
  - Platforms & Lift: `Dark Teal (#3D7674)` beams with `Mustard (#E3A73D)` trim; Lift Switch glows `Red (#D85036)` until stepped on, then turns `Light Teal (#6CC4B5)`.
  - Key & Exit Door: oversized `Mustard` Key with `Navy` outline; Exit Door starts locked in `Red` and flips open in `Dark Teal` with an `"EXIT OPEN!"` header once unlocked.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Run left and right (`RUN_SPEED`).
- **Action (`A` / `confirm`):** Jump (`JUMP_VELOCITY`); jumping off a teammate's shoulders grants an extra cooperative boost (`STACK_JUMP_MULT`) so stacked teammates easily reach the Key Alcove and upper Exit Balcony.
- **Secondary (`B`):** `None`
- **Secret Input:** `None`

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `ACTIVE` | Round start | Move: run and jump · Act: grab key, press lift switch, unlock exit door, enter open exit · Affect: serve as a solid shoulder platform for teammates to jump off · Score: earn `KEY_BONUS`, `UNLOCK_BONUS`, `ASSIST_BONUS`, and `EXIT_BONUS` | Teammates can stand on their head and spring upward | Walks into unlocked Exit Door → `EXITED` |
| `EXITED` | Touches unlocked Exit Door | Move: none (cheers on balcony) · Act: automatically lowers the rescue hoist so the final teammate can climb up · Affect: activates exit hoist · Score: keeps earned contribution points | Celebratory win pose on balcony | Round ends when all active players exit or timer expires |

---

## 5. Objects

### Spatial Collision Matrix
| Object | Footprint | Movement | On Touch Player | On Touch Wall / Bound | On Touch Object |
|---|---|---|---|---|---|
| **Player (`ACTIVE`)** | Box `PLAYER_HALF_W` × `PLAYER_HEIGHT` | Side-view gravity (`GRAVITY`) + `A` jump | Head acts as one-way solid platform for falling teammates (standing on a teammate enables boosted jump) | Clamped inside room walls | Collects Key, triggers Lift Switch, unlocks/enters Exit Door |
| **Room Key** | Circle `KEY_RADIUS` | Rests on upper-left Key Alcove, then floats above carrier until delivered to Exit Door | First `ACTIVE` player touching it carries it (`KEY_BONUS`) | Inside room bounds | Unlocks Exit Door when carrier reaches door (`UNLOCK_BONUS`) |
| **Helper Lift** | Rect `LIFT_WIDTH` × `PLAT_HEIGHT` | Rises smoothly toward Exit Balcony while anyone stands on the Lift Switch OR once at least one teammate has exited | Carries standing players smoothly upward | Stops between bottom bay and Exit Balcony | None |
| **Exit Door** | Rect `DOOR_WIDTH` × `DOOR_HEIGHT` | Static on upper-right balcony | If locked and player holds Key, unlocks immediately; if open, player exits (`EXIT_BONUS`) | Anchored to balcony | None |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (all players cooperate together).
- **Initial Player Spawns:** Evenly spaced along the lower main floor.
- **Player Respawn:** `None` (no hazards or pits to die in; room stays fully contained).
- **Object / Hazard Spawns:** Key starts on the upper-left alcove; Lift Switch sits near center-right floor; Exit Door sits on the upper-right balcony.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `SOLVE_AND_EXIT` | `ROUND_DURATION` | Stick + `A` | Team stacks on shoulders (or rides helper lift) to reach the Key Alcove, unlocks the Exit Door, and gets every player through the doorway | `CELEBRATION` (if all exit early) or Round End |

- **Escalation:** Once the Exit Door opens, a crisp `"EVERYBODY TO THE EXIT!"` callout fires and the helper lift activates continuously once someone exits so the last player is never stranded.
- **Anti-Stall Rule:** Both shoulder-stacking AND the helper lift provide clear paths to the key and exit so any group size (down to two players) can finish smoothly.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** All active players enter the unlocked Exit Door (short `WIN_HOLD_SEC` celebration), OR `ROUND_DURATION` expires.
- **Bottom `SeatPlate` Metric:** Individual co-op contribution points (`KEY_BONUS`, `UNLOCK_BONUS`, `ASSIST_BONUS`, `EXIT_BONUS`).
- **Final Ranking (1st → Last):** Passed to `RoundResult.from_raw_scores(meta, scores, seat_teams, all_escaped, "Co-op")`: if everyone escapes (`all_escaped = true`), players receive full ranked co-op match points; if time runs out with anyone left behind (`all_escaped = false`), everyone loses one match point under `Co-op` scoring.
- **In-Round Tiebreakers:** Exact contribution ties share rank.

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `ROUND_DURATION` | `Set` | `60.0s` | Total co-op escape time |
| `WIN_HOLD_SEC` | `Set` | `1.1s` | Brief celebration hold once everyone exits |
| `ROOM_INNER_WIDTH` | `Set` | `1520.0 px` | Room interior width |
| `ROOM_INNER_HEIGHT` | `Set` | `720.0 px` | Room interior height |
| `WALL_PAD` | `Set` | `20.0 px` | Outer wall border |
| `ARENA_WIDTH` | `Derived` | `ROOM_INNER_WIDTH + 2.0 * WALL_PAD` | Total arena width (`1560.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `ROOM_INNER_HEIGHT + 2.0 * WALL_PAD` | Total arena height (`760.0 px <= 820.0 px`) |
| `PLAYER_HALF_W` | `Set` | `28.0 px` | Horizontal collision half-width |
| `PLAYER_HEIGHT` | `Set` | `96.0 px` | Vertical body height for shoulder stacking |
| `RUN_SPEED` | `Set` | `350.0 px/s` | Horizontal run speed |
| `GRAVITY` | `Set` | `1650.0 px/s^2` | Downward acceleration |
| `JUMP_VELOCITY` | `Set` | `-640.0 px/s` | Standard jump impulse |
| `STACK_JUMP_MULT` | `Set` | `1.18` | Jump boost when leaping off a teammate's shoulders |
| `PLAT_HEIGHT` | `Set` | `26.0 px` | Platform thickness |
| `LIFT_WIDTH` | `Set` | `180.0 px` | Helper elevator platform width |
| `LIFT_SPEED` | `Set` | `210.0 px/s` | Elevator vertical rise/lower speed |
| `KEY_RADIUS` | `Set` | `28.0 px` | Key pickup radius |
| `DOOR_WIDTH` / `DOOR_HEIGHT` | `Set` | `96.0 px` / `136.0 px` | Exit door footprint |
| `KEY_BONUS` | `Set` | `2` | Contribution points for grabbing the Key |
| `UNLOCK_BONUS` | `Set` | `2` | Contribution points for unlocking the Exit Door |
| `ASSIST_BONUS` | `Set` | `1` | Contribution point when a teammate springs off your shoulders or rides your switch |
| `EXIT_BONUS` | `Set` | `3` | Contribution points for reaching the open Exit Door |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Scales seamlessly from `MIN_PLAYERS` to `MAX_PLAYERS`; with more players, multiple teammates can form taller stacks or operate the lift switch together.
- **Team / Role Markers:** All-together co-op; every character keeps full scale, cast color, and `P1`–`P8` seat tag, plus a floating `"KEY"` icon above the key holder.

---

## 11. Edge Cases

- **Key Holder Leaves:** `_on_seat_leaving()` drops the key back onto the Key Alcove (or at their position) so remaining players can finish cleanly.
- **Last Player Leaves After All Others Exited:** `_on_seat_leaving()` re-checks whether every remaining active seat has exited and immediately triggers the co-op victory hold.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md); emits `coop_ok = false` if any active seat has not exited.
- **Asymmetric Disconnect Override:** `None`.

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** [`ArenaController`](../../scripts/shared/arena_controller.gd), [`GameFx`](../../scripts/shared/game_fx.gd)
- **External Data / Assets:** `None` (procedural side-view puzzle room + [`CharacterRig`](../../scenes/components/character_rig.gd)).

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- One bot positions itself as a boost step below the Key Alcove (or stands on the Lift Switch) while another climbs onto its shoulders to grab the Key and carry it to the Exit Door.
- Once the door is unlocked, bots guide themselves via the platforms and helper lift into the Exit Door through `bot_play()`.

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Crisp `"GOT THE KEY!"`, `"EXIT OPEN!"`, `"TEAM BOOST!"`, and `"EVERYBODY MADE IT!"` callouts and banner, plus exited teammates waving from the exit balcony.

### Game-Specific Pass/Fail Tests
- [ ] **PASS if:** Standing on a teammate's shoulders lets a player reach the Key Alcove, unlock the Exit Door, and finish with `coop_succeeded = true` once all active seats exit.
- [ ] **PASS if:** If the key carrier leaves mid-round, the key remains retrievable and the remaining players can still exit.
