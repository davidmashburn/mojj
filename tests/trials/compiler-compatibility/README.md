# Standalone Mojo compiler checks

Run the six files independently of any application. From the repository root,
use the pinned compiler or supply a separate locked Pixi environment containing
Mojo and Python 3.

```sh
trial="$PWD/tests/trials/compiler-compatibility/run.py"
pixi run --locked python3 "$trial"
pixi run --manifest-path "$NIGHTLY_MANIFEST" --locked python3 "$trial"
```

For the advisory run, create a separate Pixi workspace for `osx-arm64`
with channels `https://conda.modular.com/max-nightly/` and `conda-forge`
in that order. Set `mojo = "==1.4.0.dev2026122109"` under `[dependencies]`,
run `pixi install` in that directory and set `NIGHTLY_MANIFEST` to the
absolute path of its `pixi.toml`.

The runner prints the compiler build, effective target, command, source
diagnostics, exit codes and observed output. It builds each file separately
with default flags in a temporary directory. A zero exit means each result
was classified. An unsupported declaration is recorded separately from an
expected rejection. Other build failures, an accepted overlapping mutation,
a missing warning, a failed run or different stdout fail the check. Changes
to diagnostic wording may need review.

## Observations on December 21, 2026

Both runs used macOS 27.2.1, target `arm64-apple-darwin27.2.0`, CPU
`apple-m4`. The pin was Mojo 1.1.0 (`8189361e`) and the isolated advisory
nightly was 1.4.0.dev2026122109 (`a3f19d97`). Both runners exited 0.
Entries show build/run exit codes and output. A dash means no execution.

| Probe | Pinned | Nightly |
| --- | --- | --- |
| `enum_match` | 1/– unsupported | 0/0 `-1 1` |
| `payload` | 1/– unsupported | 0/0 `3 -7` then `empty` |
| `omitted` | 1/– unsupported | 0/0 warning naming `empty`, then `continued` |
| `async_decl` | 0/– declaration accepted | 1/– unsupported |
| `disjoint` | 0/0 `4 6` | 0/0 `4 6` |
| `overlap` | 1/– aliasing error | 1/– aliasing error |

Unsupported files failed at line 1, column 1 with `expressions must not
appear at file scope`. The pinned compiler never reached the omitted
case. The [enum and union reference](https://mojolang.org/docs/reference/enum-union-declarations/)
specifies a warning and fallthrough for a nonexhaustive match in this context.
The [mutable argument](https://mojolang.org/docs/manual/tour/functions/)
probes differ in whether two arguments refer to the same integer.
Both compilers diagnosed `aliasing values passed mutably` in the second call
pattern. The [async declaration](https://mojolang.org/releases/v1.1.0/)
probe only tests whether an unused function builds.

These checks do not exercise task suspension or cancellation, collection
invalidation, owned callbacks, application compatibility or other targets.
They leave the supported compiler unchanged.
