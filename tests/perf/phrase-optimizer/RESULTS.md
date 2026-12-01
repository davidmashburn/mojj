# Phrase optimizer measurements

Two successive runs of the same compiled binary measured all 71 retained public names at the original fixture and at 1,024 elements. Each run used 24 warmed, interleaved samples per case. Ratios below are medians of paired sample ratios. The baseline is revision `9553384` plus the scientific module and exports present before the optimizer. The documented reconstruction matches all 18 baseline module hashes.

The optimizer recognizes **11/71 names and 9/67 distinct source phrases**. Vector norm and trapezoid each occur under two public names. “Competitive” means at most 2× the matched hand loop. A stricter threshold of 1.25× is also reported.

## Competitive counts

| Input fixture | Threshold | Run 1 before → after | Run 2 before → after |
| --- | --- | ---: | ---: |
| 4 | ≤2.0× | 6 → 7 | 5 → 7 |
| 4 | ≤1.25× | 0 → 0 | 0 → 0 |
| 1024 | ≤2.0× | 11 → 18 | 10 → 18 |
| 1024 | ≤1.25× | 9 → 12 | 9 → 12 |

At 1,024 elements, the same **18/71** names meet 2× and the same **12/71** meet 1.25× in both runs. Seven names newly meet 2× in both runs. They are `numpy.diff`, `numpy.var`, `numpy.std`, `scipy.spatial.distance.euclidean`, `scipy.spatial.distance.sqeuclidean`, `scipy.spatial.distance.cityblock`, and `scipy.stats.hmean`. `numpy.linalg.norm` newly meets 2× only in run 2 because its baseline/control ratio moves from 1.980× to 2.024×. `scipy.linalg.norm` is already just below 2× in both baselines. The two aliases share a source phrase.

`numpy.diff`, `numpy.var`, and `numpy.std` newly meet 1.25× in both 1,024-element runs. The other nine names meeting 1.25× are `numpy.positive`, `numpy.negative`, `numpy.square`, `numpy.sqrt`, `numpy.sign`, `numpy.reciprocal`, `numpy.sum`, `numpy.mean`, and `numpy.prod`. The six further names meeting 2× are both vector-norm names, the three listed distances, and harmonic mean.

At the original fixture, `numpy.diff` newly meets 2× in both runs. `numpy.square` also crosses in run 2, where its unoptimized baseline is near the threshold. The same seven names meet 2× after both runs. They are positive, negative, square, sqrt, sign, reciprocal, and diff. No name loses competitiveness at either threshold or fixture in either run.

## The 11 recognized names

The following intervals span the two run medians at 1,024 elements. All 11 names improve in both runs. Trapezoid is much faster after optimization but remains above the 2× hand-loop threshold.

| Public name | Before / hand | After / hand | Before / after speedup |
| --- | ---: | ---: | ---: |
| numpy.diff | 59.169–59.827× | 1.137–1.143× | 51.839–52.509× |
| numpy.var | 16.633–16.742× | 1.140–1.159× | 14.414–14.510× |
| numpy.std | 16.605–16.627× | 1.149–1.151× | 14.447–14.466× |
| numpy.linalg.norm | 1.980–2.024× | 1.470–1.488× | 1.353–1.357× |
| scipy.linalg.norm | 1.987–1.988× | 1.471–1.474× | 1.351–1.352× |
| scipy.integrate.trapezoid | 396.786–408.380× | 2.148–2.170× | 185.620–187.897× |
| numpy.trapezoid | 397.042–418.321× | 2.151–2.170× | 184.673–193.771× |
| scipy.spatial.distance.euclidean | 37.227–37.481× | 1.494–1.498× | 24.975–25.017× |
| scipy.spatial.distance.sqeuclidean | 37.458–37.482× | 1.469–1.471× | 25.389–25.449× |
| scipy.spatial.distance.cityblock | 67.945–68.006× | 1.582–1.612× | 42.500–42.884× |
| scipy.stats.hmean | 2.469–2.511× | 1.296–1.300× | 1.906–1.932× |

The median speedup across the 11 names rose from about 3× on the small fixture to 25× on the larger fixture.

| Fixture | Run | Before / hand min / median / max | After / hand min / median / max | Speedup min / median / max |
| --- | --- | ---: | ---: | ---: |
| 4 | 1 | 17.874 / 39.480 / 124.930× | 1.825 / 10.346 / 14.802× | 1.762 / 3.106 / 15.084× |
| 4 | 2 | 18.282 / 43.381 / 133.168× | 1.858 / 10.581 / 16.206× | 1.830 / 3.154 / 15.057× |
| 1024 | 1 | 1.980 / 37.227 / 408.380× | 1.137 / 1.470 / 2.170× | 1.351 / 24.975 / 187.897× |
| 1024 | 2 | 1.987 / 37.481 / 418.321× | 1.143 / 1.471 / 2.170× | 1.352 / 25.017 / 193.771× |

## Sensitivity to timing variation

Both runs gave the same final classifications. Several sample ranges span a threshold, and baseline vector-norm timings fell close enough to 2× to affect the count of new crossings. All 11 recognized names improved in both runs. Among the 60 remaining entries, the largest measured slowdown at 1,024 elements was 4.08% for `numpy.positive` in run 1 and 1.23% for `numpy.log` in run 2. The ranges in the CSVs give the observed spread across samples.

## Accuracy and timing conditions

Both final runs passed the 142 case/fixture comparisons before and after input perturbation. Shape, rank, and dtype matched the handwritten controls, and every value met the stated tolerance. The small fixture also matched the retained upstream value and shape expectations. Floor and ceiling on Float64 inputs return integers in Mojj and floats in NumPy.

The host was an Apple M4 running macOS 27.2.1 arm64 and Mojo 1.1.0 (8189361e) with `--fp-mode contract=off`. Initial one-minute system load averages were 5.92 and 5.82. The runs took 78.78 and 79.62 seconds. All six method orders appear four times among each run's 10,224 timing rows. The shortest measured batches were 493 µs and 909 µs, compared with an observed timer granularity of 1 µs.

Confidence is high in the large improvements on these finite Float64 fixtures. CPU isolation, more repeats, and different vector sizes could change marginal classifications. The accuracy tests also cover nonfinite values in the optimizer paths. This timing comparison uses one architecture and compares Mojj with handwritten Mojo.

## Separate suffix result

For 1,024 Float64 values, the standalone suffix expression took 1.73 µs, compared with 5.99 ms for generic evaluation and 1.70 µs for a handwritten reverse scan. The median paired speedup over nine interleaved blocks was 3,451×. The benchmark checks the entire output vector. [Suffix samples](suffix.csv) · [Reproduction command](README.md#separate-suffix-benchmark)

## Retained evidence

- Per-case results cover all 142 case/fixture combinations, with absolute medians, paired ratios, and observed ranges. [Run 1](results/run-1-summary.csv) · [Run 2](results/run-2-summary.csv)
- Threshold summaries include counts, crossings, and distributions for the recognized names. [Run 1](results/run-1-summary.json) · [Run 2](results/run-2-summary.json)
- The compressed CSVs contain raw timings and accuracy records. [Run 1](results/run-1-samples.csv.gz) · [Run 2](results/run-2-samples.csv.gz)
- The manifest records the environment, baseline and optimized source hashes, corpus and harness hashes, and the common executable hash. [Manifest](results/manifest.json)
- The method describes input construction, timing boundaries, arithmetic grouping, and the baseline recipe. [Benchmark method](README.md) · [Corpus](cases.json) · [Generator](generate.py)
