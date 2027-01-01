# Box2D reference trial

Both engines reproduced the analytic impulse and rebound in three isolated
hits. In the centered ten-box stack, Mojj’s two-point solve kept all
20 contact features active. Peak speed over the final second was
0.00000114 m/s in Mojj and 0.00477 m/s in Box2D. This symmetric test
does not measure recovery from a disturbance.

## Reproduce

From the checkout root, run `python3 tests/box2d/compare.py`. This optional
trial needs Python 3.10+, curl, tar, CMake 3.22+ with a single-configuration
generator, C/C++ compilers, the project Pixi environment and network access.
The [runner](../tests/box2d/compare.py) downloads the
[upstream v3.2.0 release](https://github.com/erincatto/box2d/releases/tag/v3.2.0)
source archive, checks SHA-256 before extraction, builds a standalone
[C reference](../tests/box2d/reference.c) in temporary storage and compares
two runs for identical printed metrics. It removes that build before running
the two Mojo examples. Mojj has no Box2D build or runtime dependency.

Measured on Apple M4 arm64, AppleClang 21.0.0.21000503 Release (Box2D
single-precision simulation) and Mojo 1.1.0 (8189361e) Float64 with
`--fp-mode contract=off`. All initial conditions are fixed. No random seed
is involved. This compares physical outcomes at fixed simulation time.
Solver work and wall time were not matched.

## Isolated disk impacts

[impacts.mojo](../examples/impacts.mojo) solves a normal row for two
touching unit disks of mass 1 and inertia 0.5, centered at (−1, 0) and
(1, 0). Their initial x velocities are ±u/2 toward each other. Box2D
advances one 1/60 s step with one substep, zero gravity, zero friction and
a restitution threshold of 0.5 m/s. All three hits exceed that threshold.
With restitution 0.5, relative rebound is u/2 and impulse is 3u/4.
The runner checks each engine against both targets within 1e−6. The C
fixture also checks momentum and the reported impulse against velocity change.

| Approach (m/s) | Mojj rebound (m/s) | Box2D rebound (m/s) | Mojj impulse (N·s) | Box2D impulse (N·s) |
| ---: | ---: | ---: | ---: | ---: |
| 1 | 0.5 | 0.5 | 0.75 | 0.75 |
| 2 | 1 | 1 | 1.5 | 1.5 |
| 3 | 1.5 | 1.5 | 2.25 | 2.25 |

## Ten-box stack

The [workload](../examples/dynamics/workloads.mojo) starts ten upright unit
squares at rest at x = 0 and y = 0.5 through 9.5 in unit increments. Each
has mass 1 and inertia 1/6. Both runs use gravity −9.81 m/s², friction 0.5,
zero restitution, warm starts, no sleeping or continuous collision detection,
and 180 ticks at 60 Hz with four substeps each. Mojj uses two sweeps per
substep and jointly solves the two normal impulses at supports that
also carry other contacts. Box2D uses its default solver settings.
Mojj has an infinite floor at y = 0. Box2D uses the top of a 200 m wide
static rectangle there and checks that every center remains within 99 m
of the middle.

The [workload report](WORKLOADS.md) includes all three schedules and
the earlier scalar build at `a18484b`. The scalar column below comes
from a separate run of that revision. The comparison command prints
the current Mojj and Box2D results.

| Measurement | Mojj current | Mojj scalar | Box2D 3.2.0 |
| --- | ---: | ---: | ---: |
| Peak center speed, last 60 ticks (m/s) | 1.13995e−6 | 0.086391 | 0.00477049 |
| Peak absolute spin, last 60 ticks (rad/s) | 3.13698e−16 | 0.0132651 | 0.000731125 |
| Final y of originally top box (m) | 9.49621 | 9.49084 | 9.46808 |
| Peak reported penetration (m) | 0.00117379 | 0.00383672 | 0.00626159 |
| Begin / end events | 20 / 0 | 112 / 92 | 10 / 0 |

Speed and spin are maxima over all ten bodies at the end of each sampled
tick. The last two rows use different observation rules. Mojj records the
largest detected depth across substeps. The reference queries Box2D's
[manifold separations](https://github.com/erincatto/box2d/blob/v3.2.0/include/box2d/collision.h)
after each outer step, taking the largest negative separation in magnitude.
Those cached values need not describe the final transforms. Mojj counts
individual feature transitions within ticks, while Box2D reports
[shape-pair events](https://github.com/erincatto/box2d/blob/v3.2.0/include/box2d/types.h).
A pair can persist while its points change. The counts cannot establish
relative cache churn. The runner reports stack differences without imposing
cross-engine equality or extrapolating to other scenes.
