# Will both boxes settle?

Yes. The default 1 × 8 schedule reached 143 consecutive quiet ticks, but
its peak overlap reached 17% of a box width. With eight substeps and
four sweeps each, both boxes stayed quiet for 232 ticks and peak overlap
fell to 1.25% of a box width. That run used nearly four times as many
physical row visits. The default remains 1 × 8.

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
below 0.01 rad/s. The warm 1 × 8 and 8 × 4 tests require a streak of at
least 60 ticks. The 8 × 4 test also requires peak overlap below 0.02.
All schedules must record the strike and a subsequent floor impact,
and move the top box. The test also exercises a lower shot against
three smaller crates.

## What the schedules changed

The following local run used the same six bodies and launch command for
every row. The first number is substeps per tick and the second is
velocity sweeps per substep. The first four rows spend eight sweeps per
tick. The cold control starts each solve without cached impulses. The
last row spends 32 sweeps per tick on the same scene.

| Schedule | Strike tick | Strike impulse | Top box final x | Quiet streak | Peak overlap | Peak hinge error |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| 1 × 8 | 74 | 8.154 | 9.74 | 143 | 0.1736 | 0.00115 |
| 4 × 2 | 73 | 8.032 | 12.96 | 0 | 0.0300 | 0.00114 |
| 8 × 1 | 73 | 7.996 | 13.99 | 0 | 0.0201 | 0.00116 |
| 1 × 8 cold | 74 | 8.152 | 9.73 | 135 | 0.1687 | 0.00124 |
| 8 × 4 | 73 | 8.074 | 12.22 | 232 | 0.01251 | 0.0000646 |

At eight sweeps per tick, both 1 × 8 runs met the settling criterion.
More frequent contact detection reduced peak overlap, but at 4 × 2 and
8 × 1 the boxes never met both speed limits together. Keeping eight
substeps and increasing sweeps from one to four met both targets.
These measurements cover one launch and a finite observation window.
A quiet streak does not guarantee the boxes will remain at rest.

## Reading the work and timing columns

Every substep refreshes all contacts after conservative [pair pruning](COLLISIONS.md).
`pairs` counts narrow-phase calls, `matches` counts contacts selected for warm
starting, and `visits` counts physical velocity-row updates. Separate overlap
and hinge correction work contributes to elapsed time. Each `begins` or
`impacts` entry counts events across the entire scene, including the floor.

The common caps are the smallest row count and the smallest median
duration among all five runs, chosen independently. Here those caps
were **55,268 visits** and **7.925 ms**. The last two columns count
complete ticks from the start of each median run under each cap.
They measure throughput. Compare physical outcomes over all 600 ticks.

| Schedule | Visits | Median ms | Tick p95 µs | Ticks by visits | Ticks by time |
| --- | ---: | ---: | ---: | ---: | ---: |
| 1 × 8 | 58,376 | 7.925 | 16 | 570 | 600 |
| 4 × 2 | 57,336 | 27.461 | 68 | 580 | 160 |
| 8 × 1 | 55,268 | 48.061 | 115 | 600 | 74 |
| 1 × 8 cold | 58,520 | 8.343 | 28 | 568 | 559 |
| 8 × 4 | 229,740 | 61.136 | 147 | 167 | 86 |

The 8 × 4 run took 50.306 to 73.839 ms across repetitions. At 8 × 1
the range was 39.820 to 87.416 ms. These ranges overlap, and the
time-limited prefixes include different parts of the action. The row cap
is the more reproducible way to compare work on this scene.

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
