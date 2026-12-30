# Minigames (All 104 Catalog Rounds)

All **104** minigames from `docs/design/Party-Game-List.html` are registered in `data/minigames.json` and loaded at runtime by `MinigameRegistry`.

## Adding / Implementing One of the 104 Games

1. List the catalog and see current statuses:
   ```bash
   python3 tools/new_minigame.py --list
   ```
2. Scaffold any game by catalog number or slug (for example, `#5 Last Float!`):
   ```bash
   python3 tools/new_minigame.py 5
   ```
   This creates `minigames/005_last_float/last_float.tscn` and `last_float.gd` extending `MinigameBase`, pre-filled with the rule and playtest notes, and marks its status as `"prototype"` in `data/minigames.json`.
3. Implement `_on_minigame_setup()`, `_on_minigame_start()`, `_on_minigame_tick(delta)`, and `_on_minigame_time_up()`. Send every bot decision through `bot_play()`, and clean up whatever a leaving player owns in `_on_seat_leaving()` ([_SHARED_RULES.md](../docs/games/_SHARED_RULES.md), sections 7 and 10).
4. When a round is ready for couch playtests, update its `"status"` in `data/minigames.json` to `"playable"`.

## Updating the Catalog

If you edit `docs/design/Party-Game-List.html`, run:
```bash
python3 tools/sync_catalog.py
```
It refreshes all 104 entries while preserving existing `status`, `scene_path`, and `controls_hint` fields.

## Naming Convention

- Folder: `minigames/<catalog_idx:03d>_<slug>/` (e.g., `005_last_float`, `062_lock_it_in`, `096_on_your_tail`)
- Scene & Script: `<slug>.tscn` and `<slug>.gd`
- Any game still marked `"planned"` automatically falls back to `minigames/_sandbox/stub_round.tscn` when launched from the Minigame Picker or when **Include Stubs** is enabled in Settings.
