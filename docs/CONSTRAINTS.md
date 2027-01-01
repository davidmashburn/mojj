# Local equality constraints

`mojj.constraints.solve` finds a nearby point satisfying a small system of
smooth equations. The seed selects a branch. For a circle of radius five and
the line x = 3, starting at (3, 3) finds (3, 4). Starting at (3, −3) finds
(3, −4). Starting exactly on the x axis can stall even though both roots exist.

```mojo
from mojj.constraints import Constraints, Termination, solve


@fieldwise_init
struct CircleLine(Constraints):
    def residual(self, p: List[Float64]) raises -> List[Float64]:
        return [p[0] * p[0] + p[1] * p[1] - 25, p[0] - 3]

    def jacobian(self, p: List[Float64]) raises -> List[Float64]:
        return [2 * p[0], 2 * p[1], 1, 0]


def main() raises:
    var result = solve(CircleLine(), [3., 3.], [1e-8, 1e-9])
    print(result.point, result.errors, result.rank, result.iterations)
    if result.reason == Termination.FEASIBLE:
        print("both constraints satisfied")
```

## Interpreting a solution

Supply one positive tolerance per residual in its original units. Here the
first tolerance measures squared length and the second measures length.
For m errors and n coordinates, return m signed errors and m × n derivatives
flattened by row, with coordinates in seed order. Prepare the model before
calling `solve`. The solver evaluates trial residuals separately and recomputes
derivatives only after accepting a point.

The solver returns the first point that meets every tolerance, even if its
weighted residual norm grew. Otherwise it returns the point with the lowest
weighted norm reached. Signed `errors` use the original units.
`iterations` counts attempted steps, including rejections. Always check `reason`.

| Termination | Meaning |
| --- | --- |
| `FEASIBLE` | Every absolute error is within its own tolerance, possibly at the seed. |
| `STALLED` | The linearization provides no useful step, or arithmetic can no longer resolve progress. |
| `ITERATION_LIMIT` | The trial budget ran out (default 100). |

A stall gives no proof of inconsistency. With the tolerances above, the
singular seed (3, 0) stalls near (3.80187, 0) with rank one. Changing the line
to x = 6 makes the equations incompatible. From (3, 3) the fit then approaches
(5.46636, 0) with errors about (4.88111, −0.53364). Changing the relative
tolerances changes this compromise.

`rank` estimates the rank of the **undamped**, tolerance-scaled Jacobian
at the returned point. Column-pivoted QR counts pivots larger than
`rank_rtol` (default 1e−12) times the largest initial column norm. Near
the x axis a tiny nonzero y can still give rank two. At a regular point
on the circle alone, rank one leaves one local degree of freedom. Repeating
that row increases its weight without increasing rank.

## Step and limits

Divide each error and its derivative row by the same tolerance to get r and
J. Use Givens rotations and back substitution on the augmented system

```text
[ J ] d ≈ [−r]
[ μI]     [ 0]
```

The initial μ is 0.01 times the Frobenius norm of J. Compare the observed
drop in squared residual norm to the drop predicted by r + Jd. For infeasible
trials, accept positive gain, double μ below 0.25 gain and halve it above 0.75.
For example, from (3, 0.1) an undamped Newton step would send y to 80.05. The solver
rejects its first overshoot, increases damping and recovers the positive root.

Use coordinates of comparable scale. This is a dense local method with
isotropic damping and no bounds, global search, or contact logic. Invalid
dimensions, nonfinite data and model exceptions raise errors. Choose a
seed and scaling for which trial evaluations are defined.

## Reproduce the checks

From the repository root, run the numerical tests and optionally compare
all six combinations of lines x = 3, 6 and seed heights −3, 0, 3 against
SciPy with identical row weights and analytic derivatives.

```sh
pixi run mojo run --fp-mode contract=off -I src tests/test_constraints.mojo
uv run --offline --no-project --with scipy python tests/constraints/compare_scipy.py
```

The second command needs a cached SciPy environment. It checks coordinates
and physical errors, allowing different iteration paths and stopping rules.

### Optional symbolic Jacobian

With the calculus checkout beside this repository, run
`sh examples/constraints/run-symbolic.sh ../mojj-calculus/src`. The script
temporarily exposes the solver and impulse modules under a separate import path.
The [example](../examples/constraints/symbolic.mojo) prepares the residual
and its derivative from the same expression before either solve.

<pre data-mojj="mojj"><code><em>radial</em> <em>is</em> ((<strong>square</strong> <ins>of</ins> <strong>left</strong>) <strong>plus</strong> (<strong>square</strong> <ins>of</ins> <strong>right</strong>)) <strong>minus</strong> <strong>25:</strong>
<em>vertical</em> <em>is</em> <strong>left</strong> <strong>minus</strong> <strong>3:</strong>
<em>errors</em> <em>is</em> <em>radial</em> <em>collect</em> <em>vertical</em>
<em>errors</em> <em>jacobian</em></code></pre>

At (3, 4), the rows are (6, 8) and (1, 0). The example checks these against
central differences. Multiplication by velocity (−4, 3) gives (0, −4), so
this motion is tangent to the circle and crosses the line. Divide the radial
derivative by twice the radius to get the rate of change of distance.
The example checks that rate against the actual distance joint row for
tangential, radial and mixed motion with a common drift. No calculus
checkout is needed for the numerical solver.
