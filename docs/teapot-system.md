# The Teapot system

The Teapot system is FIDE Dutch (C.04.3, 2026) with five rules added. Three make
the system remember what FIDE forgets: floats and refused colours count for the
whole tournament, apart and together. The fourth takes a small advantage away from
the high seeds. The fifth looks at how strong everybody's opponents were. It is not
a FIDE system. The rules are off unless a caller asks for them with
`:float_memory`, `:colour_memory`, `:bad_luck`, `:colour_tie` and `:opposition`;
without them every round is paired exactly as Ainalrami 0.62.0 pairs it.

The complete rules, numbered like C.04.3: [teapot-rules.md](teapot-rules.md).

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

## Rule 4: White for the lower ranked

Two players are due the same colour equally strongly, were refused equally often,
have as much on their bar and never had different colours in the same round. FIDE's
5.2.4 then gives the higher ranked player what they are due. That happens often,
and always to the same people: high seeds get more Whites and fewer refusals.

`colour_tie: :lower_white` replaces 5.2.4: **the lower ranked player gets White.**
Are both due White, then the higher ranked is refused; are both due Black, then
nobody notices a difference with FIDE. "Ranked" is FIDE's word (1.2): score first,
then the starting number.

It is no criterion. Alone it never changes who meets whom.

## Rule 5: the opponents

Two players can finish on the same score after very different opponents. FIDE's
criteria never look at that. `opposition: true` adds two criteria, the last of all:

* **HV**: minimise the number of pairs inside one half of a score group. The halves
  are those of the players paired this round, by number; with an odd number the
  lower half has one more. A pair across two scores is always all right.
* **OP**: minimise the sum, over the players paired in the bracket, of *opposition
  so far* times *rating of the new opponent*. Whoever has met strong opponents gets
  a weak one, and the other way round.

Both figures of OP are counted from the average rating of all rated players, rounded
to a whole number: a rating is the difference with that average, the opposition so
far is the sum of those differences over the games played. A player without a rating
and a round without a game count as average, zero. So in round 1 OP says nothing
and the pairing is FIDE's.

FIDE's order of article 4 decides what is still open after that, which is little:
from round 2 on nearly every round is paired otherwise than Dutch.

## What stays FIDE's

All of FIDE's criteria come first. The added ones only choose between pairings
FIDE itself calls equally good in that bracket; in FIDE Dutch the order of article
4 chooses between those.

## Is it applied right?

The lab in `lab/` has the rules written a second time, by the same author. On
simulated tournaments with absences, forfeits and late entries, engine and lab
agreed on every round with all five rules on, and on everybody's bar. In two files
out of three the ratings were in no order at all and one player in seven had none.

| players | second implementation | rounds | differences |
|---|---|---|---|
| 5 to 9 | tries every pairing | 140,164 | 0 |
| 11 to 27 | the lab's matcher | 33,248 | 0 |
| 29 to 61 | the lab's matcher | 5,490 | 0 |

The rules were also compared one by one, again without a difference. So were rounds
with pairs an organiser keeps apart, which no FIDE rule knows: 32,899 with 5 to 27
players, of which those pairs changed 4,121 (`teapot/forbidden.exs`).

And not only on a sample: for 5, 6, 7 and 8 players and four rounds, every tournament
that wins, draws and losses can give, 579,784 positions, was paired by the engine and
by trying every pairing. No difference. That is one set of ratings a field and nobody
absent. `teapot/every_result.exs` does it.

Does the comparison notice a mistake? Twenty-four were put in on purpose, one at a
time: seven in rule 2, five in rule 3, four in rule 4, eight in rule 5.
Twenty-three were noticed. The other, forgetting a refusal in the last round,
changes almost nothing, for the reason given under rule 2.

The engine's own 1,620 tests pass (16 more are skipped: they need other programs),
and the lab's 50. `float_memory_test.exs`, `colour_memory_test.exs`,
`bad_luck_test.exs`, `lower_white_test.exs` and `opposition_test.exs` in
`test/ainalrami/` hold the rules.

In 440 further rounds the five rules changed 439, 436 of them in who meets whom. In
the first bracket where the two pairings part, FIDE's criteria were tied every time;
over the whole round they were tied in 406 of the 436. In the other 30 a later
bracket came out different because other players had floated into it.

The checks can be repeated from the `lab` folder with `teapot/agree.exs` and
`teapot/same_as_dutch.exs`.

## What it does

Simulated tournaments, the same ones for both. A player's real strength differs
from the rating with a standard deviation of 100 points. FIDE Dutch -> Teapot.

| field | tournaments | floated the same way twice or more | refused a colour twice or more | three times or more | 4 or more on the bar | nothing on the bar |
|---|---|---|---|---|---|---|
| 12 players, 7 rounds | 400 | 90.6% -> 90.3% (chance) | 27.6% -> 19.6% | 2.8% -> 0.7% | 79.6% -> **82.1%** | 0.0% -> 0.0% |
| 20 players, 7 rounds | 400 | 56.2% -> 52.7% | 17.4% -> 9.7% | 1.8% -> 0.1% | 35.4% -> 33.9% | 1.8% -> 0.7% |
| 30 players, 7 rounds | 1,500 | 31.2% -> 25.6% | 13.7% -> 4.8% | 1.3% -> 0.0% | 15.7% -> 11.4% | 7.4% -> 2.3% |
| 31 players, 7 rounds | 800 | 27.9% -> 22.2% | 9.6% -> 3.6% | 0.6% -> 0.0% | 7.7% -> 5.3% | 11.8% -> 5.6% |
| 60 players, 9 rounds | 600 | 24.1% -> 14.2% | 17.8% -> 6.0% | 2.8% -> 0.1% | 14.0% -> 9.3% | 13.6% -> 2.2% |
| 61 players, 9 rounds | 300 | 25.3% -> 13.8% | 14.3% -> 5.7% | 1.7% -> 0.2% | 9.9% -> 5.8% | 15.0% -> 3.5% |
| 60 players, 9 rounds, wide ratings | 300 | 24.2% -> 16.1% | 14.6% -> 4.9% | 2.0% -> 0.1% | 13.9% -> 9.8% | 14.2% -> 3.7% |
| 120 players, 9 rounds | 80 | 10.0% -> 3.9% | 12.0% -> 1.9% | 1.8% -> 0.0% | 4.4% -> 2.3% | 30.7% -> 13.7% |

"Chance" marks differences that chance can explain. From 30 players on, score
differences and players two or more colours out of balance are no worse than chance
explains, with one exception: 31 players had 18.1% of the games between different
scores instead of 17.6%. Smaller fields are under "What it costs".

What the top half of the seeding gets more than the bottom half, a player, and the
share of players whose opponents were on average more than 50 points stronger than
those of the others on the same final score:

| field | Whites less Blacks | refused colours | much harder opponents |
|---|---|---|---|
| 30 players, 7 rounds | 0.21 -> 0.02 | -0.22 -> 0.02 | 18.9% -> 17.8% |
| 31 players, 7 rounds | 0.15 -> 0.01 | -0.12 -> 0.09 | 19.4% -> 18.1% |
| 60 players, 9 rounds | 0.18 -> 0.02 | -0.22 -> 0.04 | 21.0% -> 19.3% |
| 61 players, 9 rounds | 0.18 -> 0.02 | -0.13 -> 0.07 | 20.9% -> 19.3% |
| 60 players, 9 rounds, wide ratings | 0.17 -> 0.03 | -0.17 -> 0.01 | 29.8% -> 28.6% |
| 120 players, 9 rounds | 0.23 -> 0.02 | -0.17 -> 0.01 | 23.1% -> 20.6% |

With an odd number of players the refusals tip slightly to the other side.

The bar with 60 players and 9 rounds, in 150 of the tournaments:

| on the bar | 0 | 1 | 2 | 3 | 4 | 5 | 6 or more |
|---|---|---|---|---|---|---|---|
| FIDE Dutch | 13.5% | 28.3% | 27.6% | 16.5% | 8.2% | 3.5% | 2.3% |
| Teapot | 2.3% | 34.5% | 41.0% | 13.0% | 5.4% | 2.9% | 1.1% |

The bar cannot replace rules 1 and 2. With the bar alone (100 other tournaments,
60 players), floated the same way twice or more was 19.6% instead of 14.6%, and
refused twice or more 11.2% instead of 7.4%.

`teapot/fairness.exs` in the `lab` folder plays the table's tournaments.

### The final order

The share of pairs of players who end up in the right order, less that of FIDE Dutch
on the same tournaments, with the 95% margin:

| field | tournaments | first four rules | all five |
|---|---|---|---|
| 12 players, 7 rounds | 400 | -0.34 +- 0.59 | -0.08 +- 0.69 |
| 20 players, 7 rounds | 400 | +0.24 +- 0.47 | +0.55 +- 0.54 |
| 30 players, 7 rounds | 1,500 | +0.02 +- 0.19 | **+0.40 +- 0.20** |
| 31 players, 7 rounds | 800 | -0.03 +- 0.26 | **+0.36 +- 0.27** |
| 60 players, 9 rounds | 600 | +0.16 +- 0.20 | **+0.45 +- 0.19** |
| 61 players, 9 rounds | 300 | +0.16 +- 0.27 | **+0.37 +- 0.28** |
| 60 players, 9 rounds, wide ratings | 300 | +0.05 +- 0.22 | **+0.46 +- 0.20** |
| 120 players, 9 rounds | 80 | -0.07 +- 0.36 | **+0.57 +- 0.38** |
| 30 players, 7 rounds, ratings 250 off | 600 | -0.00 +- 0.26 | +0.29 +- 0.28 |

So rules 1 to 4 change nothing here and rule 5 helps a little, about as much as a
small extra round would: one more round gives 0.3 to 0.6.

Which half of rule 5 does it? Other tournaments, all five rules, once with nobody
rated, so that only HV is left:

| field | tournaments | HV alone, less Dutch | OP on top of it |
|---|---|---|---|
| 30 players, 7 rounds | 2,000 | +0.29 +- 0.17 | +0.08 +- 0.18 |
| 60 players, 9 rounds | 700 | -0.13 +- 0.19 | +0.44 +- 0.17 |

In the small field it is the halves, in the larger one the opponents. Why is not
known.

### Mario Held's comparison

Mario Held compared Dubov with FIDE Dutch in 5,000 tournaments a field ("Swiss Dubov
and FIDE Swiss (Dutch)", on tec.fide.com). The same set-up with Teapot in Dubov's
place: nine rounds, 5,000 tournaments a field, the rating is the real strength.
FIDE Dutch -> Teapot; "=" marks a difference that chance can explain.

| | 68 players, 2150-2615 | 140 players, 1416-2599 | 142 players, 2150-2615 |
|---|---|---|---|
| pairs of players in the right order | 83.41 -> 83.44% (=) | 90.05 -> **90.47%** | 83.38 -> **83.67%** |
| the ten best end this many places off | 6.96 -> 6.64 | 5.03 -> 4.50 | 14.40 -> 13.06 |
| the best player wins | 18.4 -> 18.6% (=) | 40.9 -> 40.0% (=) | 11.2 -> 12.1% (=) |
| average place against the ideal, deviation | 3.09 -> 3.00 | 2.68 -> 2.34 | 6.47 -> 6.02 |
| a player's place moves about, average | 10.03 -> 10.02 (=) | 12.74 -> 12.21 | 20.75 -> 20.50 |
| spread of the opponents on the same score, Elo | 43 -> 38 | 79 -> 67 | 45 -> 38 |
| refused a colour twice or more | 14.6 -> 3.4% | 8.9 -> 0.8% | 10.3 -> 0.9% |
| floated the same way twice or more | 17.7 -> 9.0% | 6.2 -> 2.7% | 7.1 -> 2.4% |
| 4 or more on the bar | 9.3 -> 5.4% | 2.7 -> 1.3% | 3.2 -> 1.2% |
| average opponents of players with 8 points | 2479 -> 2468 | 2271 -> 2233 | 2482 -> 2472 |

Held found that Dubov evens out the opponents but puts the average place further from
the ideal than Dutch. Teapot evens them out and brings it nearer.

The last row is the price: the path of the players at the top is a little easier, as
Held found for Dubov too. With 140 players the spread of the opponents does not get
smaller for the players on 8 points and more.

With ratings that are 100 points off (2,000 tournaments a field) the right order gains
0.28 +- 0.11, 0.63 +- 0.05 and 0.58 +- 0.07.

Played again with other seeds, 12,000, 5,000 and 5,000 tournaments: the best player wins
18.9 -> 18.9, 40.1 -> 39.7 and 11.2 -> 11.4% (all chance, margins 1.0, 1.9 and 1.2), the
ten best are 7.0 -> 6.7, 5.0 -> 4.5 and 14.5 -> 13.0 places off, and of the true top three
1.04 -> 1.08, 1.91 -> 1.93 and 0.68 -> 0.73 finish in the top three (more than chance in all
three fields). `teapot/best_wins.exs` does it.

What is not the same as his: only his first ten ratings of the last two fields are
published, the others were filled in evenly; the first field was given the shape of the
third. The chance of a draw was chosen so that Dutch comes near his Dutch figures (7.5
points occurs in 40.8, 77.1 and 69.1% of the tournaments; his: 44.3, 76.2 and 57.5%).

His worked example (14 players, 6 rounds, 2016 rules): FIDE Dutch of 2026 pairs all six
rounds as he does, colours included. Teapot, from the same positions, gives other
opponents in rounds 2 and 4 and only other colours in rounds 5 and 6.

`teapot/held.exs`, `held_report.exs` and `held_example.exs` in the `lab` folder repeat
all this.

### One round, two systems

The same position paired by both, 120,000 times (half from tournaments played with
Dutch, half with Teapot). Per 1,000 rounds, FIDE Dutch -> Teapot:

| | 30 players | 31 players | 60 players |
|---|---|---|---|
| games between different scores | 3,722 -> 3,722 | 3,095 -> 3,095 | 4,493 -> 4,492 |
| refused colours | 3,546 -> 3,551 | 3,155 -> 3,159 | 5,843 -> 5,844 |
| refused with colours already uneven | 1,672 -> 1,674 | 1,143 -> 1,154 | 2,802 -> 2,805 |
| same float again within two rounds | 1,271 -> 1,269 | 870 -> 871 | 1,255 -> 1,254 |
| refused somebody refused before | 756 -> 232 | 551 -> 179 | 1,595 -> 417 |
| floated somebody the same way as before | 1,951 -> 1,668 | 1,583 -> 1,220 | 2,352 -> 1,684 |

So a round costs the same by FIDE's own yardsticks, and hits somebody who was hit
before far less often. `teapot/one_round.exs` does it.

### Twenty real tournaments, paired again

Twenty Swiss tournaments of Lichess (22 to 24 December 2026, 170 rounds, 2,468 games),
every round from its real position: both systems pair them all. Refused colours 457 and
457, games between different scores 506 and 506; refused before and again 101 -> 68,
floated the same way as before 502 -> 474.

The same fields played on with made-up results, players with four games or more: with
the real comings and goings refused twice or more goes from 14.1 to 11.7% and floated
the same way twice or more from 39.1 to 38.3% (chance); with everybody present from 11.5
to 4.5% and from 17.5 to 13.5%. Where many players leave there is little left to choose.
`teapot/real.exs` does it; the files are not in the repository.

## What it costs

* **Fewer players get away with nothing.** The bad luck does not go away, it is
  shared: see the last column of the table.
* **The same colour twice in a row happens up to a tenth more often**: 0.99 times a
  player instead of 0.92 over 9 rounds with 60 players. That comes with the
  sharing: somebody who was never refused has had alternating colours, so a first
  refusal always gives the same colour twice in a row, a later one in 68% of the
  cases under Dutch.
* **Very small tournaments gain little.** With 12 players and 7 rounds nearly
  everybody has a lot on their bar and the rules cannot help it: 4 or more even goes
  up a little. Players two or more colours out of balance go from 0.27% to 0.44%
  (1,200 other tournaments), one more in about 50 tournaments; with 20 players
  there is no difference. The White lead turns round at 12 players: 0.03 for the
  top half becomes 0.16 for the bottom half.
* **A pairing is harder to predict by hand.** From round 2 on the order inside a
  score group follows from everybody's opponents, not from the numbers alone.
* **It takes longer to compute**, though nobody has to wait for it. The slowest round
  of a tournament on an M1 Pro: 3 ms with 60 players, 26 ms with 250, 0.04 s with
  500, 0.13 s with 1,000. Dutch mostly takes 2 to 15 ms. The slowest round seen with
  1,000 players took 0.3 s. How that was done: [performance.md](performance.md).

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
* **Alternating 5.2.4**, by the higher ranked player's number, as 5.2.5 does. It
  shares the refusals between high and low seeds but gives high seeds more Whites
  still: 0.29 instead of 0.19 with 60 players.
* **The extra White of the last round for whoever has more on their bar.** Doubles
  the players refused twice or more, from 7 to 14%.
* **A livelier start.** With a wide field 90% of the games of round 1 have a
  favourite who can expect more than 90%. A virtual point for the top half in round
  1 halves that and moves it to round 2 (47 -> 84%). FIDE's Baku acceleration takes
  the whole tournament from 32 to 30% but doubles the games between different
  scores, from 14 to 28%.
* **Balancing the opponents without the halves.** Evens them out more (much harder
  opponents 20.7 -> 16.5% with 60 players) but the final order gets 0.6 to 0.9
  points worse.
* **Rules 1 to 3 instead of C14 to C21**, or one criterion for all twelve. The
  results are the same within half a point, a little worse for the same float two
  rounds running (7.5 -> 7.8%). A shorter list, but then not all of FIDE's criteria
  come first any more. Taking C14 to C21 out of plain Dutch does hurt: 7.4 -> 16.5%.
* **Another choice of who gets the bye**, after FIDE's criteria: whoever has most on
  their bar, whoever had the hardest opponents, the lowest or the highest number, or
  a bye that does not count as a downfloat. A third to a half of the byes have only
  one candidate. Giving it to the highest bar sent 9% of the byes to somebody else
  with 31 players and changed nothing: the final order +0.01 +- 0.09 (1,800
  tournaments), 4 or more on the bar 5.4% both ways. The other four gave no gain
  either.
* **Counting a high bar extra heavily**, squared or cubed: changes 1 round in 300.
* **One more round**, for comparison: 0.3 to 0.6 points.

## What is not known

* No tournament has been played with it. The real ones above were only paired again,
  and they were online, with many players leaving.
* The big comparison has no absences or forfeits (the check against the lab has).
* Engine and lab have the same author. They would share a wrong idea of a rule.

## When is it done?

**The five rules are frozen since 24 December 2026.** From here on the pairings do
not change, except to mend a mistake or when real tournaments show something the
simulations do not.

A proposal for version 1.0. The lines were drawn after the figures were known.

| | done when | today |
|---|---|---|
| Fairer | from 30 players on: refused twice or more at least halved, 4 or more on the bar at least a quarter lower, no half of the seeding more than 0.1 ahead in colours | yes, simulated |
| No worse | score differences and final order: no loss that matters | yes, simulated; the order is slightly better |
| Right | 100,000 rounds with all rules, two implementations, no difference | yes: 178,902 |
| Fast | a round in under 1 second with 1,000 players | yes: 0.13 s, at worst 0.3 s |
| On paper | the rules in the style of C.04.3, complete enough to program from | written: teapot-rules.md; nobody else has programmed from it |
| Real | 20 real tournaments replayed, and one played with it that the arbiter would do again | half: 20 replayed, online ones |

Up to the freeze a rule was only added if it made something measurably fairer in
nearly every field and nothing measurably worse. Of the ideas so far five passed;
the others are above.
