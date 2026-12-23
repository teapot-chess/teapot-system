# The Teapot system

The Teapot system is FIDE Dutch (C.04.3, 2026) with one rule added: floats count
for the whole tournament. It is not a FIDE system. The rule is off unless a
caller asks for it with `:float_memory`; without it every round is paired
exactly as Ainalrami 0.62.0 pairs it.

## The rule

FIDE's criteria C14 to C21 look back two rounds. A float from three rounds ago
no longer counts. Two criteria are added:

* **FD**: minimise the number of earlier downfloats, over the whole tournament,
  of the residents who are downfloated.
* **FU**: minimise the number of earlier upfloats, over the whole tournament, of
  the opponents of the moved-down players.

A float is what FIDE says it is (1.4), so a pairing-allocated bye counts as a
downfloat.

They stand after C21 (`float_memory: :after_c21`). All of FIDE's criteria come
first, so the rule only chooses between pairings FIDE itself calls equally good
in that bracket; today the order of article 4 chooses between those. Two other
places can be tried: `:after_c17` and `:before_c14`.

## Is it applied right?

The lab in `lab/` has the same two criteria written a second time. On simulated
tournaments with absences, forfeits and late entries, engine and lab agreed on
every round:

| players | second implementation | rounds with the rule | paired other than Dutch | differences |
|---|---|---|---|---|
| 5 to 9 | tries every pairing | 51,042 | 172 | 0 |
| 12 to 28 | the lab's matcher | 22,392 | 3,352 | 0 |
| 30 to 60 | the lab's matcher | 2,592 | 1,071 | 0 |

The engine's own 1,571 tests pass with the rule off (16 more are skipped: they
need other programs). `test/ainalrami/float_memory_test.exs` holds the rule.

In 1,380 further rounds the rule changed 468. In the first bracket where the two
pairings part, FIDE's criteria were tied every time; over the whole round they
were tied in 428 of the 468. In the other 40 a later bracket came out different
because other players had floated into it. The bye always went to somebody on the
same score as Dutch's, and never to anybody for the second time.

The checks can be repeated from the `lab` folder with `teapot/agree.exs` and
`teapot/same_as_dutch.exs`.

## What it does

Simulated tournaments, the same ones for both. A player's real strength differs
from the rating with a standard deviation of 100 points. `:after_c21` against
FIDE Dutch.

| field | tournaments | floated the same way twice or more | three times or more | never floated |
|---|---|---|---|---|
| 30 players, 7 rounds | 300 | 31.2% -> 25.8% | 7.0% -> 6.7% | 15.9% -> 13.3% |
| 31 players, 7 rounds | 400 | 28.0% -> 21.9% | 4.4% -> 3.8% | 17.2% -> 13.9% |
| 60 players, 9 rounds | 250 | 23.8% -> 14.9% | 6.0% -> 4.8% | 30.1% -> 23.3% |
| 61 players, 9 rounds | 250 | 25.4% -> 15.3% | 5.1% -> 3.4% | 28.1% -> 20.6% |
| 60 players, 9 rounds, wide ratings | 150 | 23.9% -> 17.3% | 6.3% -> 5.7% | 28.3% -> 23.9% |
| 120 players, 9 rounds | 60 | 9.9% -> 4.4% | 1.6% -> 1.3% | 56.3% -> 51.8% |

Score differences, refused colours, colour balance, floats two rounds running
and the final order show no difference larger than chance in any of the six.

`teapot/fairness.exs` in the `lab` folder plays these tournaments.

The three places give the same result within 0.2 points, so the mildest one, after
C21, is the one to use.

## What is not known

* Everything above is simulated. No real tournament has been paired with it.
* The big comparison has no absences or forfeits (the check against the lab has).
* It is slower: the engine's fastest shortcut knows FIDE's rules only and is
  switched off. A round takes 10 ms instead of 2 at 60 players and 136 ms
  instead of 6 at 250. The shortcut can be taught the rule later.
