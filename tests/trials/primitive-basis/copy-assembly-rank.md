# Uniform-count copy by rank assembly

## Uniform-count witness

`copy-assembly-rank.mojj` authors a callable dyad. For a source of shape `[n,*tail]` with `n > 0`, pair each item with a scalar control. The accepted domain is a native-valid scalar control, or a matched vector whose controls all convert to the same nonnegative integer `k`. Each cell adds a leading singleton axis with laminate and reshapes that axis to `k`. Reshape preserves the trailing extents directly, including when the control is Float64. Dyadic rank stacks these equal shapes in order as `[n,k,*tail]`. Multiplying the first two extents with checked integer multiplication and reshaping the raveled blocks gives `[n*k,*tail]`, with the source dtype and the same row-major atom bits as COPY. Equal counts are a domain condition. The phrase performs no guard or dispatch on that condition.

The shape vectors have length proportional to rank. Large data nouns retain the source dtype. With `n=2` and `k=Int.MAX // size_of[Int]() // 2 + 1`, the Bool output's logical byte count fits, and the ranked rectangle contains exactly the output atoms. The old recipe's Int64 position vector exceeds the checked byte bound. The typed trial reproduces the position error and exercises the assembly extents on `[2,0]` source metadata. The nonempty claim is a shape and byte-count argument. Actual huge allocations, allocator capacity and peak memory were outside the run. Rank stores a list of cells and materializes dense output. For scalar zero and a Bool source shaped [Int.MAX, 0], native COPY returns shape [0, 0] immediately. The rank loop would retain Int.MAX cell descriptors. The native result and shape guard were checked directly. The descriptor requirement follows from the loop.

The expanded aliases produce 27 parser nodes and 12 billed leaves. Ten are retained word and modifier meanings: shape M, reshape D, laminate M, ravel M, append D, take (head) D, drop D, times D, insert M and rank D. The two Int64 literal leaves are `2` and `0 _1`. Scalar `2` is already in the baseline, and the rank vector adds one leaf to the expanded witness union. The rank operand uses reshape's integer-control conversion, cyclic source traversal, and typed scalar append. Rank uses cell extraction and dense zero-padding assembly. Insert folds two shape extents with checked Times. Ravel and shape read and copy the noun. These paths reach the retained kernels without invoking `Copy.dyad`, `Tally.dyad` or `_replicate`. The typed fixture and comparison loops run outside the candidate. The [ledger replay](phrase-ledger/README.md#reproduction) checks that the authored alias and the typed `DIRECT` phrase agree.

## Restricted obstruction

For Bool source `0 1 0`, both count vectors `1 2 0` and `0 2 1` assemble to the same `[3,2]` noun with rows `00 11 00`. Both have total 3 and maximum 2. Native COPY returns `0 1 1` and `1 1 0`, respectively. Any flatten, append fold or other postprocessing that receives only the assembled blocks, the source and those aggregate counts receives identical inputs. Genuine zeroes and fill zeroes are indistinguishable.

Retaining lengths could resolve that collision, but the specific plan of first materializing all exact row copies with rank still requires `n * max(counts) * item_width` rectangle atoms when widths are nonzero. On a two-atom Bool source and counts `[Int.MAX // 2 + 1,0]`, the output byte bound permits the native shape, while rank's rectangle exceeds the Int64 atom-count bound. The replay evaluates that shape guard in isolation to avoid a huge cell allocation before the guard. The claim is restricted to materializing this rectangle.

Empty leading frames add a separate failure: native COPY of an empty Float64 vector by scalar `Int.MAX` returns an empty vector, while rank attempts its prototype reshape and rejects the cell byte count. Rank-0 sources, higher-rank count frames and general invalid-control behavior are outside the witness. The exact controls compare dtype, shape and atom bits in 249 uniform or metadata cases, then check the collision, prototype failure and checked extent overflow. This investigation supplies a strict improvement in the logical intermediate-size bound on uniform counts and leaves arbitrary-count COPY open.

## Reproduce from the repository root

```sh
DERIVED_CHECK=1 pixi run test-primitive-basis-mojj tests/trials/primitive-basis/copy-assembly-rank.mojj
pixi run mojo run --fp-mode contract=off -I src tests/trials/primitive-basis/copy-assembly-rank.mojo
```
