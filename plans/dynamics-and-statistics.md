# Game physics, constraints and statistics

## Implementation results on 1 January 2027

The three tracks are implemented on `feat/rigid-body-impulses` at
[ad149d3](https://github.com/davidmashburn/mojj/commit/ad149d3f78cea602de6691d7690d8b0105583cb0).
They remain separate from `main` at `bf29703`. All 19 jobs in the
[Linux run](https://github.com/davidmashburn/mojj/actions/runs/53199211182)
passed. The Mac checks passed across multiple runs, including retries
for six CLI timeouts. No cross-platform bitwise replay comparison was made.

* **Calibration.** A local check of the [disk example](https://github.com/davidmashburn/mojj/blob/ad149d3/examples/impacts.mojo)
  verified impulse 0.75u and both outgoing velocities at all three speeds.
  The Poem fit recovered 0.5. Adding 0.1 to the measured rebounds gave
  0.542857 through the origin and restored the slope of 0.5 with a free
  intercept. The [world example](https://github.com/davidmashburn/mojj/blob/ad149d3/examples/game_rules.mojo)
  independently recovered 0.5 from three eligible hits on a static plane.
  The [event log](https://github.com/davidmashburn/mojj/blob/ad149d3/src/mojj/contact_log.mojo)
  has no bias flag. The solver keeps corrective velocities separate from
  the physical velocities used for calibration.
* **Stack and replay.** Both boxes settled within ten seconds in the
  [platform trial](https://github.com/davidmashburn/mojj/blob/ad149d3/docs/PLATFORM.md).
  At one substep and eight sweeps, the longest quiet streak was 445 ticks
  and peak overlap was 0.1796 box widths. Eight substeps and four sweeps
  gave 369 quiet ticks and 0.01253 overlap at about four times the row
  visits. Both met the 0.01 hinge error limit. The [world tests](https://github.com/davidmashburn/mojj/blob/ad149d3/tests/test_world.mojo)
  compare states and events at 30, 60 and 144 Hz, including missed frames.
* **Break rule.** A compiled Poem predicate read the joint reaction after
  each intact tick. It queued one break on tick 1, applied on tick 2 in
  the same display frame. A stale command could not break a replacement
  joint. The settling trial kept breaking disabled.
* **Geometric constraints.** The [symbolic example](https://github.com/davidmashburn/mojj/blob/ad149d3/examples/constraints/symbolic.mojo)
  reached (3, −4) and (3, 4) from opposite starts. Its Jacobian agreed with
  centered differences and the distance row after scaling. This check
  used the separate `feat/symbolic-calculus` checkout at `5b55227`.
  The native solver accepts a supplied Jacobian without that checkout.
* **Statistics and springs.** The [import test](https://github.com/davidmashburn/mojj/blob/ad149d3/tests/test_stats.py)
  reused the same verbs across seven inputs, including the original
  sample after the offset sample. [Checked Mojo operations](https://github.com/davidmashburn/mojj/blob/ad149d3/docs/STATS.md)
  handle invalid samples, merge moments and resample fixed draws.
  The [spring example](https://github.com/davidmashburn/mojj/blob/ad149d3/docs/SPRING.md)
  built the eleven states with existing verbs and recovered a slope near
  −1. Copying the growing history costs quadratic work. A general
  trajectory modifier, seeded sampling and probability intervals remain open.

## Original proposal and acceptance criteria

The sections below preserve the design and experiments that preceded
implementation. Start with a **2D rigid-body impulse engine**.
Make one repeatable game scene the target. A ball hits boxes on a hinged
platform. Can the platform stay attached, the boxes settle and the same
input produce the same events on replay?

## End-to-end acceptance

1. **Calibrate before stacking.** Run separate frictionless pairs of
   touching unit disks with unit masses, restitution 0.5 and initial
   x velocities +u/2 and −u/2 for u = 1, 2, 3 above the cutoff. Expect
   normal impulse 0.75u and velocities −u/4 and +u/4. Feed the measured
   approaches and rebounds to the [Poem fit](../research/statistical-computing.md)
   and recover 0.5. Add the 0.1 offset only to a copy in the analysis
   control. Replaying a run supplies no additional independent observations.
2. **Exercise the whole scene.** Place a two-box stack to the right of a
   horizontal platform's hinge. Gravity loads a lower angular stop at zero.
   Place a static catch floor below it. Launch the disk from the left
   at the upper box. Include disk versus oriented box and box versus
   box collision. Require a recorded disk–box impulse, movement of the
   top box and continuing hinge attachment. A box may settle on the
   platform or floor. Check anchor separation independently of allowed
   rotation. For unit-width boxes, propose at most 0.01 units of anchor
   error and a full second below 0.01 units/s and 0.01 rad/s for both
   boxes within ten simulated seconds. Fix the scene inputs before tuning
   the solver. These are initial gates to test, not measured results.
3. **Exercise a game rule separately.** After every completed physics
   tick, pass the measured joint load to a Poem predicate. On a true
   result queue a break for the same joint handle and generation at the
   start of the next tick, even when both ticks occur during one display
   frame. Reject stale commands. Check one subthreshold tick, one
   crossing, and exactly one break. The load-bearing replay above runs
   with this rule disabled. A prepared Poem evaluator callable by the
   host between ticks remains an implementation dependency.

## Three research tracks

| Track | First demonstrable result | Decision after the experiment |
| --- | --- | --- |
| [Rigid bodies for games](../research/rigid-body-impulses.md) | Two disks bounce correctly. Then an off-center hit spins a box and a stack comes to rest. | Measure contact churn, penetration, joint drift and time per tick before pursuing a more elaborate solver. |
| [Constraint solvers](../research/constraint-solvers.md) | Use the same bounded impulse update for a contact and a distance joint. Independently solve a circle and line from either side with a symbolic Jacobian. | Share tested local derivatives. Keep iteration policy and success criteria specific to each problem. |
| [Statistical computing](../research/statistical-computing.md) | Estimate restitution from measured impact speeds. Compare a fit through the origin with a free intercept. | Extend to mergeable moments and paired resampling once sample shape and failure behavior are clear. |

**Order of work.** First implement the serial impulse row and isolated
impacts with no renderer. Add persistent box contacts, friction and joints.
Export run IDs, event IDs, incoming and outgoing speeds and solver diagnostics
so ordinary Poem verbs can analyze each run. The statistics examples can
start with synthetic pairs. The geometric solver is an independent experiment
and need not delay the game scene. Leave 3D, networking, discrete search,
and a general-purpose probability library for separate decisions.

Use pure Mojo for the stateful iteration and Poem for laws, residuals and
measurements. Test the [three-body ordering example](../research/constraint-solvers.md)
before treating contact updates as independent array operations. Require a
second concrete use and a failing phrase before proposing a new primitive.

## What the reference implementations change

* [Godot and Bevy](../research/rigid-body-impulses.md) suggest a small
  host interface. Consume tick-stamped commands and return poses, events
  and an explicit overflow signal. Replay the same one-shot hit at three
  display rates. Keep rendering and host adapters outside the solver.
* [A breakable hinge](../research/constraint-solvers.md) makes reaction
  loads observable. Hang a known mass, vary the substep count and check
  the reported support force before expressing a break rule in Poem.
* [R and statsmodels](../research/statistical-computing.md) show why a fit
  needs an explicit design and rank diagnostics. Compare predicted values
  when columns are redundant. Keep model terms inspectable as Poem verbs
  and data before adding another formula language.

## Existing experiments

On 31 December 2026 I tried the spring and line-fit programs below in
`bin/mojj run -` on a clean `feat/symbolic-calculus` at
[5b55227](https://github.com/davidmashburn/mojj/commit/5b55227).
The spring remains a smooth-motion control. The engine, numerical solvers,
statistics module and history operation are proposals.

## Optional control — simulate a spring with three verbs

The state is position followed by velocity. Choose unit mass, unit spring
stiffness and a step of 0.1. A kick changes velocity for half a step using
the current position. A drift moves for a full step using that new velocity.
The second kick therefore sees the new position.

```mojj
kick is head append (tail minus (0.05 times head))
drift is (head plus (0.1 times tail)) append tail
step is kick of drift of kick
step 1.0 0.0
(step repeat 10) 1.0 0.0
```

The CLI returned `[0.995, -0.09975]` and then
`[0.5399512509335086, -0.8406435124348495]`. This is
[velocity Verlet](https://docs.lammps.org/fix_nve.html). The state
update fits in the language today.

**Optional example.** Put a runnable example beside the other algorithms.
Name the force and time step so a reader can change them independently.
Use rows for position and velocity when each has several components.
Use `laminate` to build two rows from vectors. Check that every step
preserves that shape. Appending two vectors would concatenate their entries. Generalize to a small chain of springs only after that shape check.
Derive neighbor extensions with `behead minus curtail` and check that
internal forces sum to zero at free ends.

**Acceptance.** Check both state entries after one and ten steps. Compare
with (cos t, −sin t) at t = 1. In a separate scalar Python calculation,
halving the step from 0.1 to 0.05 reduced the Euclidean state error from
0.000899 to 0.000225. Reproduce the roughly fourfold improvement in Poem.
Reverse the step to recover the starting state and measure the largest
energy error over many periods. For this unit oscillator at step 0.1,
the relative energy error should stay below 0.003 over 1,000 steps.
The independent calculation peaked at 0.00250.

**Expansion decision.** Try a second force law before designing a
`mechanics` module. For conservative forces, compare a hand-written
force with the negative gradient of the potential in `mojj math`.
The math entry point and ordinary session are separate. Feeding a
compiled formula directly to a session step needs its own design.

## Fit paired observations with a statistics module

Use two rows, x then y, with one observation per column. The ratio of
centered cross products gives the slope of a line with a fitted intercept.

```mojj
center is identity minus mean
dx is center of head
dy is center of tail
slope is (dx dot dy) divide (dx dot dx)
samples is 1.0 2.0 3.0 laminate 3.0 5.0 7.0
slope samples
```

The CLI returned `2.0`. This example has intercept 1. It uses the same
centering idea as the [existing variance example](https://github.com/davidmashburn/mojj/blob/5b55227/examples/declarative/README.md).
Mojj already has population variance, standard deviation and checked
online population moments. Reuse them where their contracts agree.

**First delivery.** Start with an importable `stats.mojj` with centering,
separately named sample and population covariance, Pearson correlation,
and slope. Gate intercept, fitted values and residuals on the reuse test
below. Start with finite Float64
vectors and pairs of equal length. Publish each defining phrase. Use
the module through a real script, including qualified names, before
considering any built-ins. Keep existing variance behavior unchanged.

**Acceptance.** For the example above, expect sample covariance 2,
population covariance 4/3, correlation 1 and zero residuals. Add a noisy
line, a decreasing line and a large common offset. Check the residual sum
and its dot product with x against zero using scale-aware tolerances.
Compare with [NumPy covariance](https://numpy.org/doc/stable/reference/generated/numpy.cov.html)
using explicit normalization. Reject empty, mismatched or nonfinite data.
Require two observations for sample covariance and fitting. A constant x
makes slope undefined. A constant y still gives slope zero for varying x,
but either constant makes correlation undefined. First investigate how
a module can report these conditions without silently dividing by zero.

**Reuse gate.** Import once. With x = (1, 2, 3), call the same fit on
y = (3, 5, 7), then (0.6, 1.1, 1.6), then the first input again. Expect
(slope, intercept) of (2, 1), (0.5, 0.1) and (2, 1). Require the matching
predictions every time. For y = (3, 6, 7), expect slope 2, intercept 4/3
and residuals (−1, 2, −1)/3. The [saved-value script](../research/statistical-computing.md)
demonstrates one fit. It does not establish that an imported verb can
recompute all outputs on new samples within the expression limit.

**Next experiment.** Give a statistic a matrix of resampling indices.
Gather each replicate and apply the same statistic to each one. Preserve
pairs by sharing indices across rows, as in [SciPy's paired bootstrap](https://docs.scipy.org/doc/scipy/reference/generated/scipy.stats.bootstrap.html).
Test fixed indices before adding seeded sampling. Decide how to report
degenerate fits before promising intervals. Defer distributions,
hypothesis tests, missing-data policies and general linear algebra.

## Optional follow-up — recover a spring law from recorded steps

Try a history-producing version of `repeat`. First test whether the
existing prefix and array facilities can express the recurrence clearly
without starting from scratch at every time. The proposed spelling
`(step trajectory 10) initial` would return eleven states including the
initial one. For input shape S, expect shape (11, *S). Zero steps return
one state. Require shape-preserving steps. The last state must agree with
`repeat` for the same count. Test the same idea on an optimizer trace
before adding a general modifier. Leave `repeat` and `prefix` unchanged.

For a trajectory of positions q, take successive differences twice and
divide by the squared step. Align those accelerations with the **interior**
positions. Fit acceleration against position. The slope estimates −k/m.
Mass must be known to recover stiffness. With the unit spring above,
an independent calculation recovered −0.9999999999999778. The combined
Poem program still needs to be built.

This fit checks indexing and composition. Velocity Verlet satisfies
the centered difference equation by construction, so a perfect fit
cannot establish trajectory accuracy. Keep the analytic solution check,
then try independent samples of cosine and observe convergence as the
sampling interval shrinks. Add noise only after documenting how second
differences amplify it.

Keep this history experiment independent of the engine. Contact counts can
change every tick, so variable-length event logs need their own representation.
