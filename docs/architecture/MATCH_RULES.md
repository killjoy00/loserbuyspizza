# Match Rules & Scoring — Loser Buys Pizza

This document defines the session-level rules that connect all 104 minigames into one cohesive couch match.

## Session Structure

- **Player count:** 2–8 local seats (`P1`–`P8`), with optional Bot fill for solo/small-group testing.
- **Default match length:** Configurable in Settings (`3`, `5`, `7`, or `10` rounds; default `5`).
- **Round selection:**
  - `PLAY` automatically filters the 104-game catalog to rounds valid for the current player count (`sizes` contains `player_count`) and currently playable (`status != "planned"`, unless **Include Stubs** is enabled in Settings for prototyping).
  - Avoids repeating a game or back-to-back genre within the same session until the eligible pool is exhausted.
  - `MINIGAMES` opens the direct round picker to launch any of the 104 rounds immediately (single-round play or quick rematch).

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

## Tiebreakers

1. **Mid-match ties for last place:** The player with the **lower score in the most recent round** holds the bill; if still tied, the player who already held the bill keeps it (otherwise highest seat number).
2. **Finale tie for last place:**
   - **Tiebreaker rule (default):** If two or more players are tied for strictly last place after the final round, trigger a **Sudden-Death Tiebreaker Round** automatically selected from eligible fast (`<= 45s`) low-tie Free-for-all/Duel rounds (e.g., *Last Float!*, *En Garde!*). Trivia and Bluff rounds are left out, because players who give the same answer would tie again. Only the tied last-place players compete (others cheer from the sidelines) until a single loser takes the bill.
   - **Optional setting ("Share the Bill"):** Skip sudden death and display both tied losers holding opposite ends of the receipt.
