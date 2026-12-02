# An in-process Python API for Mojj

Proposed 2026-12-01. Ship one named operation that calls compiled Mojj from the calling Python process. A user should be able to install the package, import it from a notebook and pass ordinary values or an array directly.

```python
import mojj as jj
import numpy as np

jj.square(-2.5)                          # 6.25
jj.square([1, -2, 3])                    # [1.0, 4.0, 9.0]
x = np.arange(6, dtype=np.float64)[::-2]
jj.square(x)                             # array([25., 9., 1.])
```

## Evidence from the dirty checkout

Implementation baseline was local main at `4dfb41df8dd9fee4ff12c89c555853f0c5024525`, one commit ahead of its tracking ref. Planning baseline was `fd3db41cb2b93b70de37bd02093fbe6064a9fda9`. The observations include working-tree changes to the launcher, manifest, public exports and expression code, plus untracked scientific kernels and fixtures. The SHAs alone cannot reproduce that state.

* `bin/mojj` opens a Mojo REPL with `subprocess.Popen`. Its explain command builds and invokes a parser executable. Neither entry point returns native Python results from an imported binding.
* `src/mojj/strings.mojo` specializes `Expr[source: StringLiteral]` and exposes scalar, vector, monadic and dyadic consumers. The dirty runtime parser used by `bin/explain.mojo` produces tokens and grouping information. Evaluation in `_session.mojo` still takes a literal source parameter.
* `src/mojj/numpy_arrays.mojo` already implements add, diff and sum over owned Float64 nouns with explicit shape. These are candidates for a second operation. `StridedView` in `views.mojo` borrows a Mojo list header. A Python buffer has a different owner and representation. See the [NumPy/SciPy roadmap](numpy-scipy.md) for the independent operation-conformance work.

## Binding probe and result

On Darwin arm64, Pixi supplied Mojo 1.1.0 (8189361e) and CPython 3.15.2. In a disposable directory I built a native library against the dirty source tree. The minimal scalar probe was:

```mojo
import mojj as jj

@export
def mojj_square(x: Float64) abi("C") -> Float64:
    return jj.Square.apply(x)
```

From the implementation root the build command was equivalent to:

```sh
pixi run mojo build --emit shared-lib --fp-mode contract=off -I src "$tmp/spike.mojo" -o "$tmp/libprobe.dylib"
```

Python loaded the absolute library path with `ctypes.PyDLL`, declared one `c_double` argument and a `c_double` return, and checked −3, 0 and 2.5. All three passed. A second export accepted input and output double pointers and a machine-sized count, copied input into a Mojo list, called `jj.Expr["*:"].map_owned(values^)`, copied results to caller storage and returned an Int32 status. Python declared both pointer types and `c_ssize_t` explicitly. A reversed `array('d')` view and an empty view passed. With a separate cached Python 3.13 / NumPy 2.5.5 environment, negative-stride, read-only broadcast (zero stride) and empty ndarrays matched `np.square`. The wrapper copied `memoryview(a).tobytes(order="C")` into aligned ctypes storage before calling. These tests establish real in-process computation and logical-order **copied** interop.

High confidence in a local copy-based slice on this platform. A compiler or runtime change requires repeating the probe. `otool -L` showed an absolute temporary install name and an `@rpath/libKGENCompilerRTShared.dylib` dependency. The linker warned about an object built for macOS 27.2 when linking for 27.0. Standalone installation, Linux, error propagation, threaded use, wheel redistribution and call overhead remain unverified. The full Mojo suite, demo and package smoke were skipped for this plan-only probe.

## First implementation slice

1. Add an optional Python package with one public function, `square`, and a private, versioned C ABI library. Build it ahead of time in Pixi. Load by package-relative path, check its ABI version and report a missing/incompatible library as an import error with the loader diagnostic. Keep imports and calls independent of the compiler, CLI, working directory and network. Keep the pure Mojo package consumable on its own.
2. Use the same compiled `Expr["*:"]` for scalar and vector evaluation via `apply` and `map_owned`. Expose a fixed-width status return and caller-owned output parameters, including for the scalar case. Give the vector function an explicit output capacity. Check counts, size arithmetic, capacity and pointers before access, handle zero length without dereferencing, and commit output only after evaluation succeeds. Catch Mojo errors inside the export. Return diagnostics through bounded caller-provided storage; a shared last-error string would race. Define named statuses on both sides and verify their wire values. Translate invalid types to TypeError, unsupported shape or domain errors to ValueError, size/conversion overflow to OverflowError, and unexpected native failures to RuntimeError.
3. Accept built-in float and int scalars plus flat lists and tuples of them. Produce a float or a fresh list of floats. Propose rejecting bool, nested/ragged data, and integers that cannot round-trip exactly through Float64. Preserve normal Float64 behavior for signed zero, NaN and infinity. Route array/buffer inputs before sequence conversion so unsupported dtypes get an explicit error.
4. Accept direct, native-endian Float64 buffers (item size eight) of rank zero or one, including read-only exporters. Validate format, rank, dimensions, byte count and direct addressing before copying. A rank-zero buffer yields a float. For vectors, return a fresh Float64 ndarray for ndarray input and a list for other accepted exporters. Keep NumPy optional and test plain Python use without it. Reject byteswapped, structured, complex, object, Float32, indirect buffers and higher ranks for this slice. No implicit flattening or promotion of arrays.
5. Copy values in logical order, including positive, negative and zero **byte** strides. Retain the memoryview until the copy finishes. Python owns aligned contiguous scratch buffers through the synchronous call; Mojo owns its temporary list and returns no internal pointers. Publish an independently owned result. The copy path also handles unaligned input. Keep the GIL for the initial call and document that callers must prevent concurrent native writes to input during copying. A later direct reader would need exporter lifetime, alignment, byte order, bounds and mutation rules of its own. [CPython buffer protocol](https://docs.python.org/3/c-api/buffer.html)

## Packaging and acceptance gates

Start with a locally installed package in the pinned Pixi environment. Keep the Mojo build at package-build time and test the installed Python package from outside the checkout. Existing `mojo precompile` and `package-smoke` exercise a Mojo consumer of a .mojoc package. Python needs the linked platform library and its runtime dependency closure. Before offering platform wheels, inspect Darwin install names, rpaths and deployment target; inspect Linux DT_NEEDED, runpaths and glibc baseline. Confirm redistribution terms for required runtime files. Test relocation into clean machines without Pixi, a compiler or the source checkout. Platform tags and supported Python minors should reflect passing installations; the manifest's Python range and osx-arm64/linux-64 targets alone do not establish wheel support.

* Build and import on both manifest platforms. Call repeatedly with process-launch functions disabled during import and evaluation. Compare the scalar and vector results against direct Mojj and independent expected values.
* Exercise empty, singleton, rank-zero, sliced, reversed, broadcast, read-only and unaligned arrays. Check dtype, rank, logical order and output ownership; mutate/delete inputs and force garbage collection before reading outputs. Check special floats, a lossy large integer, bool, ragged inputs, wrong dtype/endian and rank two. Test import and scalar/list calls with NumPy absent.
* Exercise the ABI with undersized output and out-of-range lengths without allocating huge arrays. Check status, Python exception and a successful call immediately afterward. Verify that failed calls leave caller output untouched. Run the repository test, demo and package-smoke tasks when integrating the binding. Preserve a separate clean-install smoke for each claimed wheel.

## Expression and array work after the slice

Named Python functions can dispatch to more build-time specializations and expose their existing Mojj descriptions. A dictionary of precompiled phrases could accept an exact known string and reject unknown entries. Arbitrary Python strings cannot instantiate `StringLiteral` at runtime. For user-defined expressions, compare an explicit build step that generates a module against a runtime evaluator over the existing parser's AST. The former needs safe literal encoding, build tools, cache invalidation and compiler diagnostics. The latter needs agreement with typed evaluation on names, valence, shape, error order and descriptions. Use the same phrase corpus for both. Keep compilation explicit until a caller establishes which experience matters. [Expression frontends](../ideas/expression-frontends.md)

For higher ranks, carry every dimension, including zero extents, through noun construction and result conversion. Verify broadcast, axis and reduction semantics for each operation against the existing NumPy fixtures. Measure conversion and kernel time separately before adopting borrowed inputs or a CPython extension with direct buffer access. Zero-copy output additionally requires a Python-visible owner with a compatible deallocator and a tested lifetime across derived views. Multi-dtype promotion, arbitrary expressions, free-threaded Python and broad binary distribution each need separate evidence.

**Decisions for the user.** Is a small catalog of ahead-of-time operations sufficient for the first caller, or is running user-authored phrases the primary goal? Is the proposed Float64-only contract with container-sensitive results appropriate, or does that caller require dtype preservation? Is a Pixi-local install useful before standalone wheels exist, and which OS/Python combinations must install without Pixi? The measured spike supports starting locally under the first assumptions. A requirement for runtime phrases, preserved integer semantics or compiler-free distribution would change the first acceptance gate.

## Installed local binding

Implementation commit `3a91feb` adds in-process `mojj.square` and `mojj.mean` over scalars, flat sequences and native Float64 buffers. On macOS arm64 the isolated install passed all 13 standard-library tests on CPython 3.15.2 and all 16 tests with NumPy on CPython 3.13.11. The checks include empty, reversed and zero-stride inputs, native error translation, and output ownership. The local wheel depends on the pinned Pixi runtime. Linux, relocation and compiler-free distribution need independent installation tests.

## Prepared-phrase experiment

The local M4 experiment in `tests/perf/python-phrases/run.py` let a Python caller prepare two scalar reductions and reuse each on three vectors. Compiling a fresh specialization took about 2.3–2.7 seconds per phrase. With the runtime library already loaded, preparing the same source took 14–353 microseconds. For 32-element inputs, median repeated calls took 0.36–0.59 microseconds through the compiled specialization and 0.54–0.82 through the runtime prototype. These are observations from three local runs, including ctypes dispatch and native input copying. Each run used one preparation observation per phrase and the samples establish no deployment-wide crossover.

Both approaches gave the expected empty, ordinary and signed-input results for `sum divide tally` and `sum of square`. Both rejected malformed syntax. The runtime prototype evaluates only the nodes those examples require and reports a status code. Full diagnostics, dyads, array results, optimized lowering and error-order parity remain open. For a second experiment, prioritize runtime preparation with actionable diagnostics for interactive callers. The existing compiler is already suitable for explicitly preparing a known phrase ahead of repeated batch work.

## Runtime preparation for scalar reductions

Commit `462ea28` adds `mojj.prepare(source)` to the local binding. It parses
once, validates the operand roles and scalar result, and returns a reusable
callable for rank-one Float64 input. Compiled Mojj and the installed runtime
agreed on all 90 phrase/input pairs, including an integer overflow inside a
phrase and the empty mean. Source errors report a byte offset. Tests covered
independent callables, recovery after failure and reversed or zero-stride
buffers. The wheel ran outside the checkout with and without NumPy on macOS
arm64. The timings above describe the earlier prototype. Subsequent commits `95af049` and `b4eac7b` added fused reduction paths and owned vector results. The installed test compares 17 scalar and five vector phrases against six inputs. Native Linux installation and general dyadic calls remain open. [Current Python contract](https://github.com/davidmashburn/mojj/blob/b4eac7b/python/README.md)

## Named array sentences

The first array pilot accepted keyword-bound native Float64 ndarrays of ranks zero through two for sentences composed of `numpy_add`, `numpy_diff` and `numpy_sum`. The worked matrix returned `[23., 25.]` in the installed package. The local implementation report in `tests/perf/python-array-pilot/README.md` measures preparation, complete calls, input and output adapters, native input copying, and the native kernel chain. See A3 for optimization, P1 for a Linux install, and P2 for the next signature requiring new grammar. [Work packages](work-packages.md)

Subsequent feature commits added scientific words and contiguous-input borrowing for recognized prepared axis reductions. Other sentences can still materialize inputs. The [feature API reference](https://github.com/davidmashburn/mojj/blob/33c55fb/python/README.md) gives the accepted grammar, dtype, layout and ownership for each entry point.
