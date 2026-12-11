# S3: complex Float64 pairs and an arbitrary-length FFT

This is a working **trial**, not a public FFT or complex dtype. It implements
forward and inverse transforms in Mojo over actual Mojj `Noun` storage. It needs
no Python numerical package, FFT provider, core changes, or new dependencies.
The focused run and its limits are recorded in [verification.md](verification.md)
and [results.json](results.json).

The task comes from S3 in `origin/project-planning:plans/work-packages.md` and the
transform wave in `plans/numpy-scipy.md`, inspected at
`9d6b4c2195e03658f46d4a76bfb031f87573c15d`. That dependency on a complex
representation is resolved **for this experiment** by the following layout.
It does not establish general complex support or close the roadmap's axes,
batching, planning, threading, or backend-selection obligations.

## Reproduce

From the repository root:

```sh
pixi run python tests/trials/fft/check.py
```

The runner checks Mojo **1.1.0**, builds `trial.mojo` with `-O3`,
`--fp-mode contract=off`, and `-I src`, runs the focused policies and differential
fixtures, then measures conversion and transforms. Compilation, executable,
fixture input, and raw numerical output are temporary and cleaned up. A successful
run writes `results.json`; `--output PATH` selects another report. On failure,
the runner exits nonzero and does not refresh an earlier success report: check
the report's timestamp and source hashes. No core suites or package builds run.

Files:

- [fft.mojo](fft.mojo): representation validation, pack/unpack, workspace sizing,
  and the transform.
- [trial.mojo](trial.mojo): storage/ownership/policy assertions, a Mojj phrase
  consuming the spectrum, bit-exact text transport, and timing batches.
- [check.py](check.py): independent direct DFT, deterministic fixtures,
  differential checks, environment/source identity, and JSON evidence.
- [verification.md](verification.md), [results.json](results.json): the observed
  run, bounded completion assessment, and machine-readable evidence.

## Layout, validation, ownership, and conversion

One complex vector of length `n` is an ordinary row-major Float64 `Noun` with
shape **`[n, 2]`** and buffer
`[real[0], imag[0], real[1], imag[1], ...]`. Both components are Float64, so each
complex value has 16 payload bytes. `n` counts complex values, while
`Noun.length()` counts **`2*n` Float64 atoms**. Even a singleton has shape `[1,2]`.
This layout carries no type tag distinguishing it from any other two-column
array. Arbitrary Mojj arithmetic does not thereby acquire complex semantics.

Inspection found no existing FFT to reuse in `src/` or `tests/`. The trial reuses:

- `mojj.Noun`, its row-major owned Float64 buffer, `same_shape`, and `set_shape`;
- `Noun.from_owned_float64` to transfer a `List[Float64]` into a noun;
- `mojj._noun_storage._validate_float64` for dtype, rank/dimension consistency,
  atom count, nonnegative dimensions, and foreign-buffer validation;
- the existing `Expr["numpy.sum axis 0"]` to sum the spectrum's two columns and
  check `sum_k X[k] = n*x[0]` in the Mojo policy test;
- the repository's differential-harness pattern of exact Float64 bit transport.

The private validator is an intentional trial dependency, not a new public API.
The local boundary then requires rank two, a trailing axis of exactly two, and
finite components. `pack` accepts two validated, same-shaped Float64 **vectors**,
not scalars, mixed dtypes, or arbitrary shaped/broadcast operands. `unpack`
requires the pair layout. Malformed fields fail before kernel indexing.

`pack(real, imag)` borrows the inputs and allocates one independent `2*n`-Float64
buffer. `unpack(pairs)` borrows the pairs and allocates two independent `n`-element
buffers. Both copy all components: **O(n)** work and **16*n output payload bytes**
per conversion. The implementation zero-fills destinations and validates finite
values too; this is not a zero-copy interleaved/split view. There is no implicit
real-to-complex promotion or Python complex-array adapter.

When a caller already owns an interleaved `List[Float64]`,
`Noun.from_owned_float64(values^)` transfers it and `set_shape([n,2])` sets
metadata. The policy test observes the same data address before and after that
transfer, including after shaping. This avoids an additional **data** copy;
shape metadata still allocates. `Noun(values)` and `with_shape(...)` copy buffers,
so the construction path deliberately uses the owned constructor and `set_shape`.

Transforms borrow the input, allocate their own scratch, and return a fresh owned
Float64 noun. Tests mutate original component vectors, unpacked results,
transformed results, and singleton results to verify independence. Each
differential case also checks the original input buffer after both directions
and the round trip. No scratch or borrowed view escapes a call; Mojo owns and
releases all lists. Singleton copies preserve signed-zero bits.

## Actual FFT and normalization

`transform(pairs, Direction.FORWARD)` computes

```text
X[k] = sum_j x[j] * exp(-2*pi*i*j*k/n)
```

`Direction.INVERSE` changes the exponent sign and divides by **n**. The local
`Direction` type names those two choices; unsupported values raise an error.

For every `n > 1`, including powers of two and primes, the implementation uses
**Bluestein's chirp convolution**, padded to
`m = next_power_of_two(2*n - 1)`. With `s=-1` for forward and `s=+1` for inverse,
`c[j] = exp(s*pi*i*j*j/n)`, `a[j]=x[j]*c[j]`, and the mirrored convolution kernel
is `b[+j]=b[-j]=conj(c[j])`. The output is `c[k]*(a*b)[k]`, additionally divided
by `n` for the inverse.

Three iterative in-place radix-2 Cooley-Tukey transforms implement that
convolution: two forward transforms, pointwise complex multiplication, then one
inverse transform. The radix-2 inverse divides by **m** to normalize convolution;
the requested inverse's **1/n** is separate. This is an **O(m log m) FFT**, not a
quadratic DFT labeled as an FFT or a round trip delegated to Python.

Chirp squares are reduced modulo `2*n` in integer arithmetic **before** conversion
to Float64. At the trial limit, `j*j` fits in the toolchain's 64-bit `Int`.
Radix-2 twiddles use direct sin/cos values per stage instead of long floating-point
recurrences. These are accuracy choices; no automatic optimization or speedup
over an established library is claimed.

## Workspace and policies

The transform's two work buffers each contain `2*m` Float64 values. Their combined
scratch payload is **32*m bytes**. Input and output each contribute **16*n bytes**;
an upper bound on simultaneous Float64 payload including them is
`32*m + 32*n` bytes. The result is transferred into its noun without a second
output data copy. Scratch sizing and real maximum-length execution are checked.
This accounting excludes allocator capacity/overhead, list/noun/shape metadata,
runtime/compiler memory, caller-retained arrays, and Python/text I/O. It is **not
a measurement of peak RSS**. Compiler lifetime shortening could reduce overlap.

| Policy | Trial behavior and check |
| --- | --- |
| Empty | `[0,2]` is valid for pack/unpack; either FFT direction raises a nonempty error. |
| Singleton | Either direction returns an independent, bit-preserving copy; no convolution workspace. |
| Admitted lengths | **1 through 65,536**; no factorization restrictions within that range. |
| Oversize | 65,537 is exercised and rejected before allocating FFT scratch. The cap is deliberate, not a toolchain failure. |
| Prime maximum probe | **65,521**, with primality checked independently in Python; `m=131,072`. |
| Maximum workspace | At `n=65,536`, `m=131,072`: **4,194,304 bytes (4 MiB)** scratch and **6,291,456 bytes (6 MiB)** input + output + scratch payload upper bound. |
| Nonfinite | NaN and either infinity are rejected, including in the imaginary lane. |
| Large finite magnitude | Finite validation does not prevent intermediate overflow. Near-Float64-limit inputs and subnormal accuracy are not supported claims. Tests scale ordinary fixtures by `1e-100` and `1e100`. |
| Allocation failure | Uses ordinary Mojo list allocation; no custom allocator, configurable workspace budget, or allocation-failure recovery was tried. |

Every `n>1` uses Bluestein even if radix-2 alone would suffice. Scratch is
reallocated, the kernel FFT is recomputed, and chirps are recomputed per call.
There are no reusable plans, output-buffer API, axis selection, batches,
real-input half spectra, complex public operators, parallel kernels, or phrase
registration. Increasing the cap requires new workspace, integer-range, runtime,
and error measurements.

## Independent numerical checks and cost protocol

The runner uses the **defining direct DFT in Python's standard library**, with
integer phase reduction, `math.sin/cos`, and `math.fsum` accumulation. It shares
neither Bluestein nor radix-2 code with the implementation and needs no NumPy.
It remains a Float64/libm oracle, not an arbitrary-precision proof.

The 81 fixtures include every length 1..65, larger lengths
97, 127, 257, 1009, 4093, 4096, 65521, and 65536, pure imaginary input, complex
DC and impulses (including a shifted impulse), alternating input, zeros, and
small/large magnitudes. Inputs and outputs cross the subprocess boundary as
integer bit patterns, so decimal formatting adds no numerical error.

For **both directions**, all bins are checked when `n <= 1009`; otherwise bins
`{0,1,2,5,n//7,n//3,n//2,n-2,n-1}` are checked. This gives **7,764 independently
checked complex bins**. Every output value is required to be finite, and every
one of **143,092 complex input values** is checked by inverse(forward(input)).
Large transforms therefore have an all-bin round trip and a **sampled** independent
oracle, not an all-bin independent oracle. Compensating forward/inverse defects
outside those bins are not excluded.

The acceptance budgets are fixed in `check.py`:

- Forward absolute complex error <= `5e-13 * sum(abs(input))`.
- Inverse absolute complex error <= `5e-13 * sum(abs(input)) / n`.
- Round-trip absolute complex error <= `5e-12 * max(abs(input))`.

The zero case must be exactly zero. These are normwise budgets, not per-bin
relative tolerances or bit-exact NumPy promises. Complex DC and origin-impulse
fixtures also have independent analytical assertions, so missing `1/m`, missing
`1/n`, and an incorrectly normalized forward transform cannot hide in a round trip.

Conversion and transform costs are measured separately with Mojo
`perf_counter_ns`, after a warm-up, in seven batches per size. Sizes are 17,
1024, 4093, 65521, and 65536; repetitions are `max(1,4096//n)` per batch.
Every timed operation includes its validation, allocations, copies/zero-fill,
and normal owned-result replacement. Forward and inverse include chirps and
all three radix-2 transforms. Inputs are prepared outside timing; text I/O,
Python, and compilation are excluded. Raw samples, repetitions, and
median/min/max are retained in `results.json`. Fixed operation order and a shared
host can produce noisy ranges: these samples describe this experiment and are
not a controlled speed comparison or portable crossover rule.
