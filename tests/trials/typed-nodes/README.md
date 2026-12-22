# Typed payloads for one mapped reduction

Keep the compact syntax arena. On the pinned Mojo 1.1.0 build, a
`Variant` of primitive, insertion, composition and fork payloads took the
same 48 bytes per node as `Node`. Converting all eight arena entries (seven expression nodes
plus a sentinel) to a second arena added one allocation. There is no evidence yet for replacing
the parser or its compile-time lowering.

Run from the repository root.

```sh
pixi run --locked python3 tests/trials/typed-nodes/run.py
```

The runner builds separate executables at `-O3 --fp-mode contract=off`
and prints build duration, file size, raw observations and summaries.
It uses the normal compiler cache. The allocation probe requires macOS
arm64 and the existing convolution trial's scoped counter.

## What runs

- [trial.mojo](trial.mojo) converts the existing parse result. Operand order,
  byte position, depth, kind and mapped-reduction recognition agree at
  every node of nine positive and negative examples. The parser supplies
  the original diagnostics for an incomplete phrase and a depth overflow.
  The adapter rejects a hook outside the subset. Original descriptions
  and the statically composed mean of squares serve as reference checks.
  No source is parsed directly into a typed arena.
- [bench.mojo](bench.mojo) separates parsing with or without conversion
  from rescanning a prepared tree. Each block performs 10,000 operations.
- [evaluate.mojo](evaluate.mojo) actually reads the selected arena at
  runtime to recognize exactly `mean of square`. Both paths call the same
  production kernel on an already prepared, trusted Float64 vector. Checks
  against the compiled expression cover empty input (NaN), negative zero,
  ordinary and reversed data, two orders that round differently, a product
  that detects contraction, infinities and a NaN payload. Nonempty comparisons require equal bits. Squares cannot cancel each
  other, so a signed right-fold sum is a separate control. Other trees
  and non-vector input are negative controls. Each timed block includes
  recognition and execution, 20,000 calls at length five or 512 at 4,096.
- [allocations.mojo](allocations.mojo) brackets preparation and execution
  separately. All three samples counted 13 successful runtime aligned
  allocations requesting 2,624 bytes for parsing and 14 requesting 3,008
  bytes with conversion. Both prepared evaluations at both lengths counted
  zero. Controls counted zero in an empty scope and one for a 512-byte
  list. These counts exclude other allocators, preparing the data and
  ownership conversions at the public boundary.

## Timing limits

On Apple M4, macOS 27.2.1, Mojo 1.1.0 (`8189361e`), both measurements
alternated execution order for 14 pairs, discarding two warmup pairs.
Values are minimum / median / maximum block averages in ns per call.
Other jobs were running and scheduling noise was substantial.

| Operation | Compact | Typed |
|---|---:|---:|
| Preparation | 2,109 / 2,789 / 3,140 | 2,655 / 2,767 / 3,415 |
| Tree scan | 18.7 / 20.3 / 207.3 | 20.4 / 21.6 / 40.8 |
| Evaluate five | 20.1 / 20.1 / 21.2 | 13.6 / 14.0 / 14.1 |
| Evaluate 4,096 | 3,588 / 4,218 / 4,379 | 3,611 / 4,186 / 4,318 |

The existing-cache builds of the correctness, scan, evaluation and allocation
programs took 39.94, 23.61, 21.95 and 3.18 seconds respectively. Their file
sizes were 269,000, 225,784, 304,056 and 248,328 bytes. Each benchmark
contains both representations. Build sizes cannot distinguish them.

This isolates a possible runtime representation decision. The ordinary
`Expr` path can resolve the recognizer at compile time. The spread here
does not support a speed ranking, and no clean compiler comparison or
native x86-64 measurement was made.
