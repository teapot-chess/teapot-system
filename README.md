# The Teapot system

> **Licence: reference source only.** Copyright 2026 Jorian Burssens. This code
> is published under the [Microsoft Reference Source License (Ms-RSL)](LICENSE):
> you may read it. You may not run, copy, modify or distribute it.

A Swiss pairing system for chess: the FIDE Dutch system, with four rules added.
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

## What it changes

Simulated tournaments, the same players and the same luck for both systems,
FIDE Dutch -> Teapot:

| field | floated the same way twice or more | refused their colour twice or more | 4 or more on the bar | extra Whites, top half over bottom half |
|---|---|---|---|---|
| 30 players, 7 rounds | 31.2% -> 25.4% | 14.2% -> 5.0% | 16.0% -> 11.0% | 0.19 -> 0.02 |
| 60 players, 9 rounds | 23.7% -> 14.9% | 18.1% -> 6.3% | 14.1% -> 9.1% | 0.20 -> 0.08 |
| 61 players, 9 rounds | 25.6% -> 15.0% | 14.2% -> 5.9% | 10.0% -> 5.6% | 0.17 -> 0.08 |
| 120 players, 9 rounds | 9.8% -> 4.1% | 12.0% -> 1.4% | 4.3% -> 2.0% | 0.19 -> 0.07 |

There is as much bad luck as before; it is shared more evenly. Score differences
and the final ranking stay the same, as far as the simulations can tell. The new
criteria come after all of FIDE's, so in a bracket they only choose between
pairings that FIDE calls equally good. The price: fewer players have no bad luck at
all, the same colour twice in a row happens up to a tenth more often, and a round
takes longer to compute. Tournaments of a dozen players gain little.

So the Teapot system is fairer in who has to float and who has to give up a
colour. It is not better at finding the strongest player, and it does not claim to
be.

The exact rules, all numbers, the checks and what is not known yet:
[docs/teapot-system.md](docs/teapot-system.md).

## Status

An experiment. With all four rules it has been compared with a second
implementation on 127,997 rounds without a difference, but every tournament so far was simulated. **It is
not a FIDE system**: a tournament paired with it is not paired by the Dutch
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
  colour_tie: :lower_white
)

# everybody's bar, for any tournament
Ainalrami.Pairing.bad_luck(players)
```

* `lib/ainalrami/pairing.ex`: the engine; the rules are `float_memory_rungs/5`,
  `colour_memory_rung/5`, `bad_luck_rung/5` and two places in `choose_colour/3`
* `float_memory_test.exs`, `colour_memory_test.exs`, `bad_luck_test.exs` and
  `lower_white_test.exs` in `test/ainalrami/`: rounds where they matter
* `lab/`: the same rules written a second time, and in `lab/teapot/` the scripts
  behind the numbers above

Everything else about the engine is in Ainalrami's own README.

## Licence

Copyright 2026 Jorian Burssens. Published as reference source under the
[Microsoft Reference Source License](LICENSE) (Ms-RSL), like Ainalrami. You may
read it; you may not run, copy, modify or distribute it. Want to try it in a
tournament? Open an issue. See also [NOTICE](NOTICE).
