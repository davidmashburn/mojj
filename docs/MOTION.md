# Sliding, seams and fast disks

Run the [motion checks](../tests/test_motion.mojo) with
`pixi run mojo run --fp-mode contract=off -I src tests/test_motion.mojo`.
All use a 60 Hz clock, one substep and eight velocity sweeps. The values
below are observations from the Float64 solver on Apple M4 with Mojo 1.1.0.
The checks exercise the world, including generated [contact geometry](COLLISIONS.md)
and impulse response.

## At what slope does a box slide?

Both surfaces have friction coefficient 0.5. A 2 by 0.5 box starts at
rest on the plane. With rotation locked, the downhill acceleration is

`a = 9.81 × max(0, tan(θ) − 0.5) × cos(θ)`.

After 120 ticks of duration h, the predicted speed is `120 × h × a`.
Advancing position with each new velocity gives displacement
`120 × 121 × h² × a / 2`. The test compares both quantities at slopes
0.4, 0.49, 0.499, 0.5, 0.501, 0.51 and 0.6, then repeats with rotation
free. The broad base keeps the box from tipping at these slopes.

| tan(θ) | Locked displacement | Free displacement | Final downhill speed, both |
| ---: | ---: | ---: | ---: |
| 0.499 | 0 | 0.000000017 | ≈ 0 |
| 0.500 | 0 | 0.002246 | ≈ 0 |
| 0.501 | 0.017688 | 0.019933 | 0.017542 |
| 0.600 | 1.696421 | 1.698575 | 1.682401 |

At the threshold the free box moved slightly and came to rest. The
measurements separate this displacement from sustained downhill speed.
Interpreting any displacement as sliding would misclassify the boundary.

## Can a box cross two flush tiles?

A frictionless unit square slides at speed 1 for four seconds. One trial
uses an unbroken floor. The other uses two adjacent boxes with their top
faces at the same height. The test tracks each active contact by ordered
body pair and feature, checks begin and end events against that set, and
counts warm-start matches. The phase is an offset added to the initial
x coordinate of −2.

| Floor | Rotation | Phase | Begins / ends | Matches | Final x speed |
| --- | --- | ---: | ---: | ---: | ---: |
| One box | Locked or free | 0 | 2 / 0 | 478 | 1 |
| Two tiles | Locked | 0 | 6 / 4 | 592 | 1 |
| Two tiles | Locked | 0.005 | 6 / 4 | 594 | 1 |
| Two tiles | Free | 0 | 12 / 10 | 561 | 0.99705 |
| Two tiles | Free | 0.005 | 11 / 9 | 569 | 1.00055 |

At phase zero, an exact corner tie once selected a tile's buried side
and stopped the locked square at x = −0.5. For box pairs, the world now
ignores a stationary face fully covered by an adjacent stationary box
with aligned axes. Separate checks preserve collisions against a raised
step and inside a real gap. The split floor still produces extra contacts
while the square straddles both tiles, and free rotation still introduces
small speed errors.

## Does the disk tunnel through a wall?

The disk radius is 0.1 and the stationary wall is 0.02 thick and 4 high.
In the wall frame the disk moves at speed 600 or 6000 across the wall
and 12 along it. Each group uses 64 evenly spaced starting phases within
a single tick. Wall angles are 0 and 0.37 radians. A successful clamp
must stop at the near face on tick zero and produce the expected normal
impulse on tick one while retaining tangential speed.

| Configuration | Phases | Impacts | Crossings without contact |
| --- | ---: | ---: | ---: |
| Discrete, 600, wall at origin | 128 | 2 | 126 |
| Swept, 600, wall at origin | 128 | 128 | 0 |
| Swept, 6000, wall at origin | 128 | 128 | 0 |
| Swept, 600, wall at (1000, 1000) | 128 | 128 | 0 |

Before the landing correction, 23 of 64 phases for the translated,
rotated wall stalled just outside the surface. One high-speed phase
at the origin resolved a tick late. When an analytic hit rounds short,
the world can advance a bounded roundoff distance if a second geometry
check confirms contact. The public time-of-impact query still reports
the analytic time. A nearly grazing path may be too sensitive to correct
this way.

These checks cover a single stationary wall. The clamp discards the
remaining flight time in that substep. Moving obstacles and multiple
consecutive impacts within one substep remain outside this experiment.
