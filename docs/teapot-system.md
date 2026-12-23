# The Teapot system

The Teapot system is FIDE Dutch (C.04.3, 2026) with three rules added. They make
the system remember what FIDE forgets: floats and refused colours count for the
whole tournament, apart and together. It is not a FIDE system. The rules are off
unless a caller asks for them with `:float_memory`, `:colour_memory` and
`:bad_luck`; without them every round is paired exactly as Ainalrami 0.62.0 pairs
it.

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

## Rule 3: the bar

Rules 1 and 2 look at floats and colours apart, so one player can still collect
both. Everybody therefore has a **bar**: one for every game against somebody on
another score, one for every game with the other colour than the one they were due.

Only games count. To FIDE a bye is a downfloat, but one somebody asked for is not
bad luck, and one they were given is a point.

`bad_luck: true` uses it in two places, both after rules 1 and 2:

* One more criterion, **BL**, the last: minimise the sum of the bars of everybody
  who is downfloated, upfloated or refused in this bracket.
* Two equally strong claims to one colour, from players refused equally often: the
  one with more on their bar gets it. Absolute claims stay with FIDE's order.

The bar is also a figure to look at. `Ainalrami.Pairing.bad_luck(players)` reads
it off any tournament, whatever system paired it.

All of FIDE's criteria come first. The added ones only choose between pairings
FIDE itself calls equally good in that bracket; today the order of article 4
chooses between those.

## Is it applied right?

The lab in `lab/` has the rules written a second time. On simulated tournaments
with absences, forfeits and late entries, engine and lab agreed on every round
with all three rules on, and on everybody's bar:

| players | second implementation | rounds | differences |
|---|---|---|---|
| 5 to 9 | tries every pairing | 17,317 | 0 |
| 11 to 27 | the lab's matcher | 6,176 | 0 |
| 29 to 61 | the lab's matcher | 1,134 | 0 |

Before that rules 1 and 2 together were compared on 49,246 rounds and rule 1 alone
on 76,026, also without a difference.

Does the comparison notice a mistake? Seven were put into rule 2 on purpose, one
at a time. Six were noticed. The seventh, forgetting a refusal in the last round,
changes almost nothing, for the reason given under rule 2.

The engine's own 1,594 tests pass (16 more are skipped: they need other programs),
and the lab's 45. `float_memory_test.exs`, `colour_memory_test.exs` and
`bad_luck_test.exs` in `test/ainalrami/` hold the rules.

In 440 further rounds the three rules changed 311: 37 only in the colours, 274
also in who meets whom. In the first bracket where the two pairings part, FIDE's
criteria were tied every time; over the whole round they were tied in 237 of the
274. In the other 37 a later bracket came out different because other players had
floated into it.

The checks can be repeated from the `lab` folder with `teapot/agree.exs` and
`teapot/same_as_dutch.exs`.

## What it does

Simulated tournaments, the same ones for both. A player's real strength differs
from the rating with a standard deviation of 100 points. FIDE Dutch -> Teapot.

| field | tournaments | floated the same way twice or more | refused a colour twice or more | three times or more | 4 or more on the bar | nothing on the bar |
|---|---|---|---|---|---|---|
| 30 players, 7 rounds | 300 | 31.2% -> 25.8% | 14.2% -> 5.9% | 1.3% -> 0.1% | 16.0% -> 11.4% | 7.3% -> 2.3% |
| 31 players, 7 rounds | 300 | 27.8% -> 22.4% | 9.5% -> 3.5% | 0.5% -> 0.0% | 7.7% -> 4.8% | 12.0% -> 5.5% |
| 60 players, 9 rounds | 150 | 23.7% -> 14.8% | 18.1% -> 8.3% | 2.9% -> 0.2% | 14.1% -> 9.9% | 13.5% -> 2.5% |
| 61 players, 9 rounds | 150 | 25.6% -> 15.0% | 14.2% -> 5.6% | 1.7% -> 0.2% | 10.0% -> 5.9% | 14.7% -> 3.6% |
| 60 players, 9 rounds, wide ratings | 120 | 24.2% -> 16.3% | 14.8% -> 5.6% | 2.3% -> 0.2% | 14.0% -> 9.9% | 13.8% -> 3.4% |
| 120 players, 9 rounds | 36 | 9.8% -> 4.1% | 12.0% -> 2.5% | 1.6% -> 0.1% | 4.3% -> 1.9% | 31.0% -> 14.2% |

Every difference in the table is larger than chance. Score differences, players
two or more colours out of balance and the final order are no worse than chance
explains in any of the six.

The bar with 60 players and 9 rounds:

| on the bar | 0 | 1 | 2 | 3 | 4 | 5 | 6 or more |
|---|---|---|---|---|---|---|---|
| FIDE Dutch | 13.5% | 28.3% | 27.6% | 16.5% | 8.2% | 3.5% | 2.3% |
| Teapot | 2.5% | 33.8% | 41.0% | 12.8% | 5.8% | 2.9% | 1.3% |

The average is 2.0 in both.

What the bar adds to the first two rules, with 60 players: nothing on the bar 7.6%
-> 2.5%, four or more 10.5% -> 9.9%. It cannot replace them. With the bar alone
(100 other tournaments), floated the same way twice or more was 19.6% instead of
14.6%, and refused twice or more 11.2% instead of 7.4%.

`teapot/fairness.exs` in the `lab` folder plays the table's tournaments.

### The final order

Looked at apart, because a small loss would hide in the table: the share of pairs
of players who end up in the right order, against FIDE Dutch on the same
tournaments, with the 95% margin.

| field | tournaments | Dutch | Teapot | difference |
|---|---|---|---|---|
| 60 players, 9 rounds | 700 | 85.06% | 84.91% | -0.15 +- 0.18 |
| 60 players, 10 rounds | 400 | 85.51% | 85.38% | -0.13 +- 0.23 |
| 30 players, 7 rounds | 1,500 | 83.16% | 83.14% | -0.02 +- 0.18 |

No loss that can be told from chance. One of up to about 0.3 points is not ruled
out.

## What it costs

* **Fewer players get away with nothing.** The bad luck does not go away, it is
  shared: see the last column of the table.
* **The same colour twice in a row happens about a tenth more often**: 1.04 times
  a player instead of 0.93 over 9 rounds with 60 players. That comes with the
  sharing: somebody who was never refused has had alternating colours, so a first
  refusal always gives the same colour twice in a row, a later one in 68% of the
  cases under Dutch.
* It is slower: the engine's fastest shortcut knows FIDE's rules only and is
  switched off. In one round 7 a pairing took 19 ms instead of 3 at 60 players and
  127 ms instead of 5 at 250. The shortcut can be taught the rules later.

## Tried and left out

* **Looking further ahead.** C8 looks one bracket down. A version that looks at
  every bracket below, right after C8, paired 0.2 to 1.2% of the rounds otherwise
  than Dutch and found a better score match in 4 of about 3,400 rounds, all with 14
  players; on top of the three rules in 1.
* **Another order inside a score group**, for a better final order (60 players, 9
  rounds; pairs of players in the right order, 84.7% with the normal one):

  | who meets whom | in the right order |
  |---|---|
  | halves by a rating that moves with the results | 84.8%, no difference |
  | first against last | 84.7%, no difference |
  | halves by Buchholz | 84.1%, worse |
  | neighbours in the last three rounds | 83.6%, worse |
  | neighbours, 1-2, 3-4 | 80.4%, worse |

  With ratings that are far off (250 points) the first two make no difference
  either.
* **Another tie-break.** A strength worked out from all results of the tournament,
  used after the points, is right 0.1 points more often than Buchholz Cut 1.
  Ranking by that strength *instead of* the points is right 0.5 to 1.2 points more
  often, but then somebody with fewer points can end higher.
* **One more round**, for comparison: 0.3 to 0.6 points.

## What is not known

* Everything above is simulated. No real tournament has been paired with it.
* The big comparison has no absences or forfeits (the check against the lab has).
