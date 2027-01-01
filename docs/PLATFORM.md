# Will both boxes settle?

Run the [platform example](../examples/platform.mojo) and its
[acceptance test](../tests/test_platform.mojo) from the repository root.

```sh
pixi run mojo run --fp-mode contract=off -I src examples/platform.mojo
pixi run mojo run --fp-mode contract=off -I src tests/test_platform.mojo
```

The [scene](../src/mojj/platform.mojo) starts with two unit squares stacked at
x = 1.5 on a horizontal 6 by 0.3 platform. A hinge at (−2, 2) has a lower
angular stop of zero. A separate static floor catches falling boxes. At
tick 60, a radius 0.38 ball of mass 2 receives impulse (24, 12.5) from its
resting position on the left. Its first box contact should hit the upper
square. The trial uses gravity (0, −9.81), friction 0.5, zero restitution
and a 60 Hz clock. Sleeping and joint breaking stay disabled.

For 600 ticks, measure hinge error as the distance from the rotated
platform anchor to the pivot. The maximum allowed error is 0.01 units.
After the strike, count consecutive completed ticks on which **both**
boxes have center speed below 0.01 units/s and absolute angular speed
below 0.01 rad/s. The reference run must reach 60 consecutive ticks,
record the strike and a subsequent floor impact, and move the top box.
The test also exercises a lower shot against three smaller crates.

## What the schedules changed

The following local run used the same six bodies and launch command for
every row. The first number is substeps per tick and the second is
velocity sweeps per substep. The cold control starts each solve without
cached impulses.

| Schedule | Strike tick | Strike impulse | Top box final x | Quiet streak | Peak overlap | Peak hinge error |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 × 8 | 74 | 8.154 | 9.74 | 143 | 0.1736 | 0.00115 |
| 4 × 2 | 73 | 8.032 | 12.96 | 0 | 0.0300 | 0.00114 |
| 8 × 1 | 73 | 7.996 | 13.99 | 0 | 0.0201 | 0.00116 |
| 1 × 8 cold | 74 | 8.152 | 9.73 | 135 | 0.1687 | 0.00124 |

Both 1 × 8 runs met the settling criterion. Their largest overlaps reached
about 17% of a box width, which matters if visible interpenetration is costly.
More frequent contact detection reduced the largest observed overlap,
but the two boxes never met both speed limits together on those runs.
The test requires settling for the reference configuration and leaves
room for improvements to the other schedules.

## Reading the work and timing columns

Every substep refreshes all contacts after conservative [pair pruning](COLLISIONS.md).
`pairs` counts narrow-phase calls, `matches` counts contacts selected for warm
starting, and `visits` counts physical velocity-row updates. Separate overlap
and hinge correction work contributes to elapsed time. Each `begins` or
`impacts` entry counts events across the entire scene, including the floor.

The nominal eight sweeps per tick took 58,376, 57,336, 55,268 and 58,520
velocity-row visits respectively. A common cap of 55,268 visits covered
570, 580, 600 and 568 complete ticks. The example also reports how many
ticks fit under a common elapsed-time cap, the smallest median duration
among the four runs. These prefix comparisons measure throughput.
Use the full 600 ticks to compare the physical outcomes.

The example discards one warm-up per schedule and rotates the running
order for seven measured repetitions. Each timed interval wraps one
`world.step()`, including event writes. Setup, inspection and reporting
are outside the interval. The output gives total minimum, median and
maximum milliseconds and the median run's 95th-percentile tick time in
microseconds. The local trial used one serial Float64 solver on an
Apple M4 with Mojo 1.1.0 (8189361e) and contraction disabled. The scene
has no random inputs. Other workloads on the same machine affected
timings substantially. Rerun on the target machine before choosing a
time budget.
