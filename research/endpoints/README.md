# When does a definite integral still need a choice?

**Give the operation one family, two bounds and one set of bindings.**
Return the exact difference if it is determined. Otherwise identify only
the free parameters that can change the answer. Ordinary point evaluation
can still require a fully selected member. No new symbolic result type is
needed.

For a valid [zero-origin family](../family-demo/README.md), slot $j$ is
the initial derivative of order $j$, newest first. Its coefficient in
$P(b)-P(a)$ is $(b^j-a^j)/j!$. The slot identities are independent, so
one nonzero coefficient on a free slot is sufficient to change the result.

| Bounds | Which free slots still matter? |
| --- | --- |
| $a=b$ | None. Return zero after validating the request. |
| $a=-b$ and $a\ne b$ | Odd orders only. |
| Any other pair | Every order above zero. |

This follows because positive odd powers are injective on the reals and
positive even powers agree precisely at equal magnitudes. At depth three,
$P(x)=x^4/24+C_1x^2/2+C_2x+C_3$ gives $P(2)-P(-2)=4C_2$.
Knowing $C_2=3$ suffices to return 12. For $P(x)=x^3/6+C_1x+C_2$,
the difference from 0 to 1 still requires $C_1$.

Two boundaries matter. A sibling constructed with a fresh newest constant
can differ even at the same point. Never infer sharing from a printed
label. And symmetry refers to the origin of the independent parameters.
A free $(x-1)^2/2$ term has weight −4 from −2 to 2. Do not rebase unknown
slots as though they were fresh independent choices.

## Evidence

From the planning tree run `python3 -B research/endpoints/endpoints.py`.
The [oracle](endpoints.py) checks the table against explicit rational
coefficient differences and against ordinary polynomial integration with
each free identity perturbed separately. It reuses the
[reference arithmetic](../symbolic/families.py). The probes are decisive
here because each parameter enters linearly.

The sweep crosses depths 1–3, all binding masks and all ordered pairs from
−2, −1/2, 0, 1/2 and 2. The same 350 combinations are exercised on five
base polynomials. **990 of 1,750 rows gave numbers** and 760 needed
choices. Requiring a selected member rejected 615 of the numeric rows.
Ignoring just the newest slot still missed 200 equal-bound and 40 unequal
symmetric rows. These grid counts do not estimate usage.

## Checked arithmetic

Determine dependencies before computing powers. Compare reduced
denominators and widened signed numerators for opposite bounds. Omit
every proven-zero contribution, including bound terms, then use checked
endpoint evaluation and widened subtraction. Keep overflow explicit.

* At bounds $\pm(2^{63}-1)$ the linear weight exceeds signed 64-bit
  range. With slope $1/2$, the difference of the remaining linear terms
  fits exactly. Materializing the weight first would fail.
* For $P=x^2$ at $2^{32}$ and $2^{32}+1$, both endpoint values overflow
  although the difference $2^{33}+1$ fits. A factored calculation succeeds
  here. The simple checked evaluator can still reject this case.
* For $P=x$, going from 0 to the signed minimum fits. Reversing the bounds
  does not.

These are arbitrary-precision witnesses. No native endpoint implementation,
correlated constraints, disconnected domains or performance tests ran.
