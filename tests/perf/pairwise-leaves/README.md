# Native Linux pairwise reduction replay

A prior x86-64 run found different NaN payloads when a single-pass reader replaced the eager pairwise reducer. Two signaling NaNs in an eight-element log-expit sum suffice. This correctness experiment compares four ways to preserve eager evaluation order. The product source and pinned toolchain come from commit `5043369`.

The historical probe is copied byte-for-byte from hosted experiment commit `905733b`. The historical replay must first reproduce a direct-reader mismatch. Each compiler mode compares 107,436 historical cases and 78,960 additional fixtures. Candidate C evaluates the original leaves with the eager reducer and replays each recursive join. Candidate D does so selectively. A separate executable counts maps, ordered input reads and aligned allocation requests across 268 scenarios per mode. The allocation gate expects two allocations requesting 2,064 bytes in total, all released.

A missing baseline mismatch, a candidate mismatch, incomplete fixture coverage or absent allocation hooks preclude promotion. Even a passing run requires inspection of the emitted native assembly for the leaf and join calls. The minimal witness prints mapped values and result bits. The artifact includes executables, compiler output, raw comparisons, allocation counts and assembly. This trial does not measure speed.
