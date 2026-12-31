# Shared Rules (Applies to All 104 Minigames)

These rules apply uniformly across every minigame unless a specific game definition declares an explicit asymmetric override. Individual game specs do not repeat them.

## 1. Interface & HUD Margins

- Virtual resolution is `1920x1080` (`canvas_items` stretch, `keep` aspect; tested at `1280x720`).
- `GameplayHost` renders all HUD chrome (top-center stopwatch, upper-left red intro ribbon, fixed-order bottom `SeatPlate` bar) on its own dedicated `CanvasLayer` so world `z_index` layers can never draw over HUD elements. Upper right stays clear.
- **START is reserved for pause.** `GameplayHost` freezes the whole round, so games never bind START. Run every timer from the `delta` passed to `_on_minigame_tick()`: `get_tree().create_timer()` keeps counting while paused.
- Every minigame frames its entire arena (including outer walls) inside `ArenaController.playable_rect(viewport)`, which reserves margins of **`110px` from top** and **`150px` from bottom** (`820px` playable height at `1920x1080`, uniformly scaled to `546.7px` at `1280x720`).

## 2. 12% Minimum Sprite Height & Readability

- Measured from the top of the core silhouette to the feet in a neutral pose (excluding the `P1`–`P8` seat tag), every **controllable arena character** must stay **at least 12% of viewport height** (`>= 130px` at 1080p, `>= 87px` at 720p), even at the back of an isometric arena.
- HUD and UI-only portraits (e.g., `SeatPlate` icons, trivia reveal stamps, standings thumbnails) are exempt from the 12% rule.
- Every character uses [`CharacterRig`](../../scenes/components/character_rig.gd) with its thin cream edge outside its heavy navy contour so `Vex` reads on navy, `Chill` reads on paper, and all characters stay traceable across blasts and walls.
- **No text under `20` px on the 1920x1080 canvas.** Valve's Steam Deck check wants every character at least 9 px tall at 1280x800, and that is where this font lands. `tools/tests/text_size.gd` plays every game and opens every screen looking for smaller.

## 3. Non-Overlapping Z-Index Bands

Every world entity uses strictly separated `z_index` bands so lower grounded characters can never draw over foreground, airborne, or effect layers:

| Band | `z_index` | Use |
|---|---|---|
| Floor | `0` | Background and walkable arena floor |
| Fallen | `10` | Sub-surface / knocked-off / pit entities |
| Characters | `100–299` | Active arena characters, Y-sorted and clamped: `clampi(100 + int(world_y * 0.18), 100, 299)` |
| Foreground | `300` | Perimeter / aiming / foreground props & overlays |
| Airborne | `400` | Jumping, launching, gliding, or splashing-in characters |
| Effects | `500` | Flat cutout bursts, splashes, and rising score callouts. Use [`GameFx`](../../scripts/shared/game_fx.gd), it already sits here |
| HUD | Own `CanvasLayer` | Stopwatch, intro ribbon, bottom `SeatPlate` bar |

## 4. Visual Safety Limit

- **Nothing flashes more than 3 times per second (`<= 3.0 Hz`).** Warning rims, blinking hazards, and countdown strobes must stay at or below `3.0 Hz`.
- Code reads every `*_HZ` constant through `flash_hz()`, which keeps the limit under the DOUBLE SPEED house rule. `tools/check_specs.py` fails otherwise.

## 5. Secret Input Rules

- **Absolute inputs only — never toggles.** Every secret input must always set the same deterministic result (e.g., `A` = ON, `B` = OFF, cardinal direction = specific answer), so a player who isn't sure can safely press it again without accidentally undoing their choice.
- **Identical neutral on-screen cue.** Every secret input triggers the exact same neutral on-screen cue for that seat (no matter what value was entered), confirming receipt without leaking the choice. Per-controller haptic rumble is optional extra confirmation, never a requirement.

## 6. Frame Resolution & Scoring Defaults

- **Same-frame resolution:** Events occurring on the same physics/logic frame all resolve before elimination and ranking are evaluated.
- **Timer expiry:** Scoring stops immediately when the stopwatch hits `0:00`. In-flight projectiles, waves, or mid-fall states do not award points after time-up unless a game explicitly defines a finish-current-flight phase.

## 7. Controller Disconnect & Seat Continuity

- Handled globally by [`InputRouter`](../../scripts/autoload/input_router.gd) and [`SessionManager`](../../scripts/autoload/session_manager.gd).
- Disconnecting a controller leaves its seat slot, character color, and bottom `SeatPlate` position unchanged; reconnecting re-binds to the original seat.
- While disconnected mid-round, the seat receives neutral input (`move = (0, 0)`, no button presses). Timed sub-states must always auto-resolve so a disconnected seat never stalls a round.
- Only games with **asymmetric roles** (e.g., solo role in `One vs. the rest`) specify a disconnect override in their Edge Cases section.
- **Leaving is different: the player is gone.** `MinigameBase.remove_seat()` drops the seat from `active_seats` and the scores, and from `_seat_order`, `_players` (with its `"rig"`) and `_rigs`, so use those names. Anything else a seat owns (projectiles, a held item, the thief or captain role) is cleaned up in `_on_seat_leaving(seat_index)`.
- **Team games finish with `finish_with_team_totals()`**, passing the totals the screen shows. `finish_with_current_scores()` adds up the seats that are left, so a team that lost a player could win on screen and lose the round.
- A round ends early when one player or team is left. If partners share a side in a way `seat_teams` does not say, override `_sides_left()`.

## 8. Match-Level End Conditions & Point Conversion

- Match length, normalized point scales, last-place bill tracking (`STILL YOU.` / `YOUR TURN.`), and finale sudden-death tiebreakers live in [MATCH_RULES.md](../architecture/MATCH_RULES.md) and [`RoundResult`](../../scripts/core/round_result.gd).

## 9. Standard Pass/Fail Tests (Required for Every Game)

Every minigame must pass these baseline tests in addition to its game-specific Pass/Fail tests:

- [ ] **PASS if:** Every round ends cleanly and emits a valid `RoundResult`.
- [ ] **PASS if:** Every active seat receives a valid rank (`1st` through last, with ties handled — or explicit co-op match points).
- [ ] **PASS if:** The game runs without error or layout clipping at both minimum and maximum supported player counts.
- [ ] **PASS if:** The full arena, including outer walls, fits inside `playable_rect` at `1920x1080` and `1280x720` at every player count.
- [ ] **PASS if:** With characters at the 12% minimum height, no wall, prop, or other character fully hides a player.
- [ ] **PASS if:** No player can get permanently stuck in any state (including after disconnect or simultaneous events).
- [ ] **PASS if:** An all-bot match runs from intro peel to round end with zero errors.
- [ ] **PASS if:** Players can leave at any moment and the round still ends with everyone else ranked.

## 10. Bots & House Rules

- Write one bot that plays as well as it can, and return its decision through `bot_play(seat_index, wanted)`. That adds the reaction time, missed presses and slower stick of the easier levels, and counts the bot's presses. `wanted` is a stick (a `Vector2`, or a `float` from -1 to 1), a `bool`, or a `Dictionary` of them. Name any `bool` that is held rather than pressed in the third argument. Do not pass anything else, such as a lane number: the easier levels scale every number like a stick.
- A bot that guesses, as in trivia, scales its chance of being right by `BOT_SKILL[bot_level]`.
- House rules need no work in a game: they act on ticks and sticks in the base class. Read input only through the `get_seat_*` and `is_seat_*` helpers, and time only from `delta`.
