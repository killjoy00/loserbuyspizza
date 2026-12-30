# #62 Lock It In!

> Status: `planned`  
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
| Controls Hint | `STICK/D-PAD: Secret Pick (▲ ► ▼ ◄)   A: Wager ON   B: Wager OFF` |

---

## 2. View & Arena

- **Camera / View:** `UI-only` fixed poster layout.
- **Arena Geometry:**
  - Centered poster stack of total dimensions `ARENA_WIDTH × ARENA_HEIGHT`:
    - Top: Category ribbon + Question card (`HEADER_PANEL_HEIGHT`) + phase bar.
    - Middle: Four directional answer cards (`UP ▲`, `RIGHT ►`, `DOWN ▼`, `LEFT ◄`) inside `CARD_GRID_HEIGHT`, each with a crisp directional badge and reserved portrait tray (`TRAY_COLS × TRAY_ROWS`).
    - Bottom strip (`STATUS_STRIP_HEIGHT`): Per-seat neutral input-cue stamp and wager token availability (`WAGER READY` / `SPENT`).
- **Surface & Palette:**
  - Background: `Paper (#FBF4E1)`.
  - Answer cards: `Paper` fill with `Navy (#212F3C)` border; directional glyph badges in `Mustard (#E3A73D)`.
  - On `ANSWER_REVEAL`: Correct card flips `Dark Teal (#3D7674)` with `Paper` text and `Mustard` check; wrong cards mute to pale `Navy` outline; wager hits flash `Mustard`, wager misses stamp `Red (#D85036)`.

---

## 3. Controls & Input

- **Primary (Stick / D-Pad):** Push any cardinal direction (`>= STICK_LOCK_THRESHOLD`) during `PICKING` to set your hidden answer (`UP`, `RIGHT`, `DOWN`, or `LEFT`). Absolute — pushing the same direction again safely re-confirms it.
- **Action (`A`):** During `PICKING`, sets **Wager ON** for the current question (absolute, never a toggle; requires an unused wager token; pressing `A` again safely keeps Wager ON).
- **Secondary (`B`):** During `PICKING`, sets **Wager OFF** for the current question (absolute, never a toggle; pressing `B` again safely keeps Wager OFF).
- **Secret Input:**
  - **What others see:** Zero change on any of the four answer cards during `PICKING`. Every secret input (`UP`/`RIGHT`/`DOWN`/`LEFT`, `A`, or `B`) triggers the **exact same neutral on-screen cue** (a brief rubber-stamp pulse on that seat's `"INPUT"` / `"LOCKED"` badge above their plate), regardless of whether they changed direction or turned their wager on/off.
  - **Absolute inputs & optional rumble:** Because every input is absolute (never a toggle), any player who is unsure simply presses their desired direction, `A` (Wager ON), or `B` (Wager OFF) again. On gamepads with rumble enabled, optional per-controller pulses add extra confirmation (`LOCK_RUMBLE_WEAK`, `WAGER_ON_RUMBLE_STRONG`, `WAGER_OFF_RUMBLE_WEAK`).
  - **When it is revealed:** All directions and armed wagers reveal simultaneously at the start of `PICKS_REVEAL`.

---

## 4. Player States

| State | Entry Trigger | Can Do (Move / Act / Affect Others / Score) | Can Happen To Them | Exit Trigger |
|---|---|---|---|---|
| `CHOOSING` | Question enters `PICKING` | Move: none · Act: push cardinal direction to set pick; press `A` for Wager ON (if unused); press `B` for Wager OFF · Affect: none · Score: none | Neutral on-screen cue pulses on any secret input | Valid cardinal direction entered → `LOCKED`; or `PICK_WINDOW_SEC` expires → `NO_PICK` |
| `LOCKED` | Valid cardinal direction entered during `PICKING` | Move: none · Act: push any cardinal direction to set/confirm pick; press `A` for Wager ON (if unused); press `B` for Wager OFF · Affect: none · Score: none | Neutral `"LOCKED"` stamp pulses identically on every secret input | `PICK_WINDOW_SEC` expires → `REVEALED` |
| `NO_PICK` | `PICK_WINDOW_SEC` expires without a direction pick | Move: none · Act: none · Affect: none · Score: none (`NO_PICK_POINTS`) | Any armed wager is refunded without penalty | `ANSWER_REVEAL` ends → next question (`CHOOSING`) or Round End |
| `REVEALED` | `PICK_WINDOW_SEC` expires while in `LOCKED` | Move: none · Act: none · Affect: none · Score: receives `CORRECT_POINTS`, `WRONG_POINTS`, `WAGER_HIT_POINTS`, or `WAGER_MISS_POINTS` on `ANSWER_REVEAL` | Portrait + `P#` tag stamps onto chosen answer card (plus `WAGER!` stamp if armed); spends wager token if armed | `ANSWER_REVEAL` ends → next question (`CHOOSING`) or Round End |

---

## 5. Objects

### UI Elements Table
| Element | Shows | Changes When | Hidden Until |
|---|---|---|---|
| **Category Ribbon** | Current question category + question counter | Each new question starts (`PICKING`) | Always visible during question |
| **Question Card** | Prompt text + phase progress bar | Each new question starts; bar drains through `PICKING` | Always visible during question |
| **Answer Card (`UP`/`RIGHT`/`DOWN`/`LEFT`)** | Directional glyph + shuffled answer text + portrait tray | Flips `Dark Teal` (correct) or muted (wrong) on `ANSWER_REVEAL` | Always visible; correctness hidden until `ANSWER_REVEAL` |
| **Seat Secret-Input Cue** | Neutral `"LOCKED"` / input-pulse stamp above bottom `SeatPlate` | Pulses identically on any secret input (`Stick`, `A`, or `B`); resets each question | Hidden until first secret input on current question |
| **Wager Token Icon** | `"WAGER READY"` or `"SPENT"` badge on seat strip | Changes to `"SPENT"` after `ANSWER_REVEAL` if wager was used; pulses at `WAGER_REMINDER_HZ` on final question if unused | Active-question armed state hidden until `PICKS_REVEAL` |
| **Revealed Portrait + Wager Stamp** | Seat mini `CharacterRig` + `P#` tag (+ tilted `"WAGER!"` badge if armed) inside chosen Answer Card | Stamps in on `PICKS_REVEAL`; plays win/loss pose on `ANSWER_REVEAL` | Hidden until `PICKS_REVEAL` |

---

## 6. Spawns & Respawns

- **Initial Roles:** `None` (symmetric free-for-all).
- **Initial Player Spawns:** All seats start in `CHOOSING` with score `INITIAL_SCORE` and `WAGERS_PER_ROUND` wager token available. No arena avatars spawn; mini [`CharacterRig`](../../scenes/components/character_rig.gd) portraits appear inside answer cards on `PICKS_REVEAL`.
- **Player Respawn:** `None` (no eliminations; all seats reset to `CHOOSING` at the start of each question while preserving score and wager token status).
- **Object / Hazard Spawns (Question Draw):** On setup, filter `data/trivia_questions.json` to text-only entries (`visual == ""`, prompt `<= MAX_PROMPT_CHARS`, all four answers `<= MAX_ANSWER_CHARS`), draw `QUESTIONS_PER_ROUND` questions from strictly distinct categories using the round seed (avoiding IDs played earlier in the session), and shuffle the four options uniformly across `UP`, `RIGHT`, `DOWN`, `LEFT`.

---

## 7. Core Loop, Phases & Escalation

| Phase | Duration | Inputs Allowed | What Happens | Next Phase |
|---|---|---|---|---|
| `PICKING` | `PICK_WINDOW_SEC` | Cardinal Stick/D-Pad (set pick), `A` (Wager ON), `B` (Wager OFF) | Category, prompt, and four directional cards display; every secret input triggers the same neutral seat cue (plus optional rumble) | `PICKS_REVEAL` |
| `PICKS_REVEAL` | `PICKS_REVEAL_SEC` | None | Inputs lock; all locked seats stamp portraits and any `"WAGER!"` badges onto their chosen cards | `ANSWER_REVEAL` |
| `ANSWER_REVEAL` | `ANSWER_REVEAL_SEC` | None | Correct card flips `Dark Teal`; points apply (`CORRECT_POINTS` / `WRONG_POINTS` / `WAGER_HIT_POINTS` / `WAGER_MISS_POINTS` / `NO_PICK_POINTS`); rigs react | Next question `PICKING`, or Round End after `QUESTIONS_PER_ROUND` |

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
| `PICK_WINDOW_SEC` | `Set` | `8.0s` | Secret picking & wager window |
| `PICKS_REVEAL_SEC` | `Set` | `1.0s` | Room picks & wager reveal beat |
| `ANSWER_REVEAL_SEC` | `Set` | `1.0s` | Correct answer & score delta beat |
| `QUESTION_DURATION` | `Derived` | `PICK_WINDOW_SEC + PICKS_REVEAL_SEC + ANSWER_REVEAL_SEC` | Total duration per question (`10.0s`) |
| `ROUND_DURATION` | `Derived` | `QUESTIONS_PER_ROUND * QUESTION_DURATION` | Total round length (`30.0s`) |
| `HEADER_PANEL_HEIGHT` | `Set` | `140.0 px` | Category ribbon + question card height |
| `CARD_GRID_HEIGHT` | `Set` | `490.0 px` | Four directional answer cards height |
| `STATUS_STRIP_HEIGHT` | `Set` | `90.0 px` | Per-seat neutral cue & wager-token strip |
| `PANEL_GAP` | `Set` | `20.0 px` | Vertical gap between UI bands |
| `PANEL_GAP_COUNT` | `Set` | `2` | Gaps between header, card grid, and status strip |
| `ARENA_WIDTH` | `Derived` | `1600.0 px` | Fixed UI poster stack width (`<= 1728.0 px`) |
| `ARENA_HEIGHT` | `Derived` | `HEADER_PANEL_HEIGHT + CARD_GRID_HEIGHT + STATUS_STRIP_HEIGHT + PANEL_GAP_COUNT * PANEL_GAP` | Total UI layout height (`760.0 px <= 820.0 px`) |
| `STICK_LOCK_THRESHOLD` | `Set` | `0.55` | Minimum axis magnitude to register a pick |
| `LOCK_RUMBLE_WEAK` / `SEC` | `Set` | `0.35` / `0.07s` | Optional direction-lock rumble pulse |
| `WAGER_ON_RUMBLE_STRONG` / `PULSE_SEC` / `GAP_SEC` | `Set` | `0.75` / `0.09s` / `0.07s` | Optional double-pulse when `A` sets Wager ON |
| `WAGER_OFF_RUMBLE_WEAK` / `PULSE_SEC` | `Set` | `0.25` / `0.12s` | Optional soft pulse when `B` sets Wager OFF |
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
| `TRAY_COLS` / `TRAY_ROWS` | `Set` | `4` / `2` | Portrait wrap grid (`TRAY_COLS * TRAY_ROWS >= MAX_PLAYERS`) |
| `BOT_LOCK_TIME_MIN` / `MAX` | `Set` | `1.6s` / `6.4s` | Seeded lock delay window for bots |
| `BOT_BASE_ACCURACY` | `Set` | `0.62` | Seeded probability bot picks correct option |
| `BOT_WAGER_CHANCE` | `Set` | `0.40` | Per-question chance an unwagered bot arms wager |

---

## 10. Player-Count Scaling & Team Readability

- **Headcount Scaling:** Each answer card's portrait tray uses a `TRAY_COLS × TRAY_ROWS` grid so all `MAX_PLAYERS` seats fit inside one card without overlap.
- **Team / Role Markers:** Free-for-all—each revealed portrait carries its character ink and `P1`–`P8` seat tag.

---

## 11. Edge Cases

- **Simultaneous Events:** All seats lock and reveal simultaneously at `PICK_WINDOW_SEC`; changing a direction or pressing `A`/`B` on the final tick before `PICK_WINDOW_SEC` updates the pick cleanly. Diagonal stick input resolves to dominant axis (`abs(x) >= abs(y)` → horizontal, else vertical) only when `>= STICK_LOCK_THRESHOLD`.
- **Wager Armed Without a Direction Pick:** Treated as `NO_PICK` (`NO_PICK_POINTS`) and refunds the wager token rather than penalizing an unmade pick.
- **Repeated `A` or `B` Presses:** Pressing `A` multiple times keeps Wager ON; pressing `B` multiple times keeps Wager OFF; both emit the exact same neutral seat cue so repeated presses leak nothing.
- **Negative Final Score:** `RoundResult` ranks raw floats directly so `MIN_POSSIBLE_SCORE` ranks strictly below `INITIAL_SCORE`.
- **Insufficient Distinct Categories:** Falls back to any unused eligible question so setup never fails.
- **Timer Expiring Mid-Action:** Inherits [_SHARED_RULES.md](_SHARED_RULES.md) (inputs during `PICKS_REVEAL` / `ANSWER_REVEAL` are ignored).
- **Asymmetric Disconnect Override:** `None` (inherits [_SHARED_RULES.md](_SHARED_RULES.md)).

---

## 12. Shared Kits & Data

- **Shared Kits (`scripts/shared/`):** `scripts/shared/trivia_bank.gd` (seeded category-distinct question drawer reusable across trivia/prompt rounds).
- **External Data / Assets:** `data/trivia_questions.json` imported from `killjoy00/EZTrivia` (`QuestionReview.csv`, columns: `id`, `category`, `difficulty`, `prompt`, `visual`, `answer_a..d`, `correct_answer`, `explanation`), filtered to `visual == ""`, `len(prompt) <= MAX_PROMPT_CHARS`, and all four answers `<= MAX_ANSWER_CHARS`.

---

## 13. Bots

*Bots are **seeded; same seed, same behavior.***

- At the start of each `PICKING` phase, each bot draws a lock time uniformly in `BOT_LOCK_TIME_MIN..BOT_LOCK_TIME_MAX`.
- At its lock time, the bot picks the correct direction with probability `BOT_BASE_ACCURACY`, otherwise chooses uniformly among the wrong directions.
- If the bot still holds an unused wager token, it sets Wager ON with probability `BOT_WAGER_CHANCE` (or unconditionally on the final question if not tied for or holding first place).

---

## 14. Visual Feedback & Pass/Fail Tests

### Visual Feedback
- Identical neutral rubber-stamp cue pulses above the seat plate on any secret input (`Stick`, `A`, or `B`) with zero answer-card highlight during `PICKING`.
- Portrait + tilted `Mustard` `"WAGER!"` stamps punch onto chosen cards at `PICKS_REVEAL`.
- Correct card flips `Dark Teal` with `Mustard` cutout burst behind winning portraits; rising score-delta callouts (`CORRECT_POINTS`, `WAGER_HIT_POINTS`, `WAGER_MISS_POINTS`) above `SeatPlate`s on `ANSWER_REVEAL`.

### Game-Specific Pass/Fail Tests
*(In addition to the standard tests in [_SHARED_RULES.md](_SHARED_RULES.md).)*

- [ ] **PASS if:** Every round draws `QUESTIONS_PER_ROUND` text-only questions (`visual == ""`) from distinct categories, with prompt `<= MAX_PROMPT_CHARS`, answers `<= MAX_ANSWER_CHARS`, and shuffled directional slots.
- [ ] **PASS if:** Entering any cardinal direction, pressing `A` (Wager ON), or pressing `B` (Wager OFF) during `PICKING` produces zero visual change on any answer card and triggers the exact same neutral on-screen seat cue.
- [ ] **PASS if:** Pressing `A` twice leaves Wager ON, and pressing `B` twice leaves Wager OFF (strictly absolute, never toggling).
- [ ] **PASS if:** Changing a direction before `PICK_WINDOW_SEC` updates the final revealed choice without leaking the previous direction.
- [ ] **PASS if:** Arming a wager with no direction picked refunds the token and awards `NO_PICK_POINTS`; arming with a locked pick awards `WAGER_HIT_POINTS` on hit or `WAGER_MISS_POINTS` on miss and prevents wagering on later questions.
- [ ] **PASS if:** When all `MAX_PLAYERS` seats pick the same answer card, every mini portrait and `P1`–`P8` tag renders cleanly inside `TRAY_COLS × TRAY_ROWS` with no clipping.
- [ ] **PASS if:** A seat finishing at `MIN_POSSIBLE_SCORE` ranks strictly below `INITIAL_SCORE`, and tied scores share the same rank in `RoundResult`.

---

## Review Notes (Open, Not Applied)

*Suggestions from the pre-game-#2 review. Nothing here is part of the spec until it is moved into a section above.*

*From reading the spec unless marked as measured. Replacement values are untested.*

**Secrecy leaks**

- **The badge leaks.** `"INPUT"` versus `"LOCKED"` shows the room whether a direction has been picked. Use one word for every input.
- **Rumble probably leaks too.** Wager ON is a strong double buzz and Wager OFF is a soft single one, which people on the same couch may hear. Make them identical.

**Input**

- **A held stick locks an answer** the moment a new question appears. Require a return to neutral before accepting the first pick.
- **Diagonals fire two directions** through `InputRouter.is_dir_just_pressed()`. Section 11 asks for the dominant axis, so the game (or a shared helper) has to resolve it.

**Layout**

- **Portrait trays do not fit.** Four cards in a cross inside `CARD_GRID_HEIGHT` get about `150 px` of height each. Use an `8 x 1` tray instead of `4 x 2`.
- **`▲ ► ▼ ◄` are not in the Barlow font** and show as boxes in the web build. Draw them as triangles.
- `ARENA_WIDTH` is marked `Derived` but holds a plain number.

**Timing and data**

- **`PICK_WINDOW_SEC` of `8.0s` is long enough (measured).** At [238 words per minute](https://www.sciencedirect.com/science/article/abs/pii/S0749596X19300786), `1.3%` of the `3,761` eligible EZTrivia questions take longer than that to read.
- **"Unused questions" needs somewhere to live.** Nothing currently remembers used question IDs between rounds.
- **It is a weak sudden-death tiebreaker (simulated).** Two players tied `19%` to `29%` of the time, and `MATCH_RULES.md` lists this game as a tiebreaker.

**Before building**

- `data/minigames.json` still has the generic controls hint for this game. Copy the one from Section 1, minus the arrows, and add `"intro_objective"`.
