# The Teapot package

The Teapot system as a library, for a program that already uses
[Ainalrami](https://github.com/teapot-chess/Ainalrami). It adds modules named `Teapot`
and replaces none: FIDE Dutch stays with Ainalrami, untouched.

```elixir
{:ainalrami, git: "https://github.com/teapot-chess/Ainalrami.git", tag: "v0.62.0", override: true},
{:teapot, git: "https://github.com/teapot-chess/teapot-system.git", ref: "<commit>", subdir: "teapot"}
```

```elixir
players = Ainalrami.Trf.parse(text).players

Teapot.pair_next_round(players, expected_rounds: 9)
#=> {:ok, [{12, 3}, {4, 15}, ..., {31, nil}]}    white first, nil is the bye

Teapot.bar(players)
#=> %{1 => %{floated_down: 1, floated_up: 0, refused: 1, total: 2}, ...}
```

It takes the number of rounds, the drawing of lots, a point system and forbidden
pairs. Bye preferences, soft pairs, an acceleration and proofs are refused, not
ignored: the rules say nothing about them.

**It is not a FIDE system.** A FIDE-rated tournament needs the permission of the
Qualification Commission first (C.04.2, 1.2). The rules to send along are in
[docs/teapot-rules.md](../docs/teapot-rules.md).

## The version

0.5.0: five rules, all frozen. The number is Teapot's own and says which rules
paired a round. It does not follow Ainalrami's, which goes up for reasons that have
nothing to do with these five, and an application may run this package on another
Ainalrami than the one named above.

1.0.0 waits for the last lines of
[When is it done?](../docs/teapot-system.md#when-is-it-done): a real tournament, and
somebody else who programs it from the rules.

## Where the code comes from

`lib/teapot/` is written by `sync.exs`: it takes the files of `../lib/ainalrami` that
differ from Ainalrami's own, and the bye preferences because they call the pairing
again, and gives them other names. Change those files, not these, and then:

```
cd teapot
elixir sync.exs write
```

The tests fail when that was forgotten. They also run the engine's own tests on the
package, with the published Ainalrami under it.
