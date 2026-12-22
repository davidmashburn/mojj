# One active noun payload

`storage.mojo` keeps the existing scalar rank, implicit vector length and
explicit higher-rank dimensions. A six-way `Variant` contains either one
scalar or one owned list, with a distinct arm per dtype. Empty arrays
therefore retain their dtype. The adapter calls `_validate_owned` before
any source copy could discard a foreign buffer, then checks scalar/list
agreement and validates the reconstructed noun on the way back.

Run from the repository root with the locked environment. The Python
probe needs a loadable shared CPython. Resolve its library and matching
home before entering Pixi when the environment lacks one.

```sh
pixi run --locked mojo run --fp-mode contract=off -I src tests/trials/noun-storage/trial.mojo
pyhome="$(python3 -c 'import sys; print(sys.base_prefix)')"
lib="$(python3 -c 'import sysconfig as s; print((s.get_config_var("PYTHONFRAMEWORKPREFIX") or s.get_config_var("LIBDIR")) + "/" + s.get_config_var("LDLIBRARY"))')"
test -f "$lib" && pixi run --locked env MOJO_PYTHON_LIBRARY="$lib" PYTHONHOME="$pyhome" \
    mojo run --fp-mode contract=off -I src -I python tests/trials/noun-storage/boundary.mojo
```

The first command checks shape, dtype, exact atom bits, ownership and
malformed input diagnostics. It sends restored operands through the
existing append verb for Bool/Int and Int/Float64 promotion. The second
uses Python's `array` and `ctypes` with the binding's Mojo input and
output helpers. It covers an integer above 2^53, signed zero, Bool output,
an empty matrix and a null buffer. Installed wheels and NumPy's own
input normalization remain separate checks.

## Observed on macOS 27.2.1 arm64

On Mojo 1.1.0 (8189361e) both commands exited 0. The Python probe used
CPython 3.14.7 because the Pixi Python 3.15 installation had no shared
library. Inline size was 136 bytes for `Noun` and 64 for `Packed`.
All timing checksums passed, but the host's one-minute load average
was above 390. The timings were too noisy to rank the two representations.
Linux and installed Python consumers were not exercised here.

## Reading the measurements

`size_of` reports inline bytes only. The two length scans use prebuilt
descriptors for all three scalars, three vectors and one empty matrix.
Each arm makes 20,000 passes with a varying index and a non-inlined read.
Both descriptor addresses escape through `keep` on every iteration.
The checksums must equal the independently computed atom count. Times
include loop, indexing, call and barrier costs. A separate timer measures
1,000 validated Float64 pack/unpack pairs, including two owned copies,
with each intermediate buffer address exposed. Discard the first pair
and alternate which scan runs first over the seven recorded pairs.
Changing vector size changes copy volume. A length query touches only
the descriptor.

## Existing field users

On `6a18216` the following lexical search outside `nouns.mojo` found
339 matches in 44 files. It counts field spellings, without resolving
receiver types.

```sh
rg --stats -g '*.mojo' -g '!nouns.mojo' '\.(int|float|bool)_values?\b' src/mojj python | tail -9
```

- [Atomic promotion](../../../src/mojj/_atomic.mojo) replaces buffers and
  updates the dtype as cells arrive. It would need an operation that
  replaces the active payload.
- [Array construction](../../../src/mojj/arrays.mojo) appends to typed
  lists. [NumPy kernels](../../../src/mojj/numpy_arrays.mojo) pass both
  the scalar and list fields into loops, even when only one is active.
- [Python conversions](../../../python/array_runtime.mojo) install an
  owned Int buffer and expose addresses of active scalars or lists.
  Those addresses must stay valid through the binding's output copy.

Keep the public representation unchanged. This trial leaves those callers
on their existing storage and pays the adapter cost explicitly. It does
not establish allocation counts or end-to-end performance.
