# Adaptive Simpson integration in two experimental poems

[adapt.mojj](adapt.mojj) names the integral and calls it on each child interval. [split.mojj](split.mojj) gives the same traversal as a binary split and fold. The supplied readers actually evaluate these files. Changing `plus` to `minus` changes the returned value in both arms while preserving the visit trace.

The recursive reader supplies parameter binding, self-reference and lazy branch selection. The structured reader supplies an explicit depth-first stack. Both use the same Python operations for halves, tolerance, integration estimates and addition. Each visited interval computes a whole Simpson panel and two half-panels. An accepted leaf returns the refined estimate with the usual one-fifteenth correction. Each child gets half its parent’s tolerance. A depth cap returns a best-effort value and the trace counts every unresolved leaf. This trial recomputes samples to make work counting straightforward.

Run from the repository root with `python3 -B tests/trials/word-functions/adaptive/compare.py`. The check compares result bits, ordered intervals visited, function evaluation counts, leaf depths and cap counts. The three converged cases also check against closed-form integrals. The fourth deliberately exhausts its depth budget. All execution in this directory uses Python. The experiment answers an expressiveness question and supplies no native recursion timings.

| Integrand | Visits | Evaluations | Leaf depths | Capped leaves | Absolute error |
| --- | ---: | ---: | --- | ---: | ---: |
| x² on [0,1] | 1 | 9 | 0 | 0 | 0 |
| sin(x) on [0,π] | 59 | 531 | 4–5 | 0 | 2.05e−12 |
| exp(−30x) on [0,1] | 77 | 693 | 1–8 | 0 | 3.45e−9 |
| exp(−30x), depth cap 2 | 5 | 45 | 1–2 | 2 | 8.77e−4 |

The experiment fixes the two-child branching pattern. Irregular arity, mutual recursion, side effects and alternate summation orders remain open.
