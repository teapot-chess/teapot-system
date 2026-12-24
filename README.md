# The Teapot system

> **Licence: reference source only.** Copyright 2026 Jorian Burssens. This code
> is published under the [Microsoft Reference Source License (Ms-RSL)](LICENSE):
> you may read it. You may not run, copy, modify or distribute it.

A Swiss pairing system for chess: the FIDE Dutch system, with five rules added.
**It remembers everybody's bad luck for the whole tournament, and shares it out.**

**Floats.** In a Swiss tournament some players have to meet somebody on another
score. They "float" down to a weaker group or up to a stronger one. The Dutch
system avoids doing that to the same player again, but it only looks back two
rounds. After that a float is forgotten, and the same player can be sent the same
way again while somebody next to them never went. The Teapot system counts all of
them: when FIDE's own criteria leave a choice, the player who has floated that way
least often goes.

**Colours.** Not everybody can get the colour they are due. The Dutch system
keeps the number of refusals low, but does not look at who was refused before. The
Teapot system does: when two players are due the same colour equally strongly, the
one refused more often so far gets it.

**The bar.** Every float and every refused colour puts one on a player's bar. If
there is still a choice, the next bad luck goes to the lowest bars.

**White for the lower ranked.** When nothing at all tells two players apart, the
Dutch system gives the higher ranked one the colour they are due. High seeds end up
with more Whites. In the Teapot system the lower ranked player gets White.

**The opponents.** Two players can finish on the same score after very different
opponents. In the Teapot system the upper half of a score group still meets the
lower half, but whoever has had strong opponents so far gets a weaker one now.

## What it changes

Simulated tournaments, the same players and the same luck for both systems,
FIDE Dutch -> Teapot:

| field | floated the same way twice or more | refused their colour twice or more | 4 or more on the bar | extra Whites, top half over bottom half | pairs of players in the right final order |
|---|---|---|---|---|---|
| 30 players, 7 rounds | 31.2% -> 25.6% | 13.7% -> 4.8% | 15.7% -> 11.4% | 0.21 -> 0.02 | 83.0% -> 83.4% |
| 60 players, 9 rounds | 24.1% -> 14.2% | 17.8% -> 6.0% | 14.0% -> 9.3% | 0.18 -> 0.02 | 84.7% -> 85.2% |
| 61 players, 9 rounds | 25.3% -> 13.8% | 14.3% -> 5.7% | 9.9% -> 5.8% | 0.18 -> 0.02 | 84.7% -> 85.1% |
| 120 players, 9 rounds | 10.0% -> 3.9% | 12.0% -> 1.9% | 4.4% -> 2.3% | 0.23 -> 0.02 | 85.1% -> 85.7% |

There is as much bad luck as before; it is shared more evenly. The new criteria come
after all of FIDE's, so in a bracket they only choose between pairings that FIDE
calls equally good. The price: fewer players have no bad luck at all, the same
colour twice in a row happens up to a tenth more often, a pairing is harder to
predict by hand, and a round takes longer to compute: 0.13 seconds with 1,000 players,
0.3 at worst. Tournaments of a dozen players gain little.

So the Teapot system is fairer in who has to float, who has to give up a colour and
who gets the strong opponents. The final order is slightly better too, by less than
what one more round usually gives.

* [The complete rules](docs/teapot-rules.md), numbered like FIDE's C.04.3.
* [All numbers](docs/teapot-system.md), the checks, what was tried and left out, and
  what is not known yet. It includes Mario Held's comparison of Dubov and Dutch,
  repeated with Teapot in Dubov's place.

## Status

An experiment. The five rules are frozen since 24 December 2026: the pairings only
change to mend a mistake, or when real tournaments show something the simulations do
not. With all five it has been compared with a second implementation on 178,902 random
rounds, and on every position that four rounds with 5 to 8 players can give, without a
difference. Both have the same author.

Twenty real tournaments were paired again with it. None has been played with it yet.
**It is not a FIDE system**: a tournament paired with it is not paired by the Dutch
system.

## In the code

This is a copy of [Ainalrami](https://github.com/teapot-chess/Ainalrami) 0.62.0,
a FIDE pairing engine in Elixir, with its history. The modules keep their names.
The rules are options, and without them the engine pairs plain FIDE Dutch:

```elixir
Ainalrami.Pairing.pair_next_round(players,
  float_memory: :after_c21,
  colour_memory: :both,
  bad_luck: true,
  colour_tie: :lower_white,
  opposition: true
)

# everybody's bar, for any tournament
Ainalrami.Pairing.bad_luck(players)
```

* `lib/ainalrami/pairing.ex`: the engine; the rules are `float_memory_rungs/5`,
  `colour_memory_rung/5`, `bad_luck_rung/5`, `opposition_rungs/5` and two places in `choose_colour/3`
* `float_memory_test.exs`, `colour_memory_test.exs`, `bad_luck_test.exs`,
  `lower_white_test.exs` and `opposition_test.exs` in `test/ainalrami/`: rounds where they matter
* `lab/`: the same rules written a second time, and in `lab/teapot/` the scripts
  behind the numbers above
* [`teapot/`](teapot/README.md): the system as a package with names of its own, to use
  next to Ainalrami in one program

Everything else about the engine is in Ainalrami's own README.

## Licence

Copyright 2026 Jorian Burssens. Published as reference source under the
[Microsoft Reference Source License](LICENSE) (Ms-RSL), like Ainalrami. You may
read it; you may not run, copy, modify or distribute it. Want to try it in a
tournament? Open an issue. See also [NOTICE](NOTICE).
