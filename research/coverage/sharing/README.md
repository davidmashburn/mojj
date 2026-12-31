# Can one local name rescue the six oversized replays?

**Yes, for all six.** In the [315 diagrams](../REPLAY.md), replacing one
repeated call with a name let Mojj parse the definition's right side and
the final sentence separately. Keeping the other 309 inline is enough.

For example, the following diagram names the input extended by a sentinel.
The same call appears twice under `numpy.argmax` and once as the right
argument of `gather`. Naming just the two `numpy.argmax` calls would still
leave two copies of the extended input.

```text
part1 is «append»(«identity»(X), «divide»(«_1.0:»(X), «0.0:»(X)))
«append»(«gather»(«numpy.argmax»(part1), part1), «copy»(«unequal»(«iota»(«tally»(X)), «numpy.argmax»(part1)), «identity»(X)))
```

That takes **219 bytes** instead of 326. The corresponding Mojj replay
takes 224 instead of 347. Both totals include `part1 is ` and the newline.

| When to name a call | Named diagrams | Parsed of 315 | Diagram bytes | Mojj replay bytes |
| --- | ---: | ---: | ---: | ---: |
| Never | 0 | 309 | 27,183 | 28,232 |
| Only after a 64-node error, `part1` | 6 | 315 | 26,429 | 27,438 |
| Every repeat-bearing diagram, `part1` | 83 | 315 | 25,722 | 26,398 |
| Only when shorter, `part1` | 46 | 315 | 25,460 | 26,312 |
| Only when shorter, `t` | 83 | 315 | 24,630 | 25,306 |

The name matters. Forcing `part1` made 37 diagrams longer by 262 bytes
in total. For example, `«abs»(«divide»(«0.0:»(X), «0.0:»(X)))` goes from
45 to 54 bytes. With `t` it takes 42. These byte counts cannot tell us
whether following a reference is worth the interruption.

## What was checked

The trial tries each distinct repeated call subtree, replacing every
occurrence of that subtree. It picks the smallest complete UTF-8 display,
breaking ties in traversal order. Inputs and literals alone are ineligible.
For either name, **19 of the 206 alternatives** still exceed 64 nodes.
The shortest choice worked in every case here. Check each line before
relying on that result for another corpus.

The reader decodes each emitted diagram and expands the local back to the
exact inline diagram. Expanding the reconstructed Mojj sentences also
recovers the [original replay](../replay.py) byte for byte. The coverage
assignment pattern splits off the name. The native session parser checks
the remaining expressions as nouns and reports every name position. Each
display starts with only `sample` for `X`, and the trial checks that the
local is fresh. No live session, evaluation, error order or reader study
was involved. A repeated call in a display implies no shared computation.

Run `python3 -B research/coverage/sharing/trial.py ../mojj ../moxi` from
the planning checkout with the existing Pixi environment. It uses the
[coverage probe](../trial.py) with Mojj `a65aa6b5` and Moxi `f8d02152`.
