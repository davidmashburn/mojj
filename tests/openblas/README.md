# Retained OpenBLAS matmul prototype

This explicit opt-in path multiplies contiguous rank-two Float64 nouns. It
does not change `jj.matmul` dispatch. Open a trusted OpenBLAS **0.3.x LP64**
shared library yourself, then resolve the provider once:

```mojo
from std.ffi import OwnedDLHandle
import mojj as jj

def product(path: String, a: jj.Noun, b: jj.Noun) raises -> jj.Noun:
    var library = OwnedDLHandle(path)
    var provider = jj.load_openblas_matmul(library)
    # Reuse provider.matmul(a, b) for further products within this lifetime.
    return provider.matmul(a, b)
```

The factory returns a typed object borrowing `library`; its implementation
type and fields are internal. Do not construct it directly. Mojo rejects a
provider escaping its library or a call after moving the library. Inputs are
borrowed only during each product, and every result owns fresh storage that
can outlive the provider, owner and inputs. The provider also exposes an owned
`configuration()` string. It retains no matrix pointers between calls.

The factory requires unsuffixed `openblas_get_config` and `cblas_dgemm`.
Configuration negotiation precedes DGEMM resolution and rejects `USE64BITINT`
(ILP64), `NO_CBLAS`, null/overlong configuration strings, and unrecognized
provider/version prefixes. No DGEMM invocation is used to guess the ABI.
This follows the [OpenBLAS 0.3.26 configuration implementation](https://github.com/OpenMathLib/OpenBLAS/blob/v0.3.26/driver/others/openblas_get_config.c)
and [CBLAS declarations](https://github.com/OpenMathLib/OpenBLAS/blob/v0.3.26/cblas.h).
The library must be trusted native code accurately reporting its build; a
symbol name and configuration string cannot authenticate arbitrary native
code. Symbol-suffixed builds are unsupported and fail the missing-symbol check.

The product reuses ordinary matmul validation and output byte-overflow checks.
All three dimensions must fit signed 32-bit BLAS integers **even for empty
products**, and are checked before allocating output. Empty outer axes return
empty matrices; an empty inner axis returns zeros without entering C. Missing
libraries/providers and malformed inputs raise; there is no native fallback.
Nonempty results use OpenBLAS reduction/FMA semantics and may round differently
from native Mojo. This prototype supplies no performance claim or crossover.

## Concurrency restriction

All provider construction and use must be externally serialized across the
process with every other OpenBLAS operation, including calls made through
other handles or libraries. A single caller thread is the simplest supported
arrangement. `matmul(mut self, ...)` prevents overlapping safe borrows of one
object; it does **not** synchronize distinct objects, handles or external
consumers. The 0.3.26 configuration getter writes a shared static buffer, and
not all single-thread OpenBLAS builds are safe for simultaneous callers
([OpenBLAS build options](https://github.com/OpenMathLib/OpenBLAS/blob/develop/docs/build_system.md)).
Parallel provider calls are unverified and outside this prototype's contract.
No global cache, lock or thread-setting API is installed or called.

## Correctness checks

Run from the repository root in the pinned Mojo environment:

```sh
pixi run sh tests/openblas/run-fixtures.sh /tmp/mojj-openblas-fixtures
```

The C library is a deterministic LP64 **test double**, not OpenBLAS. Seven
rejection variants abort if DGEMM is invoked. Tests cover exact integer
oracles at square/rectangular sizes (including 128 cubed and 128x32x64),
changing inputs, empty axes, malformed nouns, LP64 and output byte guards,
input preservation, independent output ownership, results surviving library
teardown, repeated calls and serial callers with multiple providers/handles.
Load/unload traces check retained lifetime and exact native call counts.
Two negative compilation tests check library escape and use after owner move.

Pass an import root as a second argument to test a precompiled package:

```sh
mkdir -p /tmp/mojj-openblas-package
pixi run mojo precompile src/mojj -o /tmp/mojj-openblas-package/mojj.mojoc
pixi run sh tests/openblas/run-fixtures.sh /tmp/mojj-openblas-packaged /tmp/mojj-openblas-package
```

For a **native x86-64 Linux** correctness run against real trusted LP64
OpenBLAS 0.3.x, with its dependencies available and the caller's environment
already configured:

```sh
# MOJJ_OPENBLAS names the caller-selected absolute shared-library path.
: "${MOJJ_OPENBLAS:?set the path to a trusted LP64 OpenBLAS shared library}"
out=/tmp/mojj-openblas-native
mkdir -p "$out"
git rev-parse HEAD
git status --short
uname -a
pixi run mojo --version
sha256sum "$MOJJ_OPENBLAS"
ldd "$MOJJ_OPENBLAS"
pixi run mojo precompile src/mojj -o "$out/mojj.mojoc"
pixi run mojo build --fp-mode contract=off -I "$out" tests/test_openblas.mojo -o "$out/test-openblas"
"$out/test-openblas" "$MOJJ_OPENBLAS" > "$out/correctness.log" 2>&1
cat "$out/correctness.log"
```

This recipe prints the negotiated configuration and checks exact matrices
without reading a performance clock or changing any thread settings. Native
Linux execution against real OpenBLAS is required to establish real-provider
runtime compatibility; fixture runs and cross-compilation do not establish it.
