# Spending a fixed physics tick

On a hanging chain, **reuse the previous distance-joint impulse before
choosing a substep count**. That one change reversed the ranking of the
three schedules at eight sweeps per tick. With a 1,000 kg load, eight
substeps reduced the worst link error to 85 mm with reuse. The error reached
4.79 m without it. Each link was only 1 m long.

For the ten-box stack, **keep contact warm starts on**. With the new
two-point normal solve, all three warm schedules retained the same 20
contact points for three seconds. Turning off reuse let the boxes sink
deeply into each other. At 8×1, peak penetration reached 530 mm with
reuse off and 0.651 mm with it on.

These are fixed scenes on one shared machine. The choices below depend on
whether the budget limits row visits, elapsed time, or both.

## Reproduce

Run from the repository root. The first command checks 36 combinations of
scene, schedule and warm starting. The compiled scans repeat those cases
and add 117 integer sweep choices for the elapsed-time comparison.

```sh
pixi run mojo run --fp-mode contract=off -I src examples/dynamics/workloads.mojo
out=$(mktemp -d)
pixi run mojo build --fp-mode contract=off -I src examples/dynamics/workloads.mojo -o "$out/run"
for i in 1 2 3; do "$out/run" --scan > "$out/scan$i"; done
```

[The runner](../examples/dynamics/workloads.mojo) prints space-separated
rows with a header. A positive `ratio` selects a chain and a positive
`boxes` selects a stack. `warm` toggles the relevant cache for that scene,
distance joints on a chain or contacts on a stack. The other cache has
no rows to solve. Each trial starts empty. There is no random seed.

* Gravity is (0, −9.81) m/s². Each trial starts at rest and runs 180 ticks
  at 1/60 s. A schedule S×K means S substeps, K sweeps per substep. Sleep
  and disk sweeps are off. Pair pruning is on. Every substep refreshes
  contact geometry. All bodies begin at angle zero.
* The chain starts at a fixed disk at the origin. Ten disks hang down the
  y axis at 1 m spacing, linked center to center in insertion order. Radius
  is 0.1 m. The first nine dynamic disks weigh 1 kg each. The tenth weighs
  1, 10, 100 or 1,000 kg. No contacts occurred. Stretch is the maximum
  absolute distance error over all links at tick boundaries.
* The flat-box control and stack start on a static plane at y = 0. Each
  unit square weighs 1 kg with inverse inertia 6. Centers start at x = 0,
  y = 0.5, 1.5, … m. Friction is 0.5 and restitution zero. Depth is the
  peak detected overlap across substeps, before correction. Speed and spin
  are the largest linear and absolute angular speeds over all moving bodies
  in the **last 60 ticks**. These expose motion even if the final tick is
  quiet. `end_y` follows the original top box or last disk.

## Chain at eight sweeps per tick

Each cell gives **peak error in metres / p95 tick time in µs**. Every
schedule made 14,400 physical row visits per trial. The correction solve
also runs each substep and contributes to time.

| End mass (kg) | Reuse | 1×8 | 4×2 | 8×1 |
| ---: | :--- | ---: | ---: | ---: |
| 1 | off | 0.05578 / 11.3 | 0.4755 / 52.4 | 0.5306 / 100.8 |
| 10 | off | 0.8573 / 17.2 | 0.9947 / 52.9 | 1.016 / 136.7 |
| 100 | off | 3.252 / 17.7 | 3.304 / 53.5 | 3.32 / 101.1 |
| 1,000 | off | 4.748 / 17.4 | 4.78 / 79.7 | 4.793 / 152.5 |
| 1 | on | 0.003295 / 17.7 | 0.001064 / 49.1 | 0.0005565 / 123.3 |
| 10 | on | 0.008264 / 17.5 | 0.002408 / 55.2 | 0.001263 / 108.5 |
| 100 | on | 0.06476 / 17.4 | 0.01708 / 54.0 | 0.008687 / 111.6 |
| 1,000 | on | 0.6691 / 17.5 | 0.1693 / 54.1 | 0.08494 / 109.5 |

Without reuse, each substep restarts the physical solve at zero. One sweep
leaves little opportunity for the load at the bottom to affect the top.
With reuse, the prior substep supplies a starting estimate of the support
impulse. The worst case still moves considerably. At 1,000 kg, 8×1 reached
1.83 m/s in the last second and the final disk sat 0.68 m below its initial
position. A small error on one link can accumulate down the chain.

## Box contacts

When two contact points support the same pair of bodies, the solver checks
whether a dynamic body also has another contact point or joint. If it does,
the solver considers both normal impulses together in the physical and
correction solves. It can release either point or both. Ill-conditioned
pairs fall back to scalar rows. Isolated contacts keep the scalar order,
including the flat-box control and the [single-box ramp](MOTION.md).

Counts cover 180 ticks. Begins and ends are **feature** events, including
the initial 2 or 20 points. Matches count cached impulses accepted for
reuse. More substeps give more opportunities to match. Pairs count calls
to narrow-phase geometry after pruning. A two-point solve still visits
two normal rows. Equal counts need not imply equal cost.

| Boxes | Reuse | S×K | p95 µs | Depth mm | Speed m/s | Spin rad/s | Final y m | Begins / ends | Matches | Pairs | Row visits |
| ---: | :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | off | 1×8 | 7.0 | 2.332 | 4.93e−5 | 9.63e−5 | 0.4991 | 4 / 2 | 0 | 180 | 5,728 |
| 1 | off | 4×2 | 21.8 | 1.057 | 0.00262 | 0.00202 | 0.4990 | 2 / 0 | 0 | 720 | 5,760 |
| 1 | off | 8×1 | 42.8 | 1.064 | 0.00651 | 0.00255 | 0.4989 | 2 / 0 | 0 | 1,440 | 5,760 |
| 1 | on | 1×8 | 6.5 | 2.332 | <1e−15 | <1e−15 | 0.4990 | 4 / 2 | 354 | 180 | 5,728 |
| 1 | on | 4×2 | 19.1 | 0.015 | <1e−15 | <1e−15 | 0.5000 | 2 / 0 | 1,438 | 720 | 5,760 |
| 1 | on | 8×1 | 42.5 | 0.018 | <1e−15 | <1e−15 | 0.5000 | 2 / 0 | 2,878 | 1,440 | 5,760 |
| 10 | off | 1×8 | 42.8 | 56.782 | 0.848 | 9.84e−15 | 9.1752 | 22 / 2 | 0 | 3,420 | 57,600 |
| 10 | off | 4×2 | 178.5 | 474.512 | 0.909 | 2.53e−11 | 8.5809 | 31 / 11 | 0 | 13,680 | 57,592 |
| 10 | off | 8×1 | 319.0 | 529.853 | 0.92 | <1e−15 | 7.9112 | 22 / 2 | 0 | 27,360 | 57,596 |
| 10 | on | 1×8 | 43.8 | 3.379 | 1.62e−6 | <1e−15 | 9.4910 | 20 / 0 | 3,580 | 3,420 | 57,600 |
| 10 | on | 4×2 | 123.5 | 1.174 | 1.14e−6 | <1e−15 | 9.4962 | 20 / 0 | 14,380 | 13,680 | 57,600 |
| 10 | on | 8×1 | 226.5 | 0.651 | 8.7e−7 | <1e−15 | 9.4981 | 20 / 0 | 28,780 | 27,360 | 57,600 |

### What changed from the scalar solver?

A separate build of revision `a18484b` ran the same 36 default cases.
The 24 chain and six single-box cases reproduced every non-timing column
exactly. The table below gives the six ten-box results from that earlier
scalar build. To reproduce it, compile its runner with the same flags
and its own source tree, then run it without `--scan`.

| Reuse | S×K | Depth mm | Speed m/s | Spin rad/s | Final y m | Begins / ends | Row visits |
| :--- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| off | 1×8 | 193.659 | 13.85 | 9.482 | 0.4965 | 117 / 103 | 45,440 |
| off | 4×2 | 352.776 | 12.06 | 8.232 | 0.4989 | 169 / 154 | 46,796 |
| off | 8×1 | 434.329 | 12.74 | 7.471 | 0.5005 | 242 / 228 | 46,274 |
| on | 1×8 | 6.688 | 0.5478 | 0.1686 | 9.4844 | 77 / 57 | 57,488 |
| on | 4×2 | 3.837 | 0.08639 | 0.01327 | 9.4908 | 112 / 92 | 57,596 |
| on | 8×1 | 1.809 | 0.02385 | 0.003618 | 9.4910 | 104 / 84 | 57,574 |

At warm 4×2, pairing the normals reduced late peak speed from 0.08639 to
0.00000114 m/s and feature ends from 92 to zero. The stack starts perfectly
centered. These numbers measure how well that symmetry is preserved.
See the [platform trial](PLATFORM.md) for a sideways impact.

With reuse off, the scalar stack fell over and lost contacts. Paired
normals left the original top box above 7.9 m at the final tick,
but peak overlap **increased** at 4×2 and 8×1. The large overlaps and
high late speeds make all three cold schedules poor stacking choices.

## Matching elapsed budgets

For each warm scene use the 8×1 mean tick time as the target. Pick the
nearest measured mean separately for one and four substeps, using only
timing to choose. In addition to the default schedules, the scan tests
80 through 160 sweeps by 20 for one step and 10 through 24 by 2 for four.
Each cell gives **schedule, mean µs, p95 µs, peak error mm**. For the
stack, error means overlap.

| Scene | One step | Four steps | Eight steps |
| :--- | ---: | ---: | ---: |
| 1 kg | 1×160, 76.0, 114.3, 0.01035 | 4×24, 105.5, 118.0, 0.04305 | 8×1, 159.3, 123.3, 0.5565 |
| 10 kg | 1×120, 76.2, 91.4, 0.2144 | 4×16, 77.0, 89.2, 0.2263 | 8×1, 77.7, 108.5, 1.263 |
| 100 kg | 1×100, 78.2, 104.8, 3.919 | 4×12, 76.7, 108.3, 2.618 | 8×1, 78.2, 111.6, 8.687 |
| 1,000 kg | 1×120, 88.7, 129.0, 39.89 | 4×20, 78.3, 131.1, 16.18 | 8×1, 83.2, 109.5, 84.94 |
| Ten boxes | 1×80, 174.4, 232.8, 0.09578 | 4×16, 171.1, 236.2, 0.09676 | 8×1, 172.8, 226.5, 0.6514 |

The 1 kg row has no close match. Its 8×1 mean ranged from 95 to 163 µs
across scans. Long ticks can push the mean above p95. Do not infer a
schedule ranking from that row.

For the 1,000 kg load, these points plot peak link error against p95
tick time. The vertical axis is logarithmic.

```text
  mm
  670 |       1×8
  320 |
  170 |                      4×2
   85 |                                            8×1
   40 |                                                    1×120
   20 |
   16 |                                                    4×20
      +-------+-------+-------+-------+-------+-------+-------+
      0      20      40      60      80     100     120     140   p95 µs
```

For that load, 4×20 had the least stretch among the three nearest-time
choices, at a higher p95 than 8×1. It also made ten times as many physical
row visits. For the warm stack, 1×80 and 4×16 both kept overlap below
0.1 mm at mean times within 1.8 µs of 8×1. Neither produced any feature ends.
At a strict eight-sweep budget, 8×1 still gave the smallest warm-stack
overlap and the least warm-chain stretch at every mass tested.

## Measurement scope

Apple M4, macOS 27.3, Mojo 1.1.0 (8189361e), Float64, contract off.
Measured the working tree with SHA-256 prefixes `4d991a1e6c` (world),
`73c9c92ed7` (physics), `df9e22a20b` (collisions), `d21671b85c` (joints)
and `f2fe992a65` (runner). All 153 non-timing summaries matched across
the three scans. Timing tables use this build only.

The clock surrounds only `World2D.step()`,
including event logging and both solves. Setup, metric collection, sorting
and printing are outside. Event overflow, unexpected chain contacts or
row counts, and mismatched physical summaries across replays fail the run.

Each configuration first runs one separately instrumented trial, then
five fresh unprofiled trials. The runner prints the median of five tick
means and the nearest-rank p95 of 900 pooled tick samples. Tables give
the median of each reported quantity across three scans of one binary.
At 8×1, p95 ranged from 102 to 123 µs for the warm 1,000 kg chain and
221 to 246 µs for the warm stack. Runs used fixed order on a busy host.
Treat small timing differences and the selected sweep counts as provisional.

Approximate instrumented mean µs per tick for the warm stack follow.
Narrow phase includes matching. Solve includes physical and corrective
rows. Clock overhead, omitted bookkeeping and logging, and the separate
profile run prevent adding these columns to recover total time.

| S×K | Broad | Narrow | Prepare | Solve | Integrate |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1×8 | 3.5 | 6.7 | 6.7 | 26.6 | 0.2 |
| 4×2 | 13.4 | 25.9 | 25.6 | 44.8 | 1.0 |
| 8×1 | 19.4 | 39.4 | 40.1 | 53.8 | 1.5 |

These checks do not cover swinging chains, hinges, changing loads,
or long-term stability. The separate [Box2D trial](BOX2D.md) compares
the warm 4×2 stack with a pinned reference build.
