# The Teapot system

> **Licence: reference source only.** Copyright 2026 Jorian Burssens. This code
> is published under the [Microsoft Reference Source License (Ms-RSL)](LICENSE):
> you may read it. You may not run, copy, modify or distribute it.

A Swiss pairing system for chess: the FIDE Dutch system, with one rule added.
**It remembers every float for the whole tournament.**

In a Swiss tournament some players have to meet somebody on another score. They
"float" down to a weaker group or up to a stronger one. The Dutch system avoids
doing that to the same player again, but it only looks back two rounds. After
that a float is forgotten, and the same player can be sent the same way again
while somebody next to them never went.

The Teapot system counts all of them. When FIDE's own criteria leave a choice, the
player who has floated that way least often goes.

## What it changes

Simulated tournaments, the same players and the same luck for both systems. The
share of players who floated the same way twice or more:

| field | FIDE Dutch | Teapot |
|---|---|---|
| 30 players, 7 rounds | 31.2% | 25.8% |
| 60 players, 9 rounds | 23.8% | 14.9% |
| 61 players, 9 rounds | 25.4% | 15.3% |
| 120 players, 9 rounds | 9.9% | 4.4% |

Score differences, colours and the final ranking stay the same, as far as the
simulations can tell. The new rule comes after all of FIDE's criteria, so in a
bracket it only chooses between pairings that FIDE calls equally good.

So the Teapot system is fairer in who has to float. It is not better at finding
the strongest player, and it does not claim to be.

The exact rule, all numbers, the checks and what is not known yet:
[docs/teapot-system.md](docs/teapot-system.md).

## Status

An experiment. It has been compared with a second implementation on 76,000
rounds without a difference, but every tournament so far was simulated. **It is
not a FIDE system**: a tournament paired with it is not paired by the Dutch
system.

## In the code

This is a copy of [Ainalrami](https://github.com/teapot-chess/Ainalrami) 0.62.0,
a FIDE pairing engine in Elixir, with its history. The modules keep their names.
The rule is an option, and without it the engine pairs plain FIDE Dutch:

```elixir
Ainalrami.Pairing.pair_next_round(players, float_memory: :after_c21)
```

* `lib/ainalrami/pairing.ex`: the engine; the rule is `float_memory_rungs/5`
* `test/ainalrami/float_memory_test.exs`: a round where it matters
* `lab/`: the same rule written a second time, and in `lab/teapot/` the scripts
  behind the numbers above

Everything else about the engine is in Ainalrami's own README.

## Licence

Copyright 2026 Jorian Burssens. Published as reference source under the
[Microsoft Reference Source License](LICENSE) (Ms-RSL), like Ainalrami. You may
read it; you may not run, copy, modify or distribute it. Want to try it in a
tournament? Open an issue. See also [NOTICE](NOTICE).
