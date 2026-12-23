# The Teapot system

> **Licence: reference source only.** Copyright 2026 Jorian Burssens. This code
> is published under the [Microsoft Reference Source License (Ms-RSL)](LICENSE):
> you may read it. You may not run, copy, modify or distribute it.

A Swiss pairing system for chess: the FIDE Dutch system, with two rules added.
**It remembers every float and every refused colour for the whole tournament.**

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

## What it changes

Simulated tournaments, the same players and the same luck for both systems. The
share of players it happened to twice or more:

| field | floated the same way: Dutch | Teapot | refused their colour: Dutch | Teapot |
|---|---|---|---|---|
| 30 players, 7 rounds | 31.2% | 25.9% | 14.2% | 6.4% |
| 60 players, 9 rounds | 23.7% | 14.8% | 18.1% | 8.1% |
| 61 players, 9 rounds | 25.6% | 15.3% | 14.2% | 5.9% |
| 120 players, 9 rounds | 9.8% | 4.4% | 12.0% | 2.8% |

There are as many floats and refusals as before; they are shared more evenly.
Score differences and the final ranking stay the same, as far as the simulations
can tell. The new criteria come after all of FIDE's, so in a bracket they only
choose between pairings that FIDE calls equally good. The price: more
players are refused once, and the same colour twice in a row happens about a tenth
more often.

So the Teapot system is fairer in who has to float and who has to give up a
colour. It is not better at finding the strongest player, and it does not claim to
be.

The exact rules, all numbers, the checks and what is not known yet:
[docs/teapot-system.md](docs/teapot-system.md).

## Status

An experiment. It has been compared with a second implementation on 125,000
rounds without a difference, but every tournament so far was simulated. **It is
not a FIDE system**: a tournament paired with it is not paired by the Dutch
system.

## In the code

This is a copy of [Ainalrami](https://github.com/teapot-chess/Ainalrami) 0.62.0,
a FIDE pairing engine in Elixir, with its history. The modules keep their names.
The rules are options, and without them the engine pairs plain FIDE Dutch:

```elixir
Ainalrami.Pairing.pair_next_round(players, float_memory: :after_c21, colour_memory: :both)
```

* `lib/ainalrami/pairing.ex`: the engine; the rules are `float_memory_rungs/5`,
  `colour_memory_rung/5` and one line in `choose_colour/3`
* `test/ainalrami/float_memory_test.exs` and `colour_memory_test.exs`: rounds
  where they matter
* `lab/`: the same rules written a second time, and in `lab/teapot/` the scripts
  behind the numbers above

Everything else about the engine is in Ainalrami's own README.

## Licence

Copyright 2026 Jorian Burssens. Published as reference source under the
[Microsoft Reference Source License](LICENSE) (Ms-RSL), like Ainalrami. You may
read it; you may not run, copy, modify or distribute it. Want to try it in a
tournament? Open an issue. See also [NOTICE](NOTICE).
