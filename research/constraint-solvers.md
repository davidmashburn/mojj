# Which problem should a constraint solver solve?

Research snapshot, 1 January 2027 · [Proposed experiments](../plans/dynamics-and-statistics.md)

A hinged platform poses two useful questions. Where can I put the hinge so
these dimensions agree? What impulse keeps it attached when a box hits it?
The same local geometry can supply derivatives to both. Each question needs
its own solver and its own definition of success.

## What a caller can ask for

| Problem | Reference and relevant mechanism | Success means |
| --- | --- | --- |
| Contact or joint during a fixed tick | [Solver2D](https://box2d.org/posts/2024/02/solver2d/) projects accumulated impulses and reuses prior solutions. | A bounded update with measured residuals, drift and latency. |
| Sketch or mechanism at rest | [SolveSpace](https://solvespace.com/tech.pl) forms symbolic equations and applies a modified Newton method. [Ceres](https://ceres-solver.readthedocs.io/latest/nnls_solving.html) provides damped trust-region steps and dense or sparse linear algebra. | A configuration near the seed with each required residual within tolerance. A least-squares best fit can still violate requirements. |
| Interactive linear layout | [Kiwi](https://kiwisolver.readthedocs.io/en/latest/basis/solver_internals.html) implements incremental Cassowary-style constraints and floating-point priority strengths. | Required relationships hold while edits and preferences compete. Many weak preferences can outweigh a stronger one in Kiwi. Specify priority semantics before copying this API. |
| Convex quadratic objective with linear bounds | [OSQP](https://osqp.org/docs/) supports warm starts, cached factorizations and infeasibility detection. | Primal and dual residuals meet tolerances or the solver reports a specific failure or certificate. Suitable for a nearest feasible pose under linear constraints. |
| Discrete choices, scheduling, logic | [OR-Tools CP-SAT](https://developers.google.com/optimization/cp/cp_solver) uses integer constraints. It took gold in fixed, free and parallel categories in the [2026 MiniZinc Challenge](https://www.minizinc.org/challenge/2026/results/). | Return a feasible assignment, proven optimum, proven infeasibility or an explicit unknown when search runs out. Competition results apply to that benchmark set. |

Prioritize the first two. An incremental layout editor or a level generator
with integer choices would change the order. A single generic `solve` would
hide units, admissible inputs and what can be concluded from failure.

## First experiment — a bounded impulse row

Use a row J mapping generalized velocity v to relative speed. Alongside
the two body indices store the linear and angular coefficients, desired
speed t, bounds, a persistent key and accumulated impulse λ. With inverse
mass matrix W, the hard scalar update is

```text
d = J W Jᵀ
λnew = clamp(λ + (t − J v) / d, lower, upper)
v = v + W Jᵀ (λnew − λ)
λ = λnew
```

Skip immovable rows and diagnose invalid denominators. Warm start by
applying the cached impulse once before the sweeps. Project the **total**
so a later pass can undo an overshoot. A normal has bounds [0, ∞).
For friction in 2D update the tangent after the normal with bounds
[−μλnormal, μλnormal]. A distance joint can pull and push. A motor has
a target speed and an impulse limit derived from force or torque times
the substep duration. Report the remaining change under one projected
update. A saturated motor may legitimately miss its target velocity.

### Why the order is observable

I ran a scalar Python check with three touching unit masses moving at
(1, 0, 0), zero restitution, no external forces and two contact rows.
For each pair transfer half the positive closing speed from left to right.
For this particular input the impulse increments stay nonnegative.
The simultaneous version computes both transfers from a frozen snapshot.
The sequential version visits AB then BC with live velocities.

| Update | Velocities after one sweep | Largest remaining closing speed after four sweeps |
| --- | --- | --- |
| Simultaneous (Jacobi) | (0.5, 0.5, 0) | 0.0625 |
| Sequential (Gauss–Seidel) | (0.5, 0.25, 0.25) | 0.00390625 |

Both conserve momentum and approach uniform speed 1/3. This calculation
measures iteration behavior on one input only. Gather, evaluate all rows
and scatter-add implements the simultaneous version. For parallel batches
of the sequential method, group rows that share no writable body, order
groups deterministically and compare with a serial reference in that same
order. Keep coupled friction and normal updates together.

### A breakable hinge as a test of the solver interface

A [Godot PinJoint2D](https://docs.godotengine.org/en/stable/classes/class_pinjoint2d.html)
exposes angular limits and a motor target in radians per second.
[Avian's joints](https://docs.rs/avian2d/latest/avian2d/dynamics/joints/index.html)
show how a game can read joint loads and disable a joint.
[Avian's solver documentation](https://docs.rs/avian2d/latest/avian2d/dynamics/solver/struct.SolverPlugin.html)
also describes an XPBD joint path alongside impulse contacts. Keep the
game-facing joint definition independent of the numerical representation.
Try the existing impulse row first and revisit XPBD if compliant joints
prove difficult to tune.

For the platform, constrain the two anchor coordinates and leave rotation
free. Add the angular stop and motor one at a time. At the upper stop a
positive motor target must respect the stop and the torque cap. Expose
the signed anchor reaction and motor torque separately. For an impulse
solver, sum the net physical impulses applied over all substeps in world
coordinates, then divide by tick duration for a tick-average force. Use
angular impulse for average torque. Exclude artificial position correction
and avoid counting accumulated impulse totals anew on every iteration.

Let a Poem predicate on measured load request a break at the next tick
boundary. Verify a stationary hanging mass gives approximately mg and
that changing the substep count does not multiply its reported weight.
For impact-triggered breaks specify whether the criterion is impulse,
average force or peak force. Those thresholds have different units or
depend differently on the sampling interval.

## Second experiment — a point on a circle and a line

This is the stronger case for symbolic Poem. Write the constraints as
ordinary residual verbs. Their order determines the Jacobian rows.
I ran this with `bin/mojj math --dim 2 --file - --at 3 4` on
[5b55227](https://github.com/davidmashburn/mojj/blob/5b55227/docs/CALCULUS.md).

```mojj
radial is ((square of left) plus (square of right)) minus 25:
vertical is left minus 3:
errors is radial collect vertical
errors jacobian
```

The CLI returned `[[6.0, 8.0], [1.0, 0.0]]`. The existing math entry point
can describe and evaluate this derivative. A numerical iteration that
calls it repeatedly still needs to be built. Start with a small dense Mojo
solver and a prepared residual and Jacobian evaluator. Avoid a parser or
process invocation inside the iteration.

* Scale equations by physical tolerances. Here the two rows have units of
  length squared and length. Solve a damped least-squares step using QR on
  the augmented system. Accept or reject steps by actual residual reduction
  relative to the local prediction. Track rank on the undamped Jacobian
  with pivoted QR or SVD. Check derivatives against finite differences.
* Try seeds (3, 3) and (3, −3). Expect (3, 4) and (3, −4). The seed is
  an explicit choice of branch. A circle alone leaves one local degree
  of freedom at a regular point. Duplicating a row adds no information.
  At (3, 0) the linearization loses the y direction despite two valid
  roots. Report the singularity or stall without declaring inconsistency.
* Replace x = 3 by x = 6. No real point satisfies both. Check that the
  solver never reports a feasible root merely because steps became tiny.
  Return the best point, per-row errors, estimated rank, iteration count
  and termination reason. Compare with [SciPy least_squares](https://docs.scipy.org/doc/scipy/reference/generated/scipy.optimize.least_squares.html)
  using the same weights and seeds.

For a smooth holonomic joint C(q) = 0, differentiation gives J(q)v = 0.
Reuse its local derivative as a test oracle for the velocity row. A contact
can open, its feature can change and its friction bound depends on another
impulse. Keep those decisions outside symbolic differentiation. Assemble
large worlds from small local rows rather than one symbolic world expression.
