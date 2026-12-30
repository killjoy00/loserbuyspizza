# Loser Buys Pizza

A local couch party game for 2–8 players on one TV. Rounds last 30–100 seconds. Whoever finishes last buys the pizza.

![Title screen with Gus slipping off a slice and holding the bill](docs/design/references/01-Title.png)

## Game design

- [Visual design guide](docs/design/Loser-Buys-Pizza-Design.md) covers the six screens, character animation, ink colors and couch playtests.
- [Character sheet](docs/design/references/07-Character-Sheet.png) shows all 12 characters and their silhouettes.
- [Screen references](docs/design/references/) include the title, join lobby, character select, gameplay, standings and finale.
- [Interactive catalog](docs/design/Party-Game-List.html) includes 104 proposed rounds. Filter by player count, search by mechanic and save a shortlist in your browser.

To use the catalog, clone the repository or [download the ZIP](https://github.com/killjoy00/loserbuyspizza/archive/refs/heads/main.zip) and extract it. Open `docs/design/Party-Game-List.html` in a browser. Keep the `references` and `fonts` folders beside it.

The catalog uses [Barlow Condensed](docs/design/fonts/OFL.txt) under the SIL Open Font License.

## Development (Godot 4)

The repository root is a Godot 4.3+ project (`project.godot`) built to host all **104** catalog rounds.

- Open the repository folder in **Godot 4.3+** and press **F5** to launch the full local loop (`Title` → `Join` → `Player Select` → `Gameplay` → `Standings` → `Finale`).
- Use `MINIGAMES` on the title screen to start any finished game, or switch it to `SHOW: ALL 104` to browse and test the whole catalog (unbuilt rounds run in `minigames/_sandbox/stub_round.tscn`; press **F9** during a round to settle scores immediately, except in release builds).
- `PRACTICE ALONE` beside each game is one player against bots, with nothing scored.
- Press **START** on a pad or **Esc** during a round to pause, leave the match or quit to the title.
- `SETTINGS` (or **LB** in the lobby) has the round count, who must confirm the instructions, loser picks, the game selector, house rules and bot difficulty.
- See [ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md), [MATCH_RULES.md](docs/architecture/MATCH_RULES.md), and [minigames/README.md](minigames/README.md) for architecture and scoring rules.
- Scaffold any of the 104 games from the catalog:
  ```bash
  python3 tools/new_minigame.py --list
  python3 tools/new_minigame.py 5
  ```

