# Architecture — Loser Buys Pizza (Godot 4)

This project is structured to scale cleanly across **all 104 minigames** in [Party-Game-List.html](../design/Party-Game-List.html) while enforcing every visual and couch-playtest constraint from [Loser-Buys-Pizza-Design.md](../design/Loser-Buys-Pizza-Design.md).

## Design Principles for a 104-Game Codebase

1. **Data-driven catalog (`data/minigames.json`)**
   - All 104 games live in one structured registry generated from `docs/design/Party-Game-List.html` via `tools/sync_catalog.py`.
   - Each game records its catalog index (`1..107`; 64, 73 and 74 were merged into other games), slug, display title, supported player counts, duration, format, genre, rule text, scene path, and implementation `status` (`planned`, `prototype`, `playable`).
   - Optional hand-written keys survive a re-sync: `intro_objective` (ribbon text) and `by_count` (a different format or scoring at some player counts, e.g. `{"3": {"format": "Free-for-all", "scoring_mode": "Individual"}}`).
   - Adding a minigame never requires editing core match/menu logic—scaffold it with `tools/new_minigame.py <idx>` and implement its scene.

2. **One Base Contract (`scripts/core/minigame_base.gd`)**
   - Every minigame extends `MinigameBase`.
   - `GameplayHost` (`scenes/screens/gameplay_host.tscn`) owns the shared chrome: intro red ribbon, top-center stopwatch, bottom P1–P8 seat plates in fixed seat order, the pause menu (`scenes/components/pause_menu.gd`), and bot injection.
   - Minigames never build their own HUD or transition logic; they emit `score_changed` / `round_finished` and return a standardized `RoundResult`.
   - Gameplay runs on the physics tick. Draw gameplay randomness from `rng` and cosmetic randomness from `fx_rng`, so an all-bot round replays from the `round_seed` that `GameplayHost` prints.
   - The base class also handles players leaving, house rules, bot levels and the button and movement counts behind the awards. What a game has to do for each is in [_SHARED_RULES.md](../games/_SHARED_RULES.md), sections 4, 7 and 10.
   - Rank by more than the plate score (survival time, secondary tiebreaks) with `finish_with_sort_keys()`.
   - Team games finish with `finish_with_team_totals()`, so a team that lost a player still gets the result on screen.

3. **Shared Gameplay Primitives (`scripts/shared/`)**
   - Across 104 games, mechanics cluster around a handful of shared systems (top-down/isometric movement + knockback, arena framing, bot input stubs, projectiles, hazards).
   - Keep reusable components under `scripts/shared/` so individual minigame scripts stay small (~100–300 lines focused purely on that round's unique twist).
   - `GameFx` does screen shake, spreading rings, rising callouts, score cards and the end-of-round banner, on a layer above the characters. A game makes one with `GameFx.new(fx_rng)`, calls `step(delta)` every tick and adds `shake_offset` to what should shake. Don't write those again inside a game.

4. **One Cast, Every Screen (`scenes/components/character_rig.tscn`)**
   - All 12 characters (`data/characters.json`) render from a single procedural geometric rig with exact production inks, navy contours, thin cream edge, accessories, squash/stretch, and seat tags (`P1`–`P8`).
   - Enforces the 12% minimum viewport height check (`>= 130 px` at 1080p, `>= 87 px` at 720p).

5. **Stable 8-Seat Local Input (`scripts/autoload/input_router.gd`)**
   - Supports up to 8 physical gamepads (designed for SteamOS / docked Steam Deck + Steam Input, avoiding Windows XInput's 4-pad ceiling), plus 2 keyboard dev slots (`WASD + Space` and `Arrows + Enter`) and simulated bot seats for solo 4p/8p testing.
   - Controller disconnect/reconnect preserves seat index (`P1`–`P8`), character pick, and bottom plate position. The lobby waits for a missing pad, and any joined pad can press `Y` to free that seat.

## Folder Map

```text
assets/
  fonts/          BarlowCondensed_700Bold.ttf + OFL.txt
  shaders/        screen_print.gdshader (halftone + subtle paper grain)
data/
  characters.json All 12 cast definitions from the visual design guide
  minigames.json  Registry of all 104 minigames (generated from Party-Game-List.html)
docs/
  architecture/   ARCHITECTURE.md & MATCH_RULES.md
  design/         Visual design guide, 7 reference PNGs, HTML catalog (.gdignore hides docs/ from Godot)
minigames/
  _template/      Copy-ready MinigameBase starter scene + script
  _sandbox/       Playable fallback stub round for testing any planned game in the loop
  NNN_slug/       One isolated folder per implemented minigame (001..107)
scenes/
  main.tscn       Root viewport, active screen slot, and stamp/peel transition overlay
  components/     Reusable visual widgets (CharacterRig, SeatPlate, PizzaWheel, ScreenTransition)
  screens/        Title, Join, PlayerSelect, GameplayHost, Standings, RoundPick, Finale, MinigamePicker, Settings, GamePool
scripts/
  autoload/       Palette, InputRouter, MinigameRegistry, SessionManager, SceneRouter
  core/           MinigameBase, MinigameMeta, RoundResult, CharacterData, HouseRules, Awards
  shared/         Reusable arena, movement, and bot components shared across the 104 games
tools/
  sync_catalog.py Syncs data/minigames.json from docs/design/Party-Game-List.html
  smoke/run.sh    Plays every built game headless with bots (CI runs this before deploying)
  tests/run.sh    Every automatic check, smoke included: random play, leaving, whole matches, menus, awards, settings, text size
  tests/browser/  Plays the web build in Chromium with simulated pads, keyboard and mouse
  new_minigame.py Scaffolds minigames/NNN_slug/ for any catalog ID and updates status
```

## Screen Flow

```text
Title ──► Join (8-slice pizza) ──► Player Select (12-cast grid) ──► GameplayHost (minigame)
  │                                                                        │
  ├─► Minigame Picker (browse, play one, or practice alone)                 ▼
  └─► Settings (also from Join) ──► Games in the Mix                 Standings (cracked slice)
                                                                           │
                             more rounds ──► Loser picks the next game ────┘
                                                   last round  ──► Finale (bill unroll) ──► Rematch / Menu
```

## Steam Deck / 8-Controller Notes

- Godot reads pads through SDL 3 on Linux/SteamOS and Windows (since 4.5), supporting more than 4 pads out of the box.
- When packaging for Steam, add the GodotSteam GDExtension and wire `ISteamInput` handles into `InputRouter` so mixed wireless/wired pads and the built-in Deck controls map cleanly without pre-claiming a seat.
- Keep `window/size/window_width_override = 1280` and `height = 720` during desktop testing to verify the docked/handheld 720p readability floor (`87 px` minimum sprite height).
