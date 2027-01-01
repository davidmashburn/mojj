# Spending a fixed physics tick

On a hanging chain, **reuse the previous distance-joint impulse before
choosing a substep count**. That one change reversed the ranking of the
three schedules at eight sweeps per tick. With a 1,000 kg load, eight
substeps reduced the worst link error to 85 mm with reuse. The error reached
4.79 m without it. Each link was only 1 m long.

The ten-box stack needed contact warm starts to stay upright for three
seconds. Smaller steps reduced peak overlap at eight sweeps per tick.
At comparable elapsed time, four substeps with more sweeps reduced it
further, at the cost of more contact changes and a higher late speed.

These are fixed scenes on one shared machine. The choices below depend on
whether the budget limits row visits, elapsed time, or both.

## Reproduce

Run from the repository root. The first command checks 36 combinations of
scene, schedule and warm starting. The second includes those and 117 extra
integer sweep choices for the time comparison.

```sh
pixi run mojo run --fp-mode contract=off -I src examples/dynamics/workloads.mojo
pixi run mojo run --fp-mode contract=off -I src examples/dynamics/workloads.mojo --scan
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
| 1 | off | 0.0558 / 17.4 | 0.475 / 52.3 | 0.531 / 98.9 |
| 10 | off | 0.857 / 16.9 | 0.995 / 52.9 | 1.016 / 105.0 |
| 100 | off | 3.252 / 11.5 | 3.304 / 52.7 | 3.320 / 104.3 |
| 1,000 | off | 4.748 / 17.0 | 4.780 / 59.0 | 4.793 / 100.7 |
| 1 | on | 0.00330 / 17.0 | 0.00106 / 53.2 | 0.000557 / 101.7 |
| 10 | on | 0.00826 / 17.2 | 0.00241 / 53.2 | 0.00126 / 102.1 |
| 100 | on | 0.0648 / 17.0 | 0.0171 / 52.8 | 0.00869 / 135.8 |
| 1,000 | on | 0.669 / 16.6 | 0.169 / 61.8 | 0.0849 / 100.8 |

Without reuse, each substep restarts the physical solve at zero. One sweep
leaves little opportunity for the load at the bottom to affect the top.
With reuse, the prior substep supplies a starting estimate of the support
impulse. The worst case still moves considerably. At 1,000 kg, 8×1 reached
1.83 m/s in the last second and the final disk sat 0.68 m below its initial
position. A small error on one link can accumulate down the chain.

## Box contacts

Warm starts enabled. Counts cover all 180 ticks. Begins and ends are contact
**feature** events, including the initial 2 or 20 points. Matches count
cached impulses accepted for reuse. More substeps give more opportunities
to match. `pairs` counts calls to narrow-phase geometry after pruning.

| Boxes | S×K | p95 µs | Depth mm | Speed m/s | Spin rad/s | Begins / ends | Matches | Pairs | Row visits |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 | 1×8 | 7.0 | 2.332 | <1e−15 | <1e−15 | 4 / 2 | 354 | 180 | 5,728 |
| 1 | 4×2 | 22.0 | 0.015 | <1e−15 | <1e−15 | 2 / 0 | 1,438 | 720 | 5,760 |
| 1 | 8×1 | 44.2 | 0.018 | <1e−15 | <1e−15 | 2 / 0 | 2,878 | 1,440 | 5,760 |
| 10 | 1×8 | 41.2 | 6.688 | 0.548 | 0.169 | 77 / 57 | 3,516 | 3,420 | 57,488 |
| 10 | 4×2 | 134.9 | 3.837 | 0.0864 | 0.0133 | 112 / 92 | 14,287 | 13,680 | 57,596 |
| 10 | 8×1 | 227.7 | 1.809 | 0.0239 | 0.00362 | 104 / 84 | 28,683 | 27,360 | 57,574 |

The warmed stack retained its top box above 9.48 m for the final sample
of each schedule. With reuse off, the original top box finished near 0.50 m
in all three runs. Peak depths were 194, 353 and 434 mm, respectively.
Contacts disappeared as the stacks fell, so their actual row counts fell
too. Treating equal nominal sweeps as equal work would miss that change.

## Matching elapsed budgets

For each warm scene use the 8×1 mean tick time as the target. Pick the
nearest measured mean separately for one and four substeps, using only
timing to choose. The scan tests 80 through 160 sweeps by 20 for one step,
and 10 through 24 by 2 for four. Each cell gives **schedule, mean µs,
peak error mm**. For the stack, error means overlap. The closest match
for the 1 kg chain was still 15% below target.

| Scene | One step | Four steps | Eight steps |
| :--- | ---: | ---: | ---: |
| 1 kg | 1×140, 67.7, 0.017 | 4×10, 74.3, 0.139 | 8×1, 79.4, 0.557 |
| 10 kg | 1×160, 82.0, 0.130 | 4×24, 75.4, 0.118 | 8×1, 76.7, 1.263 |
| 100 kg | 1×160, 94.7, 2.209 | 4×22, 111.7, 1.367 | 8×1, 104.1, 8.687 |
| 1,000 kg | 1×80, 78.6, 61.33 | 4×16, 77.2, 20.36 | 8×1, 77.2, 84.94 |
| Ten boxes | 1×80, 176.9, 3.192 | 4×10, 167.5, 1.089 | 8×1, 167.3, 1.809 |

For the 1,000 kg load, plotting peak error against p95 shows why an
eight-sweep limit changes the choice. The vertical axis is logarithmic.

```text
  mm
  670 |        1×8
  320 |
  160 |                               4×2
   80 |                                                  8×1
   60 |                                          1×80
   40 |
   20 |                                            4×16
      +---------+---------+---------+---------+---------+----
      0        20        40        60        80       100    p95 µs
```

At the measured heavy-chain budget, try 4×16 first. Its p95 was 88.7 µs,
against 84.8 for 1×80 and 100.8 for 8×1. A tighter stretch requirement
would justify testing a different joint solver. For the stack, 4×10
had lower penetration than 8×1 but higher late speed (0.0301 vs 0.0239 m/s)
and more feature ends (135 vs 84). A coupled two-point solve would be
worth testing if rocking matters.

## Measurement scope

Apple M4, macOS 27.3, Mojo 1.1.0 (8189361e), Float64, contract off.
Measured the working tree with SHA-256 prefixes `c3bf8dcd66` (world),
`9046a9d3ea` (physics), `08fe7b66cf` (collisions), `d21671b85c` (joints)
and `f2fe992a65` (runner). A follow-up scan with updated physics
(`1a4c595896`) and collisions (`df9e22a20b`) reproduced all 153 physical
summaries exactly. Timings remain those of the measured build.

The clock surrounds only `World2D.step()`,
including event logging and both solves. Setup, metric collection, sorting
and printing are outside. Event overflow, unexpected chain contacts or
row counts, and mismatched physical summaries across replays fail the run.

Each configuration first runs one separately instrumented trial, then
five fresh unprofiled trials. The runner prints the median of five tick
means and the nearest-rank p95 of 900 pooled tick samples. Tables give
the median of each reported quantity across three scans of one binary.
At 8×1, p95 ranged from 96 to 117 µs for the warm 1,000 kg chain and
212 to 264 µs for the warm stack. Runs used fixed order on a busy host.
Treat small timing differences and the selected sweep counts as provisional.

Approximate instrumented mean µs per tick for the warm stack follow.
Narrow phase includes matching. Solve includes physical and corrective
rows. Clock overhead, omitted bookkeeping and logging, and the separate
profile run prevent adding these columns to recover total time.

| S×K | Broad | Narrow | Prepare | Solve | Integrate |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1×8 | 3.9 | 7.0 | 5.1 | 23.0 | 0.3 |
| 4×2 | 11.7 | 24.6 | 17.2 | 37.6 | 0.8 |
| 8×1 | 23.7 | 56.6 | 37.4 | 68.6 | 1.6 |

These checks do not cover swinging chains, hinges, changing loads,
or long-term stability. The separate [Box2D trial](BOX2D.md) compares
the warm 4×2 stack with a pinned reference build.
