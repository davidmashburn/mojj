# Broadcast trapezoid verification

The machine-readable [result.json](result.json) is the run receipt. It records
UTC capture time, host, tool versions, repository/planning revisions, trial and
core source SHA-256 digests, SciPy source digest, fixture protocol checksum,
distinct case names, acceptance probes, compiler diagnostics and results for
each compiler mode.

Tested locally on arm64 macOS with Mojo 1.1.0 (`8189361e`), Python 3.13.11,
NumPy 2.5.5 and SciPy 1.18.0, based on implementation commit
`fdfaad63ecba71dfff09d2e56dfdb7f079b99220` and planning revision
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`.

A second run on `adeb1fd` reproduced the complete receipt except for its
capture time and Git revision. The fixture and source hashes, both native
build records, 18 SciPy shape probes and all numerical results matched.

Both [README commands](README.md#reproduce-and-decision) passed. The oracle
runner builds default and `--fp-mode contract=off` modes. Each build evaluates
105 distinct fixtures in three modes (total, prefix, prefix with zero):
315 requests = **242 exact comparisons + 70 expected rejections + 3 rounding
witness comparisons**. These counts are disjoint. Across builds there are 630
requests; duplicated compiler modes are not additional fixture coverage.
There are also 18 SciPy-only shape probes, each checking both total and prefix,
and three decoder rejection controls.

| Requested scenario | Steps and expected result | Observed / evidence |
| --- | --- | --- |
| Independent recording grids; nonintegrated broadcasting | Integrate `[2,6,2]` power with `[2,6,1]` clocks on axis `1` and `-2`; compare all totals/prefixes and output extents | PASS, exact rational and SciPy equality. Total `[2,2]`, prefixes `[2,5,2]` and `[2,6,2]`; all values retained. |
| Other broadcast direction and full coordinates | Share `[1,6,2]` channel clocks across recordings; use full `[2,6,2]` coordinates | PASS; fixture names `clock-per-channel-*`. |
| Signed axes, rank and dimension order | Move sample axis to all three rank-3 positions with both signs; exercise rank-2 transposes and rank-1 inputs | PASS; shape/rank/count checked before comparing any values. |
| Decreasing, repeated and nonmonotone coordinates | Reverse either/both inputs, repeat an interior timestamp and move one backwards | PASS, supplied-order exact areas and every prefix match SciPy. |
| Empty and singleton samples | Use vector and shaped coordinates with `n=0/1`, including zero other dimensions | PASS; empty totals are zero, empty cumulative calls reject, singleton prefixes have extent zero/one. |
| Zero lanes | Integrate shapes `[0,4,3]`, `[2,4,0]`, `[0,1,3]` and `[1,0,3]`; also empty selected axis with zero lanes | PASS; all extents preserved. Empty cumulative sample axis rejects even with no lanes. |
| Invalid shapes and axes | Replay 18 invalid fixtures in all three modes: scalars, ranks, signed-axis bounds, sample mismatch, lane mismatch/expansion, invalid coordinates with zero lanes | PASS; 54 of the 70 replay rejections. The remaining 16 are empty-sample cumulative rejections. |
| Native validation controls | Reject shaped coordinates in both current public calls, malformed `y`, malformed `x`, Int64 `y`, Bool `x`, and shape-byte overflow | PASS; seven distinct native rejection checks, run in both builds. |
| Ownership and repeated use | On every successful replay, call twice, compare operands with bit snapshots, mutate one result, then mutate both input buffers | PASS; second result and preserved inputs remain independent as appropriate. Empty buffers have no elements to mutate. |
| Same noun as both operands | Integrate a clock against itself and mutate the retained input afterwards | PASS; exact prefix values remain unchanged, final area `9/2`. |
| Ordinary vector control | Compare the local assembly with the existing shaped-`y`, shared-vector typed calls for total and both prefix modes | PASS; native shape/bit equality. Separate oracle fixture also checks exact values. Using this clock for both recordings changes recording 1's totals, as documented. |
| Independent oracle and identity | Assert NumPy/SciPy versions and SciPy source digest; compare all dyadic outputs to exact rational linear-segment areas | PASS; 242 requests per build. Retained source/protocol checksums identify the tested inputs. |
| Summation-order difference | Integrate the strided cancellation fixture and compare all prefix values, total and final exact errors | PASS as a diagnostic, **not exact parity**; Mojj total 1008 versus SciPy 0, exact 1022. Both sequential prefixes finish at 0. |
| False shape/dtype matches | Feed the decoder correct element values with incorrect rank, extents or dtype | PASS; all three are rejected. |

Review found no required public or configuration changes. This experiment has
no phrase or installed-Python entry point, and does not claim those were tested.
`pixi run test`, `pixi run demo` and `pixi run package-smoke` were **skipped**:
there are no core changes, and the focused native/oracle runs directly exercise
the affected typed calls. No browser/UI check applies. No native x86/Linux run,
nonfinite/overflow/subnormal sweep, broad SciPy compatibility claim, heavy
benchmarking or allocation measurement was performed.
