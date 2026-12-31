# A family becomes callable after selection

Run this from the planning tree with `MOJJ` set to the path of a Mojj
checkout containing commit `a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e`
and an installed Pixi environment.

```sh
python3 -B research/family-demo/run.py "$MOJJ"
```

The [launcher](run.py) extracts the pinned source from Git to a temporary
directory, copies the [Mojo demo](demo.mojo) and [checked arithmetic](../native-families/deferred.mojo)
beside each other, then runs Mojo with Pixi installs disabled. It leaves
the checkout untouched. Tested on macOS arm64 with Mojo 1.1.0.

```text
double unavailable in extractor: polynomial at byte 0 ('double'): unsupported scalar word or role
identity plus identity -> v(x) = 2*x -> p(x) = x^2 + C
through 3 11 -> p(x) = x^2 + 2 and p(5) = 27
identity twice integrated -> p(x) = x^3/6 + C1*x + C2
through 6 42 19 -> p(x) = x^3/6 + x and p(3) = 15/2
3 plus square, integrated three times -> p(x) = x^5/60 + x^3/2 + C1*x^2/2 + C2*x + C3
through -1 209/60 -41/12 -1/3 -> p(x) = x^5/60 + x^3/2 + 3*x^2/2 - 2*x + 1/2
p(2) = 211/30
Verified sharing, fresh slots, derivatives and expected errors.
```

**The acceptance example still has a blocker.** The native
`CheckedPolynomial` extractor rejects `double`. The demo reports that
failure, then uses an independently extracted `identity plus identity`.
It never rewrites a failed input. The proposed `through` lines show how to
read the data. Mojo passes an exact point and a separate vector of
fractions. There is no new input grammar.

## One expression can use local constants

For a single chain of integrations, use the checked polynomial and depth.
A complete vector at one point selects a callable member directly. The
printed labels only describe the open coefficients of this expression.

```mojo
var x = CheckedPolynomial("identity")
print(unbound(x, 2))                            # x^3/6 + C1*x + C2
var curve = through(x, 2, q(6), [q(42), q(19)])
print(formula(curve))                          # x^3/6 + x
print(number(curve(q(3))))                     # 15/2
```

This path requires no scope, identity allocator or binding table. A member
holds the base and solved derivatives at zero. The demo checks all three
examples above and recovers the same curve from 25/48 and 9/8 at 1/2.
It accepts a degree-32 result, rejects degree 33, and tests a short vector
and depths 0 and 4. Both paths share the solver step and renderer, so
the comparisons test their wiring. The [independent reference](../anchoring/README.md)
checks the mathematics separately. The [CLI](../try-math/) still exercises
the original path.

**The first failure is a joint constraint on open choices.**
Two independent calls for p″(x) = x can ask for slopes 19 and 20 at 6.
If the curves share the same first integral, that pair is inconsistent.
The demo accepts the independent calls and rejects the shared pair.
Use local constants until a user needs to preserve such sharing across
branches. If a future phrase joins branches, the same issue arises
within one expression.

## What the demo verifies

* A family stores ascending integer coefficients and newest-first slot
  identities. Only a selected `Member` implements a call. A copy accepts
  the same choices. A new integration needs its own value, even for zero.
* Selection [solves from the highest derivative down](../anchoring/README.md)
  in a copy of the prior bindings. For a shared first integral, two
  children can have different values at 6 but must agree on the slope.
  Differentiation drops the newest slot and preserves all other identities.
* The renderer integrates an ordinary coefficient array successively,
  using symbolic factors for any open slots. Evaluation uses deferred
  scaling independently. Both use exact fractions. The third case exercises
  the depth limit and fractional initial conditions away from zero.
* Negative tests cover `sin`, absent choices, a short vector, inconsistent
  prior bindings, a fourth integration, a depth-zero member request and
  foreign contexts with matching local serials. The difference between a
  requested value and its offset is formed in signed 128-bit arithmetic.
  This lets MIN minus MIN give zero without first negating MIN in 64 bits.

## Limits

The two demo contexts have explicitly assigned, distinct numbers.
Reusing a number with a reset serial could alias independent slots.
The trial's public fields and fieldwise constructors do not enforce the
invariants needed by a reusable API. If shared choices become a requirement,
use opaque identities across contexts. Printed C labels are
local to one formula and cannot establish identity across formulas.

This trial removes integration layers only. It does not implement
differentiation at depth zero, solving incomplete constraint systems,
a general authored-expression printer, parser changes or a production
callable verb. The domain is one global univariate polynomial. Degree,
depth and intermediate overflow restrictions follow the
[native arithmetic trial](../native-families/README.md).
