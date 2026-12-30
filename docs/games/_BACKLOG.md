# Minigame Backlog (Audio & Future Map Variants)

Deferred polish items intentionally kept out of individual game specifications so specs stay focused on the shippable v1 implementation.

## Audio Pass

| Game | Signature SFX Cues |
|---|---|
| `#5 Last Float!` | Rubber-bumper thwack (pitch-scaled by impact speed), water splash plunge, rising wave whoosh, `+1` stamp pop, final-stretch warning pulse |
| `#62 Lock It In!` | Lock-in click (subtle per-seat confirmation), wager stamp thud, reveal drumroll/flip, correct chime, wrong buzzer, wager double-hit fanfare |
| `#3 Getaway!` | Door chime + cash-register clink, vent whoosh pop, bag-steal siren chirp, wall-phase hum, final-heist tempo sting |

## Future Map & Mode Variants

| Game | Deferred Variants |
|---|---|
| `#5 Last Float!` | *Twin Floats* (center bridge narrows and snaps at halftime); *Tilting Raft* (deck tilts slightly away from crowded side) |
| `#62 Lock It In!` | *Visual Round* (enable rows with non-empty `visual` column once artwork pipeline exists); *Category Vote* (players pick next round's category) |
| `#3 Getaway!` | *Museum Wing* (4-quadrant rotating doors); *Subway Station* (long central express lane with 3 vent pairs) |

## Review Notes for Games Without a Spec Yet

Open suggestions from the pre-game-#2 review. Move them into the spec when it is written. Notes for `#3`, `#5` and `#62` are at the end of their own specs.

| Game | Notes |
|---|---|
| `#6 Top Heavy!` | Allows 2, 3, 5 and 7 players, which do not divide into competing pairs: 2 players land on one team so nobody can lose, and odd counts leave someone alone. Suggestion: drop 5 and 7, and make 2 and 3 solo towers using `by_count` in `data/minigames.json` |
| `#24 Corner Office!` | Allows 2 and 3 players, with the same problem. Give those counts a solo format using `by_count`, or drop them |
| `#59 En Garde!` | The rule reads as a duel on one bridge, but it is listed as a 2 to 8 player free-for-all. Decide what players 3 to 8 do (queue, bracket or parallel bridges) before writing the spec |
