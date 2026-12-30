# #62 Lock It In!

> Status: `playable`  
> Scene: `res://minigames/062_lock_it_in/lock_it_in.tscn`  
> Shared baseline: [_SHARED_RULES.md](_SHARED_RULES.md)

---

## 1. Identity & Intro Card

| Field | Value |
|---|---|
| Catalog `#` | `#62` |
| Title | `Lock It In!` |
| Inspiration | EZ Trivia · `QuestionReview.csv` |
| Players | `2–8` |
| Duration | `ROUND_DURATION` |
| Format | `Free-for-all` |
| Scoring | `Individual` |
| Genre | `Trivia` |
| Intro Objective | `Pick secretly with your stick. One optional wager.` |
| Controls Hint | `STICK/D-PAD: Secret Pick   A: Wager ON   B: Wager OFF` |

*Tiebreaker note:* Simulated head-to-head tie rates are elevated for a sudden-death tiebreaker; recommend removing *Lock It In!* from the sudden-death tiebreaker examples in `docs/architecture/MATCH_RULES.md` (deferred for approval as a shared-doc edit).

---

## 2. View & Arena

- **Camera / View:** `UI-only` fixed poster layout.
- **Arena Geometry:**
  - Centered poster stack of total dimensions `ARENA_WIDTH × ARENA_HEIGHT`:
    - Top (`HEADER_PANEL_HEIGHT`): Category ribbon + question counter + prompt card + draining phase bar.
    - Middle (`CARD_GRID_HEIGHT`): Four directional answer cards arranged in a spatial cross (`UP` top-center, `LEFT` and `RIGHT` middle row, `DOWN` bottom-center). Each card (`CARD_WIDTH × CARD_HEIGHT`) has a procedurally drawn directional triangle badge (never Unicode arrow glyphs) and a single-row portrait tray (`TRAY_COLS × TRAY_ROWS`).
    - Bottom strip (`STATUS_STRIP_HEIGHT`): Fixed seat-order strip showing an identical neutral `"LOCKED"` rubber-stamp cue and each seat's wager token availability (`WAGER READY` / `SPENT`).
- **Surface & Palette:**
  - Background: `Paper (#FBF4E1)`.
  - Answer cards: `Paper` fill with `Navy (#212F3C)` border; directional triangle badges in `Mustard (#E3A73D)` with `Navy` arrow polygons.
  - On `ANSWER_REVEAL`: Correct card flips `Dark Teal (#3D7674)` with `Paper` text and `Mustard` check badge; wrong cards mute to pale `Navy` outline; wager hits flash `Mustard`, wager misses stamp `Red (#D85036)`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Push any cardinal direction (`>= STICK_LOCK_THRESHOLD`) during `PICKING` to set your hidden answer (`UP`, `RIGHT`, `DOWN`, or `LEFT`). Diagonals resolve to the dominant axis (`abs(x) >= abs(y)` → horizontal, else vertical). A held stick or D-pad at the start of a new question must return to neutral (`< STICK_NEUTRAL_THRESHOLD`) before the first directional pick registers. Absolute — pushing the same direction again safely re-confirms it.
- **Action (`A` / `confirm`):** During `PICKING`, sets **Wager ON** for the current question (absolute, never a toggle; requires an unused wager token; pressing `A` again safely keeps Wager ON).
- **Secondary (`B` / `cancel`):** During `PICKING`, sets **Wager OFF** for the current question (absolute, never a toggle; pressing `B` again safely keeps Wager OFF).
- **Secret Input:**
  - **What others see:** Zero change on any of the four answer cards during `PICKING`. Every secret input (`UP`/`RIGHT`/`DOWN`/`LEFT`, `A`, or `B`) triggers the **exact same single-word neutral `"LOCKED"` rubber-stamp pulse** above that seat's plate, with the exact same sound and **identical optional controller rumble** (`INPUT_RUMBLE_WEAK`, `INPUT_RUMBLE_SEC`) regardless of whether a direction, `A`, or `B` was pressed.
  - **Absolute inputs:** Because every input is absolute (never a toggle), any player who is unsure simply presses their desired direction, `A` (Wager ON), or `B` (Wager OFF) again without leaking their state.
  - **When it is revealed:** All directions and armed wagers reveal simultaneously at the start of `PICKS_REVEAL`.

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `CHOOSING` | Question enters `PICKING` | Move: none · Act: push cardinal direction (after neutral return) to set pick; press `A` for Wager ON (if unused); press `B` for Wager OFF · Affect: none · Score: none | Identical neutral `"LOCKED"` stamp pulses on any secret input (`Stick`, `A`, or `B`) | Valid cardinal direction entered → `LOCKED`; or `PICK_WINDOW_SEC` expires → `NO_PICK` |
| `LOCKED` | Valid cardinal direction entered during `PICKING` | Move: none · Act: push any cardinal direction to set/confirm pick; press `A` for Wager ON (if unused); press `B` for Wager OFF · Affect: none · Score: none | Identical neutral `"LOCKED"` stamp pulses on every secret input | `PICK_WINDOW_SEC` expires → `REVEALED` |
| `NO_PICK` | `PICK_WINDOW_SEC` expires without a direction pick | Move: none · Act: none · Affect: none · Score: none (`NO_PICK_POINTS`) | Any armed wager is refunded without penalty | `ANSWER_REVEAL` ends → next question (`CHOOSING`) or Round End |
| `REVEALED` | `PICK_WINDOW_SEC` expires while in `LOCKED` | Move: none · Act: none · Affect: none · Score: receives `CORRECT_POINTS`, `WRONG_POINTS`, `WAGER_HIT_POINTS`, or `WAGER_MISS_POINTS` on `ANSWER_REVEAL` | Portrait + `P#` tag stamps into chosen answer card's `TRAY_COLS × TRAY_ROWS` tray (plus `"WAGER!"` stamp if armed); spends wager token if armed | `ANSWER_REVEAL` ends → next question (`CHOOSING`) or Round End |

---

## 5. Objects

### UI Elements Table
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| **Category Ribbon** | Current question category + question counter | Each new question starts (`PICKING`) | Always visible during question |
| **Question Card** | Prompt text + draining phase progress bar | Each new question starts; bar drains through `PICKING` | Always visible during question |
| **Answer Card (`UP`/`RIGHT`/`DOWN`/`LEFT`)** | Drawn directional triangle + shuffled answer text + single-row portrait tray (`TRAY_COLS × TRAY_ROWS`) | Flips `Dark Teal` (correct) or muted (wrong) on `ANSWER_REVEAL` | Always visible; correctness hidden until `ANSWER_REVEAL` |
| **Seat Secret-Input Cue** | Single-word neutral `"LOCKED"` stamp above bottom `SeatPlate` | Pulses identically on any secret input (`Stick`, `A`, or `B`); resets each question | Hidden until first secret input on current question |
| **Wager Token Icon** | `"WAGER READY"` or `"SPENT"` badge on seat strip | Changes to `"SPENT"` after `ANSWER_REVEAL` if wager was used; pulses at `WAGER_REMINDER_HZ` on final question if unused | Active-question armed state hidden until `PICKS_REVEAL` |
| **Revealed Portrait + Wager Stamp** | Seat mini `CharacterRig` + `P#` tag (+ tilted `"WAGER!"` badge if armed) inside chosen Answer Card | Stamps in on `PICKS_REVEAL`; plays win/loss pose on `ANSWER_REVEAL` | Hidden until `PICKS_REVEAL` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** All seats start in `CHOOSING` with score `INITIAL_SCORE` and `WAGERS_PER_ROUND` wager token available. No arena avatars spawn; mini [`CharacterRig`](../../scenes/components/character_rig.gd) portraits appear inside answer cards on `PICKS_REVEAL`.
- **Player Respawn:** `None` (no eliminations; all seats reset to `CHOOSING` at the start of each question while preserving score and wager token status).
- **Object / Hazard Spawns (Question Draw):** On setup, `TriviaBank` filters `data/trivia_questions.json` to text-only entries (`visual == ""`, prompt `<= MAX_PROMPT_CHARS`, all four answers `<= MAX_ANSWER_CHARS`), draws `QUESTIONS_PER_ROUND` questions from strictly distinct categories using `rng` (skipping IDs recorded in `TriviaBank`'s session history, while resetting history on exact same-seed replay), and shuffles the four options uniformly across `UP`, `RIGHT`, `DOWN`, `LEFT`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `PICKING` | `PICK_WINDOW_SEC` | Cardinal Stick/D-Pad (after neutral return), `A` (Wager ON), `B` (Wager OFF) | Category, prompt, and four directional cards display; every secret input triggers the exact same neutral `"LOCKED"` cue and identical optional rumble | `PICKS_REVEAL` |
| `PICKS_REVEAL` | `PICKS_REVEAL_SEC` | None | Inputs lock; all locked seats stamp portraits and any `"WAGER!"` badges into their chosen card's single-row tray | `ANSWER_REVEAL` |
| `ANSWER_REVEAL` | `ANSWER_REVEAL_SEC` | None | Correct card flips `Dark Teal`; points apply (`CORRECT_POINTS` / `WRONG_POINTS` / `WAGER_HIT_POINTS` / `WAGER_MISS_POINTS` / `NO_PICK_POINTS`); rigs react and rising score callouts spawn | Next question `PICKING`, or Round End after `QUESTIONS_PER_ROUND` |

- **Escalation:** On the final question, seats with an unused wager token see a gentle `Mustard` pulse (`WAGER_REMINDER_HZ`) on their token icon; difficulty steps from `Easy` → `Easy/Medium` → `Medium` across the sequence when available.
- **Anti-Stall Rule:** Fixed phase clocks advance automatically regardless of how many seats locked in.

---

## 8. Round End Conditions & Final Ranking

- **Round End Triggers:** `ANSWER_REVEAL` finishes on the final question (`ROUND_DURATION` expires).
- **Bottom `SeatPlate` Metric:** `Score` (cumulative trivia points, down to `MIN_POSSIBLE_SCORE`).
- **Final Ranking (1st → Last):** Descending by cumulative trivia score.
- **In-Round Tiebreakers:** Share ties (equal scores share rank and receive the higher rank's match points via [`RoundResult`](../../scripts/core/round_result.gd) using explicit `Individual` scoring).

---

## 9. Tuning Numbers

| Constant | Type | Value / Formula | Notes |
|---|---|---|---|
| `MIN_PLAYERS` / `MAX_PLAYERS` | `Set` | `2` / `8` | Supported headcount bounds |
| `QUESTIONS_PER_ROUND` | `Set` | `3` | Distinct-category questions per round |
| `PICK_WINDOW_SEC` | `Set` | `8.0s` | Secret picking & wager window (covers 98.7% of eligible questions at 238 WPM) |
| `PICKS_REVEAL_SEC` | `Set` | `1.0s` | Room picks & wager reveal beat |
| `ANSWER_REVEAL_SEC` | `Set` | `1.0s` | Correct answer & score delta beat |
| `QUESTION_DURATION` | `Derived` | `PICK_WINDOW_SEC + PICKS_REVEAL_SEC + ANSWER_REVEAL_SEC` | Total duration per question (`10.0s`) |
| `ROUND_DURATION` | `Derived` | `QUESTIONS_PER_ROUND * QUESTION_DURATION` | Total round length (`30.0s`) |
| `HEADER_PANEL_HEIGHT` | `Set` | `140.0 px` | Category ribbon + question card height |
| `CARD_COLS` | `Set` | `2` | Side-by-side width of the middle row (`LEFT` + `RIGHT`) |
| `CARD_WIDTH` | `Set` | `780.0 px` | Width of each directional answer card |
| `CARD_H_GAP` | `Set` | `40.0 px` | Horizontal gap between `LEFT` and `RIGHT` cards |
| `CARD_ROWS` | `Set` | `3` | Cross rows (`UP`, `LEFT/RIGHT`, `DOWN`) |
| `CARD_HEIGHT` | `Set` | `154.0 px` | Height of each directional answer card |
| `CARD_V_GAP` | `Set` | `14.0 px` | Vertical gap between cross rows |
| `CARD_V_GAP_COUNT` | `Set` | `2` | Gaps between the three cross rows |
| `CARD_GRID_HEIGHT` | `Derived` | `CARD_ROWS * CARD_HEIGHT + CARD_V_GAP_COUNT * CARD_V_GAP` | Four directional answer cards height (`490.0 px`) |
| `STATUS_STRIP_HEIGHT` | `Set` | `90.0 px` | Per-seat neutral cue & wager-token strip |
| `PANEL_GAP` | `Set` | `20.0 px` | Vertical gap between UI bands |
| `PANEL_GAP_COUNT` | `Set` | `2` | Gaps between header, card grid, and status strip |
| `ARENA_WIDTH` | `Derived` | `CARD_COLS * CARD_WIDTH + CARD_H_GAP` | Total UI poster stack width (`1600.0 px <= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `HEADER_PANEL_HEIGHT + CARD_GRID_HEIGHT + STATUS_STRIP_HEIGHT + PANEL_GAP_COUNT * PANEL_GAP` | Total UI layout height (`760.0 px <= 820.0 px`) |
| `STICK_LOCK_THRESHOLD` | `Set` | `0.55` | Minimum axis magnitude to register a pick |
| `STICK_NEUTRAL_THRESHOLD` | `Set` | `0.25` | Magnitude below which a held stick/D-pad clears its neutral gate on a new question |
| `INPUT_RUMBLE_WEAK` / `SEC` | `Set` | `0.30` / `0.07s` | Identical optional rumble for direction, `A`, and `B` (never leaks wager state) |
| `WAGER_REMINDER_HZ` | `Set` | `2.0 Hz` | Final-question unused wager pulse (`<= 3.0 Hz`) |
| `INITIAL_SCORE` | `Set` | `0` | Starting score per seat |
| `WAGERS_PER_ROUND` | `Set` | `1` | Optional wager tokens per seat per round |
| `CORRECT_POINTS` | `Set` | `+1` | Standard correct answer |
| `WRONG_POINTS` | `Set` | `0` | Standard wrong answer |
| `NO_PICK_POINTS` | `Set` | `0` | No direction entered before `PICK_WINDOW_SEC` |
| `WAGER_HIT_POINTS` | `Set` | `+2` | Correct answer with armed wager |
| `WAGER_MISS_POINTS` | `Set` | `-1` | Wrong answer with armed wager |
| `MIN_POSSIBLE_SCORE` | `Derived` | `INITIAL_SCORE + WAGERS_PER_ROUND * WAGER_MISS_POINTS` | Lowest possible score (`-1`) |
| `MAX_PROMPT_CHARS` | `Set` | `90` | Text filter cap for 10-foot TV readability |
| `MAX_ANSWER_CHARS` | `Set` | `34` | Text filter cap for crisp answer cards |
| `TRAY_COLS` / `TRAY_ROWS` | `Set` | `8` / `1` | Single-row portrait tray inside each cross card (`8 * 1 >= MAX_PLAYERS`) |
| `BOT_LOCK_TIME_MIN` / `MAX` | `Set` | `1.6s` / `6.4s` | Seeded lock delay window for bots |
| `BOT_BASE_ACCURACY` | `Set` | `0.62` | Seeded probability bot picks correct option |
| `BOT_WAGER_CHANCE` | `Set` | `0.40` | Per-question chance an unwagered bot arms wager |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Each answer card's single-row portrait tray uses `TRAY_COLS × TRAY_ROWS` so all `MAX_PLAYERS` seats fit inside one card without overlap or vertical clipping.
- **Team / Role Markers:** Free-for-all—each revealed portrait carries its character ink and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Events:** All seats lock and reveal simultaneously at `PICK_WINDOW_SEC`; changing a direction or pressing `A`/`B` on the final tick before `PICK_WINDOW_SEC` updates the pick cleanly. Diagonal stick or D-pad input resolves to the dominant axis (`abs(x) >= abs(y)` → horizontal, else vertical) only when `>= STICK_LOCK_THRESHOLD`. Pressing both `A` and `B` on the same tick prefers `A` deterministically.
- **Held Stick Across Questions:** Any seat holding a direction when a new question starts must first return below `STICK_NEUTRAL_THRESHOLD` before its next push registers a pick.
- **Wager Armed Without a Direction Pick:** Treated as `NO_PICK` (`NO_PICK_POINTS`) and refunds the wager token rather than penalizing an unmade pick.
- **Repeated `A` or `B` Presses:** Pressing `A` multiple times keeps Wager ON; pressing `B` multiple times keeps Wager OFF; every press emits the exact same neutral `"LOCKED"` cue and identical optional rumble so repeated presses leak nothing.
- **Negative Final Score:** `RoundResult` ranks raw floats directly so `MIN_POSSIBLE_SCORE` ranks strictly below `INITIAL_SCORE`.
- **Insufficient Distinct Categories:** Falls back to any unused eligible question (and resets `TriviaBank` history if the entire eligible bank is exhausted) so setup never fails.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (inputs during `PICKS_REVEAL` / `ANSWER_REVEAL` are ignored).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):**
  - `scripts/shared/phase_timer.gd` (repeating phase clock shared with *Split the Bill!*).
  - `scripts/shared/secret_choice.gd` (per-seat secret store, identical neutral cue/rumble, and dominant-axis cardinal input with neutral-return gate).
  - `scripts/shared/trivia_bank.gd` (seeded category-distinct question drawer with session history reusable across trivia/prompt rounds).
- **External Data / Assets:** `data/trivia_questions.json` imported via `tools/import_trivia.py` from `killjoy00/EZTrivia` (`QuestionReview.csv`, columns: `id`, `category`, `difficulty`, `prompt`, `visual`, `answer_a..d`, `correct_answer`, `explanation`), filtered to `visual == ""`, `len(prompt) <= MAX_PROMPT_CHARS`, and all four answers `<= MAX_ANSWER_CHARS`.

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- Bots ignore default `BotBrain` inputs and decide picks directly from `rng` in game code.
- At the start of each `PICKING` phase, each bot draws a lock time uniformly in `BOT_LOCK_TIME_MIN..BOT_LOCK_TIME_MAX`.
- At its lock time, the bot picks the correct direction with probability `BOT_BASE_ACCURACY`, otherwise chooses uniformly among the wrong directions.
- If the bot still holds an unused wager token, it sets Wager ON with probability `BOT_WAGER_CHANCE` (or unconditionally on the final question if not tied for or holding first place).

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Identical single-word neutral `"LOCKED"` rubber-stamp cue pulses above the seat plate on any secret input (`Stick`, `A`, or `B`) with zero answer-card highlight during `PICKING`.
- Mini portrait + tilted `Mustard` `"WAGER!"` stamps punch into chosen cards' `TRAY_COLS × TRAY_ROWS` trays at `PICKS_REVEAL`.
- Correct card flips `Dark Teal` with `Mustard` accent border; rising score-delta callouts (`CORRECT_POINTS`, `WAGER_HIT_POINTS`, `WAGER_MISS_POINTS`) float above `SeatPlate`s on `ANSWER_REVEAL`.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every round draws `QUESTIONS_PER_ROUND` text-only questions (`visual == ""`) from distinct categories, with prompt `<= MAX_PROMPT_CHARS`, answers `<= MAX_ANSWER_CHARS`, and shuffled directional slots.
- [ ] **PASS if:** Entering any cardinal direction, pressing `A` (Wager ON), or pressing `B` (Wager OFF) during `PICKING` produces zero visual change on any answer card and triggers the exact same single-word `"LOCKED"` seat cue and identical optional rumble.
- [ ] **PASS if:** Holding a stick across a question transition does not lock an answer until the stick returns below `STICK_NEUTRAL_THRESHOLD`; diagonal stick pushes lock only the dominant axis.
- [ ] **PASS if:** Pressing `A` twice leaves Wager ON, and pressing `B` twice leaves Wager OFF (strictly absolute, never toggling).
- [ ] **PASS if:** Arming a wager with no direction picked refunds the token and awards `NO_PICK_POINTS`; arming with a locked pick awards `WAGER_HIT_POINTS` on hit or `WAGER_MISS_POINTS` on miss and prevents wagering on later questions.
- [ ] **PASS if:** When all `MAX_PLAYERS` seats pick the same answer card, every mini portrait and `P1`–`P8` tag renders cleanly inside `TRAY_COLS × TRAY_ROWS` with no clipping at `1920x1080` and `1280x720`.
- [ ] **PASS if:** A seat finishing at `MIN_POSSIBLE_SCORE` ranks strictly below `INITIAL_SCORE`, and tied scores share the same rank in `RoundResult`.
