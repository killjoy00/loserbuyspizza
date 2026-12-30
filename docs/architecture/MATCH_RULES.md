# Match Rules & Scoring — Loser Buys Pizza

This document defines the session-level rules that connect all 104 minigames into one cohesive couch match.

## Session Structure

- **Player count:** 2–8 local seats (`P1`–`P8`), with optional bots. **BOTS** in Settings is `EASY`, `NORMAL` (default) or `HARD`.
- **Ready up:** in the lobby everyone presses `A` again to ready up. Bots always are. The countdown starts once every seat is ready.
- **Default match length:** Configurable in Settings (`3`, `5`, `7`, or `10` rounds; default `5`).
- **Round selection:**
  - `PLAY` automatically filters the 104-game catalog to rounds valid for the current player count (`sizes` contains `player_count`) and currently playable (`status != "planned"`, unless **Include Stubs** is enabled in Settings for prototyping).
  - **GAMES IN THE MIX** in Settings switches single games off, by hand or with a preset (`NO TRIVIA`, `NO TEAMS`, ...). If nothing left fits a headcount, that headcount draws from every game.
  - A game does not come back until the rest of the pool has had a turn, rematches included. After that, the ones played longest ago come up first. The one exception: when fewer than three fresh games are left, a loser's three choices include old ones. Back-to-back genres are avoided.
  - `MINIGAMES` opens the direct round picker to launch any of the 104 rounds immediately (single-round play or quick rematch).

  - **PRACTICE ALONE** in the picker is one player against bots. It restarts after every round, scores nothing, and leaves everyone else's seat alone.
- **Loser picks** (default on): from round 2, whoever holds the bill chooses the next game from three. Only their pad works, a bot chooses for itself, and after 12 s the highlighted game is played. Tiebreaker rounds are always drawn at random.
- **Instructions:** each round shows its goal and controls first. **INSTRUCTIONS** in Settings decides who has to press `A` before it starts: `WAIT FOR EVERYONE` (default), `WAIT FOR ONE`, or `NEVER WAIT` (starts after 5 s). Bots and missing pads never hold it up.

## Leaving

- `START` opens the pause menu, during a round or on the standings. Whoever paused can leave, and can remove a player whose pad is missing. It takes two presses.
- The player and their seat plate disappear and play goes on. If they held the bill, it moves to whoever is now lowest.
- The match ends when fewer than two seats or no people are left. A team round ends early if one side is empty.
- Nobody can join partway. A free seat can be claimed again in the lobby.

## House Rules

One optional twist, set in Settings, for matches and single games but not practice. `SURPRISE US` draws one for each round.

| Rule | Effect |
|---|---|
| `DOUBLE SPEED` | Everything runs twice as fast, the stopwatch too. |
| `LEFT IS RIGHT` | Players' sticks are mirrored left to right. |
| `SLIPPERY` | Sticks take a moment to catch up. |
| `BROKEN CLOCK` | The stopwatch shows `?:??`. |

Trivia and Bluff rounds only ever get `BROKEN CLOCK`, because people need the time to read.

## Scoring Conversion (Normalized Across 2–8 Players)

Every minigame declares an explicit `Scoring` mode (passed to `RoundResult`, never inferred from gameplay `Format`—for example, a rotating `One vs. the rest` chase like *Getaway!* uses `Individual` scoring). `SessionManager` converts round standings into **match points** using a consistent scale so every round matters equally:

| Scoring Mode | Match Points Awarded |
|---|---|
| **`Individual`** (N players) | Rank `r` (1 = first, N = last) earns `N - r + 1` points (e.g., in 4p: `4, 3, 2, 1`; in 8p: `8, 7, ..., 1`). Ties share the higher rank's points. |
| **`Duel`** (2 players) | Winner: `3` pts, Loser: `1` pt. Tie: `2` pts each. |
| **`Fixed Teams`** (2v2, 3v3, 4v4) | Every member of the winning team earns `3` pts; losing team earns `1` pt. Tie: `2` pts each. |
| **`Pairs`** (2v2v2, 2v2v2v2) | Ranked by pair total using the `Individual` scale applied to pairs (`(P - r + 1) * 2` per player). |
| **`Fixed 1vRest`** | If the fixed solo player wins: solo earns `4` pts, others earn `1`. If the rest win: solo earns `1`, top contributor earns `4`, other hunters earn `3`. |
| **`Co-op`** | Each co-op game explicitly defines how match points are awarded (default fallback: individual contribution ranking via `Individual`, minus `1` pt with floor `0` if the group fails the shared goal). |

## Last-Place Tracking ("The Bill")

- After each round, `SessionManager` computes the ranked standings and identifies who holds the bill (lowest cumulative match score).
- **Standings stamp copy** (per the visual design guide):
  - Same player in last place as the previous round: **`STILL YOU.`**
  - New player drops into last place: **`YOUR TURN.`**
  - Round 1 last place: **`FIRST BILL.`**

## Finale

- The loser stands beside **The Bill**: every round with their place, points, buttons pressed, rounds spent holding it, and a total of one pizza. A `*` marks the games they picked. Players who share the bill hold one receipt between them instead.
- Everyone else gets one award ([`Awards`](../../scripts/core/awards.gd)). Each caption is a fact from the match, no title is given twice, and the jokes are about what happened, never about how good somebody is.

## Tiebreakers

1. **Mid-match ties for last place:** The player with the **lower score in the most recent round** holds the bill; if still tied, the player who already held the bill keeps it (otherwise highest seat number).
2. **Finale tie for last place:**
   - **Tiebreaker rule (default):** If two or more players are tied for strictly last place after the final round, trigger a **Sudden-Death Tiebreaker Round** automatically selected from eligible fast (`<= 45s`) low-tie Free-for-all/Duel rounds (e.g., *Last Float!*, *En Garde!*). Trivia and Bluff rounds are left out, because players who give the same answer would tie again. If the group switched off every game like that, the closest one still on is used. Only the tied last-place players compete (others cheer from the sidelines) until a single loser takes the bill.
   - **Optional setting ("Share the Bill"):** Skip sudden death and display both tied losers holding opposite ends of the receipt.
