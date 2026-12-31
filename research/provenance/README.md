# Which definition does a derivative describe?

For a saved verb, parse the stored `Definition.resolved` with its modifier
declarations intact. Show `Definition.authored` separately as the right-hand
side the user wrote. Reinterpreting that text today can change the answer or
even make a valid verb look invalid.

## Native prompt evidence

```text
rate is square
speed is rate derivative
alias is speed
modifier slope f is f derivative
tangent is rate slope
```

| Later change | Saved calls at 3 | Fresh expression at 3 |
| --- | --- | --- |
| `rate is double` | `alias` and `tangent` each give 6.0 | `rate derivative` and `rate slope` each give 2.0 |
| `rate is 11` | `speed` and `tangent` each give 6.0 | Even inspecting `rate derivative` fails at byte 5 |
| Imported `woods` rebinds its own `rate` to `double` | `woods.frozen` gives 6.0 | `woods.rate woods.slope` gives 2.0 |

The formal `f` shadows an existing `f is double` in both scopes. Rebinding
the session's `f` to 9 leaves the saved result intact. The rejected assignment
`speed is floor derivative` reports byte 0 and preserves the earlier definition,
trace and value. An unknown `unsure` parses as a noun. Neither it nor the
modifier `slope` has an authored verb definition.

## What a read-only view can show

```text
speed is rate derivative       alias is speed
bound as (square) derivative   bound as (square) derivative
math     D[t -> t^2](x)        math     D[t -> t^2](x)
```

The math row is proposed. Both traces are identical. Neither can recover
the alias chain. The prompt stores strings, so the [notation trial](../notation/)
would need to build its tree from the saved parser input. See the pinned
[prompt](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/bin/mojj#L107-L204),
[definition lookup](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/bin/mojj_modules.py#L182-L203)
and [range remapping](https://github.com/davidmashburn/mojj/blob/a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e/bin/mojj_modules.py#L218-L239).
For a fresh phrase use the ordinary current-scope expansion.

Only annotate the displayed source whose ranges were measured. In ASCII,
`derivative` occupies [5,15) in the authored body and [9,19) after expansion.
The derived group in `tangent` spans [33,47) after its declaration. In
`woods.frozen` it spans [39,59) after the prompt restores qualified names.
Use the prompt's range remapping for display. A jump from an expanded token
to a historic definition would need a source map recorded at binding time.

## Replay

From the planning checkout with the existing Pixi environment (tested on
Mojo 1.1.0), run `python3 research/provenance/trial.py ../mojj`. It archives
Mojj `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` locally, routes nested Mojo
commands to the activated tools and drives the archived prompt in a temporary
directory. Allow a few minutes for compilation.

Each inspection gets no REPL handle and must leave the serialized Python
module registry unchanged, including on failure. Assignments and numerical
checks use the native session. This tests session isolation for these cases.
Compiler caches, Unicode ranges, arbitrary modifier dependencies and other
runtimes were outside the check.
