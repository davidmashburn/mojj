# Integrate a captured derivative once

A Poem display can recover a non-polynomial family without searching for
an antiderivative. Require the **whole verb** to be a derivative. Use the
[notation probe](../notation/) to retain the operand F and check its shape
together with Mojj's generated derivative. For real scalar functions on
all of ℝ, each accepted F is smooth and total. If P′ = F′ then P − F has
zero derivative everywhere, so the mean value theorem makes it constant.
Through (a, b) the unique member is F(x) + b − F(a).

| Phrase | Generated | Family | Through (0, 2) |
| --- | --- | --- | --- |
| `(square of sin) derivative` | 2 sin(x) cos(x) | sin²(x) + C | sin²(x) + 2 |
| `square derivative of sin` | 2 sin(x) | declined | — |
| `square of sin derivative` | cos²(x) | declined | — |
| `square derivative derivative` | 2 | 2x + C | 2x + 2 |
| `increment derivative` | 1 | (x + 1) + C | (x + 1) + 1 |
| `decrement derivative` | 1 | (x − 1) + C | (x − 1) + 3 |

Composition at the root defeats this rule even when an integral exists.
Peel only the outer derivative, checking the inner capture too. The last
two rows give the same family and the same selected x + 2. Each C is local
to its row. Generated 1 alone cannot recover the original offset.

[The trial](trial_ftc.py) lists six exact pairs of native tree shapes and
F(0). The remaining two pairs are sine → cosine and square → twice.
The chain rule gives the first row. The elementary derivatives of x²,
2x and x ± 1 give the polynomial rows. Unknown pairs such as double and
selector 7 (tanh) are declined despite being smooth. Mojj already rejects
the quotient x²/sin(x) and selector 3 (tan). A disconnected domain could
need a different constant on each interval.

## Replay

From the planning worktree with Mojj's Pixi environment installed, run

```sh
python3 -B research/fundamental/trial_ftc.py ../mojj
```

This archives `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e` locally and
uses the same instrumented parser as [try-math](../try-math/). It checks
13 fixtures, then removes an inner capture and substitutes a wrong operand
to test rejection. Native Float64 checks at 0.5 distinguish the first three
verbs. They cannot prove the real theorem. For example, x + 1 rounds back
to x at 2⁵³ in binary64. The display assumes exact reals throughout.
Only the fixed anchor uses the tabulated exact values. No general
integration, executable family, session, Moxi rendering or syntax change.
