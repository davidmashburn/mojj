# Entry-point inventory (implementation `main`, planning snapshot 2026-12-02)

Reconcile of typed Mojo exports ([`src/mojj/__init__.mojo`](https://github.com/davidmashburn/mojj/blob/56a8b05/src/mojj/__init__.mojo)), Mojj phrase words (`Kind.accepts_axis` / `axis_name`, `UnaryRegistry`, `REDUCTIONS`, `PREDICATES`, dyads in [`_syntax.mojo`](https://github.com/davidmashburn/mojj/blob/56a8b05/src/mojj/_syntax.mojo), [`VERB_WORDS` / `AXIS_VERBS`](https://github.com/davidmashburn/mojj/blob/56a8b05/bin/mojj_prompt.py)), and prepared Python array calls ([`python/README.md`](https://github.com/davidmashburn/mojj/blob/56a8b05/python/README.md), [`array_runtime.mojo`](https://github.com/davidmashburn/mojj/blob/56a8b05/python/array_runtime.mojo), [`python/tests/test_api.py`](https://github.com/davidmashburn/mojj/blob/56a8b05/python/tests/test_api.py)) against shipped slices in [`docs/inventory/README.md`](https://github.com/davidmashburn/mojj/blob/56a8b05/docs/inventory/README.md).

Typed = public `jj.*` import. Phrase = compiled parser word (optional `axis _k` where `accepts_axis` or `REDUCTIONS` allow). Python prepare = `jj.prepare(...)` array sentence or tested unary/reduction word (rank 0–2 Float64; not rank-one `prepare(verb)` J pilot unless the row is List-only).

| operation | typed function | phrase spelling | Python prepare | missing options |
| --- | --- | --- | --- | --- |
| `numpy.expm1` | `jj.Expm1.apply` / `jj.numpy_expm1` | `numpy_expm1` | yes (elementwise) | complex dtype, masks, `out=` |
| `numpy.log1p` | `jj.Log1p.apply` / `jj.numpy_log1p` | `numpy_log1p` | yes | same as expm1 row |
| `scipy.special.expit` | `jj.Expit.apply` / `jj.scipy_special_expit` | `scipy_special_expit` | yes | other dtypes, `out=` |
| `numpy.diff` (1-D list) | `jj.diff` | — | — | orders, prepend/append, axis (list API) |
| `numpy.diff` (array) | `jj.numpy_diff` | `numpy_diff` / `numpy_diff axis k` | yes | higher orders, prepend/append, Bool/unsigned inputs |
| `scipy.integrate.trapezoid` (list) | `jj.trapezoid` | — | — | see array row for unit spacing and signed axes |
| `numpy.trapezoid`, `scipy.integrate.trapezoid` (array) | `jj.numpy_trapezoid`, `jj.scipy_integrate_trapezoid` ([draft #17](https://github.com/davidmashburn/mojj/pull/17)) | `numpy_trapezoid A`, `scipy_integrate_trapezoid A`, both accept `axis k` | Both spellings on Float64 vectors and matrices ([draft #19](https://github.com/davidmashburn/mojj/pull/19)) | Typed and phrase calls accept owned Float64 arrays of rank 1–64. The signed axis defaults to the last axis and is removed. Phrase and prepared calls use unit spacing. Typed calls also accept uniform `dx=` ([draft #22](https://github.com/davidmashburn/mojj/pull/22)) or a shared `x=` vector with one coordinate per sample on that axis ([draft #23](https://github.com/davidmashburn/mojj/pull/23)). |
| `scipy.integrate.cumulative_trapezoid` (list) | `jj.cumulative_trapezoid` | — | — | shaped-array contract (see array row) |
| `numpy.packbits` | `jj.packbits` | — | — | ndarray entry, non-Int inputs |
| `numpy.unpackbits` | `jj.unpackbits` | — | — | ndarray entry |
| `numpy.binary_repr` | `jj.binary_repr` | — | — | width/prefix controls |
| `numpy.absolute` | `jj.numpy_absolute` | `numpy_absolute` | yes | complex, dtype, masks, `out=` |
| `numpy.sqrt` | `jj.numpy_sqrt` | `numpy_sqrt` | yes | same |
| `numpy.exp` | `jj.numpy_exp` | `numpy_exp` | yes | same |
| `numpy.log` | `jj.numpy_log` | `numpy_log` | yes | same |
| `numpy.sin` | `jj.numpy_sin` | `numpy_sin` | yes | same |
| `numpy.cos` | `jj.numpy_cos` | `numpy_cos` | yes | same |
| `numpy.tanh` | `jj.numpy_tanh` | `numpy_tanh` | yes | same |
| `numpy.sign` | `jj.numpy_sign` | `numpy_sign` | yes | keeps the sign bit of a zero; NumPy 2.5 returns positive zero for a negative zero; a NaN payload stays intact |
| `numpy.floor` | `jj.numpy_floor` | `numpy_floor` | yes | keeps the sign bit of a zero; infinities stay infinite |
| `numpy.ceil` | `jj.numpy_ceil` | `numpy_ceil` | yes | keeps the sign bit of a zero; infinities stay infinite |
| `numpy.trunc` | `jj.numpy_trunc` | `numpy_trunc` | yes | keeps the sign bit of a zero; infinities stay infinite |
| `numpy.rint` | `jj.numpy_rint` | `numpy_rint` | yes | round-half-to-even; keeps the sign bit of a zero |
| `numpy.cbrt` | `jj.numpy_cbrt` | `numpy_cbrt` | yes | keeps the sign bit of a zero; negative inputs stay negative |
| `scipy.special.cbrt` | `jj.scipy_special_cbrt` | `scipy_special_cbrt` | [Draft #18](https://github.com/davidmashburn/mojj/pull/18) | Shared Float64 cube-root kernel. Both zero signs are preserved. |
| `numpy.log2` | `jj.numpy_log2` | `numpy_log2` | yes | powers of two are exact; both zeros become negative infinity |
| `numpy.log10` | `jj.numpy_log10` | `numpy_log10` | yes | powers of ten are exact; both zeros become negative infinity |
| `numpy.exp2` | `jj.numpy_exp2` | `numpy_exp2` | yes | small integers are exact; both zeros become positive one; negative infinity becomes positive zero |
| `numpy.square` | `jj.numpy_square` | `numpy_square` | yes | both zeros become positive zero; both infinities become positive infinity |
| `numpy.reciprocal` | `jj.numpy_reciprocal` | `numpy_reciprocal` | yes | signed zeros become signed infinities; signed infinities become signed zeros |
| `numpy.negative` | `jj.numpy_negative` | `numpy_negative` | yes | both zero sign bits flip; both infinities change sign |
| `numpy.positive` | `jj.numpy_positive` | `numpy_positive` | yes | identity, including zero sign bits and a signaling-NaN payload |
| `numpy.sinh` | `jj.numpy_sinh` | `numpy_sinh` | yes | both zero sign bits stay; both infinities stay infinite; sinh of −1 is the negation of sinh of 1 |
| `numpy.cosh` | `jj.numpy_cosh` | `numpy_cosh` | yes | both zeros become positive one; both infinities become positive infinity; cosh of −1 equals cosh of 1 |
| `numpy.asinh` | `jj.numpy_asinh` | `numpy_asinh` | yes | both zero sign bits stay; both infinities stay infinite; asinh of −1 is the negation of asinh of 1 |
| `numpy.atanh` | `jj.numpy_atanh` | `numpy_atanh` | yes | both zero sign bits stay; poles at ±1 are infinities; both input infinities become NaN |
| `numpy.acosh` | `jj.numpy_acosh` | `numpy_acosh` | yes | acosh of 1 is positive zero; positive infinity stays infinite; values below 1 become NaN |
| `numpy.arctan` | `jj.numpy_arctan` | `numpy_arctan` | yes | both zero sign bits stay; arctan of −1 is the negation of arctan of 1; both infinities become finite values of opposite sign |
| `numpy.arcsin` | `jj.numpy_arcsin` | `numpy_arcsin` | yes | both zero sign bits stay; endpoints are π/2 with opposite signs; values outside [−1, 1] become NaN |
| `numpy.arccos` | `jj.numpy_arccos` | `numpy_arccos` | yes | arccos of 1 is positive zero; both zeros become the same positive finite value; values outside [−1, 1] become NaN |
| `numpy.tan` | `jj.numpy_tan` | `numpy_tan` | yes | both zero sign bits stay; tan of −1 is the negation of tan of 1; both infinities become NaN |
| `numpy.deg2rad` | `jj.numpy_deg2rad` | `numpy_deg2rad` | yes | both zero sign bits stay; 180 degrees becomes π; both infinities keep their signs |
| `numpy.rad2deg` | `jj.numpy_rad2deg` | `numpy_rad2deg` | yes | both zero sign bits stay; π becomes 180 degrees; both infinities keep their signs |
| `numpy.sinc` | `jj.numpy_sinc` | `numpy_sinc` | yes | both zeros become positive one; sinc of −1 equals sinc of 1; both infinities become NaN |
| `numpy.spacing` | `jj.numpy_spacing` | `numpy_spacing` | yes | both zeros become the positive smallest subnormal; spacing of −1 is negative; both infinities become NaN |
| `numpy.nan_to_num` | `jj.numpy_nan_to_num` | `numpy_nan_to_num` | yes | finite values stay; every NaN becomes positive zero; infinities become the extreme finite values |
| `numpy.angle` | `jj.numpy_angle` | `numpy_angle` | yes | a set sign bit, including −0, becomes π; a NaN keeps its bits |
| `numpy.maximum` | `jj.numpy_maximum` | `A numpy_maximum B` | yes | broadcasting Float64 dyad; mixed signed zeros become +0; a NaN on either side makes the result NaN |
| `numpy.minimum` | `jj.numpy_minimum` | `A numpy_minimum B` | yes | broadcasting Float64 dyad; mixed signed zeros become −0; a NaN on either side makes the result NaN |
| `numpy.copysign` | `jj.numpy_copysign` | `A numpy_copysign B` | yes | broadcasting Float64 dyad; left magnitude takes the sign of the right operand |
| `numpy.arctan2` | `jj.numpy_arctan2` | `A numpy_arctan2 B` | yes | broadcasting Float64 dyad; left is y and right is x; arctan2(−0, −1) is −π |
| `numpy.hypot` | `jj.numpy_hypot` | `A numpy_hypot B` | yes | broadcasting Float64 dyad; hypot(3, 4) is 5; an infinity beside a NaN is +∞ |
| `numpy.nextafter` | `jj.numpy_nextafter` | `A numpy_nextafter B` | yes | broadcasting Float64 dyad; left is the start and right is the direction; nextafter(+0, 1) is the smallest positive subnormal |
| `numpy.fmod` | `jj.numpy_fmod` | `A numpy_fmod B` | yes | broadcasting Float64 dyad; left is the dividend; fmod(−4, 2) is −0 |
| `numpy.heaviside` | `jj.numpy_heaviside` | `A numpy_heaviside B` | yes | broadcasting Float64 dyad; left is x and right is h0; a zero on the left returns h0 |
| `numpy.logaddexp` | `jj.numpy_logaddexp` | `A numpy_logaddexp B` | yes | broadcasting Float64 dyad; equal finite values add log(2); logaddexp(1, 1) is 1 + log(2) |
| `numpy.power` | `jj.numpy_power` | `A numpy_power B` | yes | broadcasting Float64 dyad; left is the base; power(0, 0) is 1; power(−2, 3) is −8 |
| `numpy.conjugate` | `jj.numpy_conjugate` | `numpy_conjugate A` | yes | shape-preserving Float64 unary; real conjugate is the identity, including signed zeros and NaN payloads |
| `numpy.real` | `jj.numpy_real` | `numpy_real A` | yes | shape-preserving Float64 unary; real part of a real value is the identity, including signed zeros and NaN payloads |
| `numpy.imag` | `jj.numpy_imag` | `numpy_imag A` | yes | shape-preserving Float64 unary; imaginary part of every real value is +0, including NaN and −0 |
| `numpy.nanmin` | `jj.numpy_nanmin` | `numpy_nanmin` / `numpy_nanmin axis k` | yes | Float64 reduction; skips NaNs when a non-NaN value is present; mixed zeros become −0; an all-NaN lane returns the first NaN with quiet bit 51 set |
| `numpy.nanmax` | `jj.numpy_nanmax` | `numpy_nanmax` / `numpy_nanmax axis k` | yes | Float64 reduction; skips NaNs when a non-NaN value is present; mixed zeros become +0; an all-NaN lane returns the first NaN with quiet bit 51 set |
| `numpy.nansum` | `jj.numpy_nansum` | `numpy_nansum` / `numpy_nansum axis k` | yes | Float64 reduction; uses sum’s grouping with each NaN replaced by +0; a lone −0 becomes +0; an empty or all-NaN lane stays +0 |
| `numpy.nanprod` | `jj.numpy_nanprod` | `numpy_nanprod` / `numpy_nanprod axis k` | yes | Float64 reduction; starts at +1 and skips NaNs; a lone −0 stays −0; an empty or all-NaN lane is +1 |
| `numpy.nanmean` | `jj.numpy_nanmean` | `numpy_nanmean` / `numpy_nanmean axis k` | yes | Float64 reduction; uses mean’s summation order and counts all non-NaN values, including infinities; a lone −0 becomes +0; an empty or all-NaN lane is quiet NaN `0x7ff8000000000000` |
| `numpy.ptp` | `jj.numpy_ptp` | `numpy_ptp` / `numpy_ptp axis k` | yes | Float64 reduction; maximum minus minimum; the first NaN is returned with quiet bit 51 set; a single finite value is +0; an empty reduction raises |
| `scipy.special.erf` | `jj.scipy_special_erf` | `scipy_special_erf` | yes | other dtypes, `out=` |
| `scipy.special.erfc` | `jj.scipy_special_erfc` | `scipy_special_erfc` | yes | same |
| `scipy.special.log_expit` | `jj.scipy_special_log_expit` | `scipy_special_log_expit` | yes | same |
| `scipy.special.ndtr` | `jj.scipy_special_ndtr` | `scipy_special_ndtr` | yes | same |
| `numpy.add` | `jj.numpy_add` | `numpy_add` (dyad) | yes | promotion, casting, masks, `out=` |
| `numpy.subtract` | `jj.numpy_subtract` | `numpy_subtract` | yes | same |
| `numpy.multiply` | `jj.numpy_multiply` | `numpy_multiply` | yes | same |
| `numpy.divide` | `jj.numpy_divide` | `numpy_divide` | yes | promotion, casting, masks, `out=` |
| `numpy.sum` | `jj.numpy_sum` | `numpy_sum` / `numpy_sum axis k` | yes | axis tuples, dtype, masks, `out=`; phrase/Python lack `keepdims` |
| `numpy.mean` | `jj.numpy_mean` | `numpy_mean` / `numpy_mean axis k` | yes | same; empty mean semantics differ in vector pilot |
| `numpy.prod` | `jj.numpy_prod` | `numpy_prod` / `numpy_prod axis k` | yes | same |
| `numpy.cumsum` | `jj.numpy_cumsum` | `numpy_cumsum` / `numpy_cumsum axis k` | yes | dtype selection, Bool, `out=` |
| `numpy.cumprod` | `jj.numpy_cumprod` | `numpy_cumprod` / `numpy_cumprod axis k` | yes | same |
| `numpy.var` | `jj.numpy_var` | `numpy_var` / `numpy_var axis k` | yes | axis tuples, masks, `out=`; Python uses population `ddof`; phrase/Python lack `keepdims` |
| `numpy.std` | `jj.numpy_std` | `numpy_std` / `numpy_std axis k` | yes | same |
| `numpy.min` | `jj.numpy_min` | `numpy_min` / `numpy_min axis k` | yes | masks, `out=`, `initial`; phrase/Python lack `keepdims` |
| `numpy.max` | `jj.numpy_max` | `numpy_max` / `numpy_max axis k` | yes | same |
| `numpy.argmin` | `jj.numpy_argmin` | `numpy_argmin` / `numpy_argmin axis k` | yes | Float64 only; ranks 0–2; axes −2…1; no `keepdims`; empty reduction still errors |
| `numpy.argmax` | `jj.numpy_argmax` | `numpy_argmax` / `numpy_argmax axis k` | yes | same |
| `numpy.any` | `jj.numpy_any` | `numpy_any` / `numpy_any axis k` | yes | same; also `numpy_any` of the four predicates, with or without one axis |
| `numpy.all` | `jj.numpy_all` | `numpy_all` / `numpy_all axis k` | yes | same, including the four predicate compositions |
| `numpy.count_nonzero` | `jj.numpy_count_nonzero` | `numpy_count_nonzero` / `… axis k` | yes | same; result is Int64; also the four predicate compositions |
| `numpy.isfinite` | `jj.numpy_isfinite` | `numpy_isfinite` | yes | Float64 only; Boolean result; prepared under `numpy_all`, `numpy_any`, and `numpy_count_nonzero` |
| `numpy.isinf` | `jj.numpy_isinf` | `numpy_isinf` | yes | same |
| `numpy.isnan` | `jj.numpy_isnan` | `numpy_isnan` | yes | same |
| `numpy.signbit` | `jj.numpy_signbit` | `numpy_signbit` | yes | same |
| `numpy.where` | `jj.numpy_where` | — | — | masks, optional `out`, full broadcast table |
| `numpy.transpose` | `jj.numpy_transpose` | `numpy_transpose y` | yes | reverses axis order; ranks 0–2; an empty shape `(2, 0)` becomes `(0, 2)`; rank 3 stays outside prepare; an axes list stays typed; the J verb `transpose` is unchanged |
| `numpy.swapaxes` | `jj.numpy_swapaxes` | — | — | — |
| `numpy.moveaxis` | `jj.numpy_moveaxis` | — | — | — |
| `numpy.flip` | `jj.numpy_flip` | `numpy_flip` / `numpy_flip axis k` | yes | Float64 only; ranks 0–2; axes −2…1 |
| `numpy.flipud` | `jj.numpy_flipud` | `numpy_flipud y` | yes | reverses axis 0; a scalar raises |
| `numpy.fliplr` | `jj.numpy_fliplr` | `numpy_fliplr y` | yes | reverses axis 1; a vector or a scalar raises |
| `numpy.take` | `jj.numpy_take` | `data numpy_take indices` | phrase on main, prepare in [draft #12](https://github.com/davidmashburn/mojj/pull/12) | flattens and uses RAISE; prepared data are Float64 and direct indices are Int64; a selected axis and the other modes stay typed; the J verb `take` is unchanged |
| `numpy.take_along_axis` | `jj.numpy_take_along_axis` | `data numpy_take_along_axis indices` / `data numpy_take_along_axis axis k indices` ([draft #15](https://github.com/davidmashburn/mojj/pull/15)) | [Draft #16](https://github.com/davidmashburn/mojj/pull/16) | Prepared data are rank-one or rank-two Float64 arrays. Direct index arrays are Int64. [Draft #20](https://github.com/davidmashburn/mojj/pull/20) borrows normalized buffers when both inputs are names. Computed inputs still materialize. Omitting the axis selects the last axis. Flattening with `None` is available through the typed API. |
| `numpy.searchsorted` | `jj.numpy_searchsorted` | `sorted numpy_searchsorted keys` | yes | side LEFT; Int64 indices with the shape of the keys; RIGHT stays typed; a non-vector search array is an error |
| `numpy.interp` | `jj.numpy_interp` | — | — | N-D, non-Float64 |
| `numpy.gradient` | `jj.numpy_gradient` | `numpy_gradient y` | yes | spacing 1 and edge order 1; coordinates, edge order 2, and N-D stay typed; fewer than two samples is an error |
| `numpy.convolve` | `jj.numpy_convolve` | `x numpy_convolve y` | yes | full mode; nonempty Float64 vectors; same and valid stay typed |
| `numpy.correlate` | `jj.numpy_correlate` | `x numpy_correlate y` | yes | valid mode; nonempty Float64 vectors; `[1, 2, 3]` with `[2, -1]` is `[0, 1]` and the swap is `[1, 0]`; full and same stay typed |
| `numpy.sort` | `jj.numpy_sort` | `numpy_sort` / `numpy_sort axis k` | yes | stable; no `kind=`; phrase and prepare default to the last axis; typed `axis=None` still flattens; ranks 0–2 |
| `numpy.argsort` | `jj.numpy_argsort` | `numpy_argsort` / `numpy_argsort axis k` | yes | same; indices are Int64; a scalar returns index 0 |
| `numpy.concatenate` | `jj.numpy_concatenate` | — | — | phrase join; tuples, casting policy |
| `numpy.stack` | `jj.numpy_stack` | — | — | same |
| `numpy.average` | `jj.numpy_average` | `numpy_average` / `data numpy_average weights` / `data numpy_average axis k weights` | yes | no axis averages every element; empty lane errors; left is data and right is weights; `keepdims` stays typed |
| `scipy.special.entr` | `jj.scipy_special_entr` | `scipy_special_entr` | yes | `out=`; map–reduce fusion is phrase-only composition |
| `scipy.special.rel_entr` | `jj.scipy_special_rel_entr` | `scipy_special_rel_entr` | yes | ranks 0–2; `out=` |
| `scipy.special.xlogy` | `jj.scipy_special_xlogy` | `scipy_special_xlogy` | yes | same |
| `scipy.special.xlog1py` | `jj.scipy_special_xlog1py` | `scipy_special_xlog1py` | yes | same |
| `scipy.special.logsumexp` | `jj.scipy_special_logsumexp` | `scipy_special_logsumexp` / `scipy_special_logsumexp axis k` | yes | no axis reduces every element; an empty lane is negative infinity, including a rank-2 empty whole-array reduction; axis tuples and weights stay typed |
| `scipy.special.softmax` | `jj.scipy_special_softmax` | `scipy_special_softmax` / `scipy_special_softmax axis k` | yes | no axis normalizes every element; the result keeps its shape; an empty reduction axis is an error |
| `scipy.special.log_softmax` | `jj.scipy_special_log_softmax` | `scipy_special_log_softmax` / `scipy_special_log_softmax axis k` | yes | no axis normalizes every element in log space; the result keeps its shape; an empty reduction axis is an error; finite axis values can differ from SciPy by about 1e-15 |
| `scipy.integrate.simpson` | `jj.scipy_integrate_simpson` | `scipy_integrate_simpson y` / `scipy_integrate_simpson axis k` | yes | spacing 1; a missing axis is the last axis; ranks 0–2; an empty axis is an error; a scalar raises; spacing other than 1 stays typed |
| `scipy.integrate.cumulative_trapezoid` (array) | `jj.scipy_integrate_cumulative_trapezoid` | `scipy_integrate_cumulative_trapezoid y` / `scipy_integrate_cumulative_trapezoid axis k` | yes | spacing 1; a missing axis is the last axis and that axis becomes one shorter; ranks 0–2; one sample becomes an empty axis; coordinates and an initial value stay typed |
| `scipy.sparse.csr_matvec` | `jj.scipy_sparse_csr_matvec` | — | — | sparse dtype, transpose |
| `scipy.spatial.distance.cityblock` | `jj.scipy_spatial_distance_cityblock` | — | — | batch / ndarray |
| `scipy.spatial.distance.euclidean` | `jj.scipy_spatial_distance_euclidean` | — | — | same |
| `scipy.spatial.distance.sqeuclidean` | `jj.scipy_spatial_distance_sqeuclidean` | — | — | same |
| `scipy.spatial.distance.chebyshev` | `jj.scipy_spatial_distance_chebyshev` | — | — | same |
| `scipy.spatial.distance.canberra` | `jj.scipy_spatial_distance_canberra` | — | — | same |
| `scipy.spatial.distance.braycurtis` | `jj.scipy_spatial_distance_braycurtis` | — | — | same |

Registry reference (phrase words enumerated by [`tests/registered_words.mojo`](https://github.com/davidmashburn/mojj/blob/56a8b05/tests/registered_words.mojo)): axis verbs `numpy_diff`, `numpy_sum`, `numpy_cumsum`, `numpy_cumprod`, `numpy_mean`, `numpy_prod`, `numpy_var`, `numpy_std`, `numpy_min`, `numpy_max`, `numpy_flip`, `numpy_sort`, `numpy_argsort`, `numpy_average`, `scipy_special_logsumexp`, `scipy_special_softmax`, `scipy_special_log_softmax`, `scipy_integrate_simpson`, `scipy_integrate_cumulative_trapezoid`; reductions `numpy_all`, `numpy_any`, `numpy_argmax`, `numpy_argmin`, `numpy_count_nonzero`; unaries in `UnaryRegistry`; predicates `numpy_isfinite`, `numpy_isinf`, `numpy_isnan`, `numpy_signbit`; dyads `numpy_add`, `numpy_subtract`, `numpy_multiply`, `numpy_divide`, `numpy_convolve`, `numpy_correlate`, `numpy_searchsorted`, `scipy_special_rel_entr`, `scipy_special_xlogy`, `scipy_special_xlog1py`. Weighted `numpy_average` is the same dyad with the right noun as weights. [Draft #15](https://github.com/davidmashburn/mojj/pull/15) adds the axis-capable dyad `numpy_take_along_axis`.

Prepared Python axis encoding supports ranks 0–2 and axes −2…1 only ([`array_runtime.mojo`](https://github.com/davidmashburn/mojj/blob/56a8b05/python/array_runtime.mojo)); higher rank or axis falls back or errors per tests.

## Largest gaps a follow-up could close (no new dtype or language construct)

1. **Done — Python prepare for index and predicate reductions.** `numpy_all`, `numpy_any`, `numpy_argmax`, `numpy_argmin`, `numpy_count_nonzero`, and the four predicates run through `prepare` at ranks 0–2 ([`7cddba5`](https://github.com/davidmashburn/mojj/commit/7cddba5)). ABI 5 adds a storage code for Boolean and Int64 results. `keepdims` and predicate–reduction composition stay out.

2. **`keepdims` on phrase and prepare** — Typed `numpy_sum`, `numpy_mean`, `numpy_prod`, `numpy_min`, `numpy_max`, `numpy_var`, `numpy_std`, and truth/index reductions already accept keyword-only `keepdims=True` (inventory A2); phrase and Python paths do not. Exposing the existing typed flag in the emitter would close a contract gap without new kernels.

3. **Array integration helpers** — `scipy_integrate_simpson` is a last-axis phrase at spacing 1 ([`e43154d`](https://github.com/davidmashburn/mojj/commit/e43154d)). Python prepare runs it at ranks 0–2 ([`17c03d8`](https://github.com/davidmashburn/mojj/commit/17c03d8)). Array `scipy_integrate_cumulative_trapezoid` is a last-axis phrase at spacing 1 ([`13189bd`](https://github.com/davidmashburn/mojj/commit/13189bd)). Python prepare runs it at ranks 0–2 ([`0ba4f1e`](https://github.com/davidmashburn/mojj/commit/0ba4f1e)). `numpy_concatenate` and `numpy_stack` remain typed-verified slices with no parser words. `numpy_average` is a phrase for the unweighted reduction and for weights on the right ([`310f6d9`](https://github.com/davidmashburn/mojj/commit/310f6d9), [`56a2e12`](https://github.com/davidmashburn/mojj/commit/56a2e12)). Python prepare runs both forms at ranks 0–2 ([`8924484`](https://github.com/davidmashburn/mojj/commit/8924484), [`603168b`](https://github.com/davidmashburn/mojj/commit/603168b)). `keepdims` stays typed.

4. **Done — entropy dyad phrases and prepare.** `scipy_special_rel_entr`, `scipy_special_xlogy`, and `scipy_special_xlog1py` are dyadic phrases ([`76de5c4`](https://github.com/davidmashburn/mojj/commit/76de5c4)). Python prepare calls the same typed kernels at ranks 0–2 ([`0f1b0f3`](https://github.com/davidmashburn/mojj/commit/0f1b0f3)). A one-argument phrase is rejected.

5. **Done — prepare accepts twelve predicate reductions.** `numpy_all`, `numpy_any`, and `numpy_count_nonzero` over the four predicates run as two existing steps ([`6f5c80a`](https://github.com/davidmashburn/mojj/commit/6f5c80a)). This matches NumPy values, including one axis. It does not use the fused phrase reader. `numpy_argmax`, `numpy_argmin`, `numpy_sum`, and a non-predicate producer stay rejected.