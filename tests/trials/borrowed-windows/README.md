# Sliding sums over a borrowed input

This trial computes the positive-width dyad `sum prefix` on a Float64
`StridedView`. Each window feeds the existing `SumFold` from right to left.
For example, width 2 over the selection [5, 3, 1] returns [8, 4]. The
overlapping windows share the input and the result owns its storage.
The trial leaves expression lowering and the public API unchanged.

From the repository root, run

```sh
pixi run --locked python3 tests/trials/borrowed-windows/run.py
```

## Correctness and lifetime

On macOS 27.2.1 arm64 with Mojo 1.1.0 (8189361e), default optimization and
`--fp-mode contract=off`, the runner exited 0. It checks the following.

- Compare 210 combinations of start, stride (−3 through 3) and width
  against `Expr["sum prefix"].dyad` on a materialized vector. Include
  cancellation, negative zero and widths one larger than the selection.
  Check the Float64 vector shape, every non-NaN bit pattern and NaN positions.
  Additional cases cover empty and singleton selections, infinities and NaN.
- Keep views live across edits and a verified change in the owner's buffer
  address. Removing a selected element raises even if no full window fits.
  Restoring it makes reads valid again. An earlier output stays unchanged.
- For overlapping input and output, compute the entire result before
  copying it back. Forward, reversed and repeated inputs exercise this
  fallback. A destination that cannot fit leaves the owner unchanged.
- Require compilation to fail for a view escaping a local list (incompatible
  `origin_of(owner)` and `origin_of(unrelated)`) and for a read after moving
  the owner (`use of uninitialized value 'owner'`). Neither probe runs.

Only positive integer widths are trial inputs. The probe rejects zero and
negative widths. Empty windows and disjoint blocks remain outside this trial.
It does not lend a mutable output view or accept foreign owners. A caller
without a proven owner lifetime must first copy the input into owned storage.

## Allocation evidence

The macOS arm64 runner uses the [scoped allocation counter](../../perf/convolution/fused/allocation-counts/README.md).
Each scope runs the same sliding kernel, either directly or after
`view.materialize()` and creation of a contiguous view. The original
owner and input view exist before the scope. The newly allocated output
survives it. This isolates the input copy from the cost of evaluating the
general expression. Controls check a disabled gate, an empty scope and a
single 512-byte list. Other targets skip allocation measurement.

| Values | Width | Borrowed calls | Borrowed bytes | Copied calls | Copied bytes |
|---:|---:|---:|---:|---:|---:|
| 32 | 3 | 1 | 240 | 2 | 496 |
| 8,192 | 15 | 1 | 65,424 | 2 | 130,960 |

Each row held for strides 2, −2 and 0 in three paired samples per stride,
with the first selected atom edited before each pair. The single borrowed
allocation requested exactly the output payload. Copying first requested
an additional eight bytes per input atom. Counts cover successful
`KGEN_CompilerRT_AlignedAlloc` calls on the evaluating thread. They say
nothing about other allocators, stack use, Python buffers or execution time.
