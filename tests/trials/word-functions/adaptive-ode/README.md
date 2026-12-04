# Accepted state determines the next ODE problem

The [recursive poem](recursive.mojj) first settles one trial and then uses that
returned value to choose the next problem:

```text
settle candidate is
    choose (settled candidate)
           candidate
           (settle (shrink candidate))

solution state is
    choose (finished state)
           (report state)
           (solution (grow (settle (trial state))))
```

`trial` computes an Euler prediction and a Heun correction for a scalar forward
ODE. Their absolute difference is the error estimate. A trial is accepted when
that estimate is at most `atol + rtol * max(abs(y), abs(corrected))`.
`shrink` retries a rejected trial with a smaller step while retaining the last
accepted time and value. `grow` consumes the accepted correction, advances time,
and chooses the next step from its error. The next derivative evaluations use
that returned value. The next problem therefore cannot be scheduled before
the preceding accepted result exists.

The [iteration poem](iterate.mojj) describes the same dependency with two loops:

```text
solution is
    iterate trial
    retry shrink until settled
    next grow
    until finished
    yield report
```

Both files are actually read and evaluated. They share the calculations and
trace recording in [rules.py](rules.py). [explicit.py](explicit.py) implements
the two loops; [poem_eval.py](poem_eval.py) supplies parameter binding, lazy
`choose`, and recursive calls. Its tail calls reuse the evaluator's frame.
This extends the earlier single-definition reader only as needed for the two
bindings here. It is an experimental Python interpreter, not native Mojj.
The poems expose scheduling; the numerical formulas and controller remain
Python vocabulary. No compiler support or new library primitive is implied.

Run from the repository root:

```sh
python3 -B tests/trials/word-functions/adaptive-ode/compare.py
```

Every case compares final result bits and every attempt's input state, step,
prediction, correction, error, tolerance and accept/reject decision. Every
accepted trial must feed its corrected value and time to the next trial. Every
rejected trial must preserve the accepted state. Function evaluations are
counted, with two per attempted step. Closed-form solutions independently check
the shared kernel, as does the known one-step result `1 -> 0.905` for `y' = -y`
with `h = 0.1`.

| ODE and interval | Accepted steps | Rejected trials | Evaluations | Absolute error |
| --- | ---: | ---: | ---: | ---: |
| `y' = -y`, `y(0) = 1`, `[0,2]` | 157 | 2 | 318 | 7.39e-6 |
| `y' = -2ty`, `y(0) = 1`, `[0,2]` | 288 | 5 | 586 | 3.79e-6 |
| `y' = y(1-y)`, `y(0) = 0.1`, `[0,4]` | 144 | 5 | 298 | 4.20e-5 |
| Logistic, `grow` replaced by `cautious` in both poems | 183 | 3 | 372 | 2.62e-5 |
| Decay, tolerances 100 times tighter | 1,569 | 3 | 3,144 | 7.34e-8 |

The normal controller uses `0.9 * sqrt(tolerance/error)`, capped at a factor of
2 for accepted steps and 0.5 for rejected steps, with a factor floor of 0.1.
For zero estimated error it uses the relevant cap. `cautious` changes only
accepted growth to safety 0.7 and cap 1.25. Editing that word changes the
trajectory and result in both readers, while preserving their agreement and
the oracle checks. These observed global errors are fixture checks, not a
global error guarantee from the local tolerance.

Trial-count and accepted-step caps, a minimum proposed step, time stagnation,
and nonfinite output each return an explicit failure status with the last
accepted state. A final endpoint clip may be shorter than the minimum proposed
step. Tests deliberately hit every failure exit and also cover a zero interval,
zero trial budget, invalid inputs, and lazy branch selection. An independent
one-million-node evaluator budget bounds arbitrary recursive source; a deliberate
infinite poem hits a smaller test budget. The successful 1,569-step case exercises
tail recursion beyond Python's usual call-stack depth.

This case goes beyond the fixed two-child split/fold experiment: a returned
numerical state chooses subsequent work. It still has a direct two-loop
description, so it supplies no reason by itself to require a fixed-point
combinator or prefer recursion for execution. Native lowering, native timings,
vector systems, stiff solvers, dense output and backward integration were not
tested. The trial changes no core library code; core `pixi` checks were skipped.
