# The Teapot system

The Teapot system is FIDE Dutch (C.04.3, 2026) with two rules added. Both make
the system remember what FIDE forgets: floats, and refused colours, count for the
whole tournament. It is not a FIDE system. The rules are off unless a caller asks
for them with `:float_memory` and `:colour_memory`; without them every round is
paired exactly as Ainalrami 0.62.0 pairs it.

## Rule 1: floats

FIDE's criteria C14 to C21 look back two rounds. A float from three rounds ago
no longer counts. Two criteria are added:

* **FD**: minimise the number of earlier downfloats, over the whole tournament,
  of the residents who are downfloated.
* **FU**: minimise the number of earlier upfloats, over the whole tournament, of
  the opponents of the moved-down players.

A float is what FIDE says it is (1.4), so a pairing-allocated bye counts as a
downfloat.

They stand after C21 (`float_memory: :after_c21`). Two other places can be tried,
`:after_c17` and `:before_c14`; they give the same result within 0.2 points.

## Rule 2: refused colours

A player is *refused* when they play with the other colour than the one they are
due (1.7). FIDE keeps the number of refusals low (C12), but nothing looks at who
was refused before. The rule does, in two places:

* **Who gets the colour** (`colour_memory: :pair`). Two players are due the same
  colour, equally strongly. FIDE goes on to 5.2.3, the last round in which their
  colours differed. Before that comes: the player refused more often so far gets
  the colour.
* **Who meets whom** (`:opponents`). One more criterion, **RC**, after FD and FU:
  minimise the number of earlier refusals of the players who are refused now.

`:both` does both and is the Teapot system's rule.

Two **absolute** claims to the same colour stay with FIDE's order. They only meet
in the last round, between topscorers, and there 5.2.3 is what keeps a player
from a third game in a row with the same colour.

A player refused in the last round always has an absolute claim in the next one,
so FIDE already looks after them. The rule matters for the refusals before that.

All of FIDE's criteria come first. The added ones only choose between pairings
FIDE itself calls equally good in that bracket; today the order of article 4
chooses between those.

## Is it applied right?

The lab in `lab/` has both rules written a second time. On simulated tournaments
with absences, forfeits and late entries, engine and lab agreed on every round
with both rules on:

| players | second implementation | rounds | differences |
|---|---|---|---|
| 5 to 9 | tries every pairing | 24,543 | 0 |
| 11 to 28 | the lab's matcher | 19,969 | 0 |
| 29 to 61 | the lab's matcher | 4,734 | 0 |

Rule 1 alone was compared on 76,026 rounds before that, also without a difference.

Does the comparison notice a mistake? Seven were put into the engine on purpose,
one at a time. Six were noticed. The seventh, forgetting a refusal in the last
round, changes almost nothing, for the reason given under rule 2.

The engine's own 1,585 tests pass (16 more are skipped: they need other programs),
and the lab's 43. `test/ainalrami/float_memory_test.exs` and
`test/ainalrami/colour_memory_test.exs` hold the rules.

In 440 further rounds the two rules changed 226: 46 only in the colours, 180 also
in who meets whom. In the first bracket where the two pairings part, FIDE's
criteria were tied every time; over the whole round they were tied in 162 of the
180. In the other 18 a later bracket came out different because other players had
floated into it.

The checks can be repeated from the `lab` folder with `teapot/agree.exs` and
`teapot/same_as_dutch.exs`.

## What it does

Simulated tournaments, the same ones for both. A player's real strength differs
from the rating with a standard deviation of 100 points. FIDE Dutch -> Teapot.

| field | tournaments | floated the same way twice or more | three times or more | refused a colour twice or more | three times or more |
|---|---|---|---|---|---|
| 30 players, 7 rounds | 300 | 31.2% -> 25.9% | 7.0% -> 6.5% | 14.2% -> 6.4% | 1.3% -> 0.1% |
| 31 players, 7 rounds | 300 | 27.8% -> 22.3% | 4.2% -> 3.7% | 9.5% -> 3.5% | 0.5% -> 0.0% |
| 60 players, 9 rounds | 150 | 23.7% -> 14.8% | 6.0% -> 4.7% | 18.1% -> 8.1% | 2.9% -> 0.2% |
| 61 players, 9 rounds | 150 | 25.6% -> 15.3% | 5.0% -> 3.5% | 14.2% -> 5.9% | 1.7% -> 0.2% |
| 60 players, 9 rounds, wide ratings | 120 | 24.2% -> 17.3% | 6.4% -> 5.5% | 14.8% -> 5.9% | 2.3% -> 0.1% |
| 120 players, 9 rounds | 36 | 9.8% -> 4.4% | 1.5% -> 1.3% | 12.0% -> 2.8% | 1.6% -> 0.1% |

Every difference in the table is larger than chance. The number of colours
refused, score differences, players two or more colours out of balance and the
final order show no difference larger than chance in any of the six.

Of rule 2's two halves the first does more against three refusals, and both
together do clearly better than either. Refused twice or more, on other
tournaments than the table's (160 with 60 players): 18.5% with rule 1 alone, 10.8%
with `:opponents`, 12.1% with `:pair`, 8.4% with both. Three times or more: 3.2%,
1.2%, 0.4%, 0.2%. (Measured with a trial version that did not yet leave absolute claims
alone.)

`teapot/fairness.exs` in the `lab` folder plays the table's tournaments.

## What it costs

* **More players are refused once.** The refusals do not go away, they are shared.
  With 60 players and 9 rounds (120 tournaments):

  | players | FIDE Dutch | Teapot |
  |---|---|---|
  | never refused | 40.0% | 28.2% |
  | refused once | 41.3% | 63.6% |
  | refused twice or more | 18.7% | 8.2% |

* **The same colour twice in a row happens about a tenth more often**: 1.03 times
  a player instead of 0.94. That comes with the sharing: somebody who was never
  refused has had alternating colours, so a first refusal always gives the same
  colour twice in a row, a later one in 68% of the cases under Dutch. The repeats
  are shared better too: three or more of them went from 5.1% of the players to
  2.3%.
* It is slower: the engine's fastest shortcut knows FIDE's rules only and is
  switched off for new criteria. That is rule 1's price already; rule 2 adds
  about a tenth at 250 players and nothing measurable at 60. In one round 7 a
  pairing took 18 ms instead of 3 at 60 players and 60 ms instead of 5 at 250.
  The shortcut can be taught the rules later. `colour_memory: :pair` on its own
  keeps the shortcut.

## What is not known

* Everything above is simulated. No real tournament has been paired with it.
* The big comparison has no absences or forfeits (the check against the lab has).
