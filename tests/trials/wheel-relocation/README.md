# P1: installed-wheel relocation outside Pixi

This trial tests the existing builder's standalone-packaging gap. The
package documents a local Pixi-runtime
installation in [python/README.md](../../../python/README.md), including the
warning to check dependency closure, deployment target and redistribution terms
before bundling runtime files. Earlier installed-wheel checks left the build
runtime available; the [NumPy-file trial](../npy-interop/verification-22c231d.md)
also explicitly excluded portability.

Each platform builds its own actual wheel, verifies its `RECORD`, installs it
with `uv pip install --target`, moves the installation, verifies installed
payload bytes against the archive, and uses an external Python with `-I -S -B`.
The original installation path no longer exists. Environment variables are
supplied as only `PATH`, `HOME`, `TMPDIR` and `LANG`; Python/OS locale additions
are recorded. No site packages are loaded.
The probe covers import and eight real calls, including the compiled prepared
callable, Float64 buffers and a scalar derivative. An audit hook rejects process
launch and socket connections during import and calls. Loaded native image paths
are recorded independently of declared dependencies.

The control leaves Pixi readable. The isolated probe hides the runtime and
source paths. When import fails because the loader cannot find
`libKGENCompilerRTShared`, the current probe records `missing_runtime`. No
isolated API calls ran. Other probe failures are marked `unexpected`.

The optional macOS probe (`--preload-runtime`) repeats the same sandbox and
read-denial checks. It verifies private copies of three Modular libraries
against the Pixi runtime hashes and loads them with `ctypes` in dependency
order. It checks the actual loaded paths and runs the same eight calls against
the unchanged moved wheel. The copies are removed with the temporary directory.
The wheel contains no bundled runtime libraries.

For a completed macOS experiment the driver exits `0` if isolation succeeds,
`1` for the known missing runtime, and `2` for unexpected probe failures,
including a failed preload control. A setup error can also exit nonzero.
Check the reports before interpreting an exit code.

## macOS reproduction

From this worktree, with cached build dependencies and an existing non-Pixi
Python (substitute its absolute path):

```sh
pixi install --frozen --offline
pixi run --frozen python3 tests/trials/wheel-relocation/macos.py \
  --python /opt/homebrew/bin/python3 \
  --output-dir tests/trials/wheel-relocation/.work/macos-default
```

To include the third probe and save `preload.json`, run the following command.

```sh
pixi run --frozen python3 tests/trials/wheel-relocation/macos.py \
  --python /opt/homebrew/bin/python3 \
  --preload-runtime \
  --output-dir tests/trials/wheel-relocation/.work/macos-preload
```

The output directory must not exist. The runner exports tracked build inputs
from the current working copy and records each file's hash, Git revision and
dirty status. It builds from that disposable export with the pinned toolchain,
then removes the export before evaluation. `sandbox-exec` denies reads of this
worktree's Pixi/source paths and common user runtime/cache paths, and denies
network access. Two canaries prove that the runtime and `python/setup.py` are
unreadable inside the same process before importing Mojj. The developer Pixi
environment is never renamed, patched or deleted by the runner.

### December 23 configured runtime

On macOS 27.2.1 arm64, `--preload-runtime` also tested the installed package's
`MOJJ_RUNTIME_DIR` option in a new process. Only this setting was added to the
isolated environment. The probe made no explicit preload calls. All eight
answers matched the control and the loaded image paths matched the three
private copies. An empty setting, a relative path, a missing final dependency
and a different final file each produced an import error with none of the
three images loaded. Neither the wheel nor the moved package changed.

The original isolated test still returns 1 when the build environment is
hidden and no directory is configured. Check `configured_exit` and run
`audit.py` on the same output directory to verify the explicit option.
The wheel carries hashes, with no external runtime binaries. This test
covers a fresh process with a separately supplied matching runtime.

### December 17 result

On macOS 27.2.1 arm64 with external Python 3.14.7, Mojo 1.1.0 and clean
build inputs at `d16f8e5`, both commands returned `1`. Each control passed
eight calls. Each isolated import failed at `libKGENCompilerRTShared.dylib`.
With both read-denial checks still in force, loading private copies of
`libMSupportGlobals`, `libAsyncRTRuntimeGlobals` and `libKGENCompilerRTShared`
let all eight calls match the control. This establishes sufficiency for these
calls on this host. Library minimality, redistribution rights and standalone
wheel support remain open.

The following audit passed for both disposable captures. It compares the
recorded checks, runtime hashes, loaded paths, API results and wheel contents.

```sh
python3 -I -B tests/trials/wheel-relocation/audit.py \
  tests/trials/wheel-relocation/.work/macos-default \
  tests/trials/wheel-relocation/.work/macos-preload
```

## Local Linux reproduction

This run used the already configured **local** `moxi-linux-x86` Lima/QEMU guest.
It has no host filesystem mounts. No CI, remote machine, image pull or dispatch
was used. The task-owned source export was
`/tmp/mojj-wheel-relocation-44504c16`; the guest's pre-existing projects were not
modified. Linux was tested as x86-64 under emulation, separately from macOS.

To prepare the same build inputs, create an archive from the revision recorded
in [source-manifest.json](results/source-manifest.json), then add these trial
files (which are outside that historical revision):

```sh
mkdir -p tests/trials/wheel-relocation/.work
git archive --format=tar --output=tests/trials/wheel-relocation/.work/linux-source.tar \
  dfaf78e39e630286d4fe8e34b72ef220a701598c \
  src python pixi.toml pixi.lock THIRD_PARTY_NOTICES.txt
tar -rf tests/trials/wheel-relocation/.work/linux-source.tar \
  tests/trials/wheel-relocation/linux.py \
  tests/trials/wheel-relocation/linux-isolate.sh \
  tests/trials/wheel-relocation/probe.py \
  tests/trials/wheel-relocation/results/source-manifest.json
```

Extract into a new task-owned guest directory. The runner verifies every build
input against the supplied manifest before building. Install the toolchain with
`pixi install --frozen --offline` there. The guest lacked cached setuptools;
[the first build failure](results/linux-offline-miss.log) is retained. The
completed attempt supplied locally cached, pure-Python build dependencies from
the host, without downloading anything:

```sh
uv pip install --offline --no-compile-bytecode --python /opt/homebrew/bin/python3 \
  --target tests/trials/wheel-relocation/.work/build-dependencies 'setuptools>=77' wheel
```

Copy that directory to the same relative location in the guest export. The
runner checks the dependencies' `py3-none-any` tags, records every file hash and
uses `--no-build-isolation` with `PYTHONPATH` **only for building**. Evaluation
gets none of those paths or dependencies. Run from the guest export using the
system interpreter, outside Pixi:

```sh
/usr/bin/python3 tests/trials/wheel-relocation/linux.py \
  --source-manifest tests/trials/wheel-relocation/results/source-manifest.json \
  --build-dependencies tests/trials/wheel-relocation/.work/build-dependencies \
  --output-dir tests/trials/wheel-relocation/results/linux
```

Linux isolation needs already available noninteractive sudo for a fresh mount
and network namespace. The helper hides only the task export's `.pixi`, `src`
and `python` directories and the guest home, using read-only empty bind mounts.
The namespace is private and disappears at process exit; the probe runs with the
original unprivileged UID/GID. Two canaries verify physical absence of the build
runtime and `python/setup.py` before import. `readelf`, `ldd` and `/proc/self/maps`
provide declared, resolved and actually loaded dependency evidence. Do not run
`linux-isolate.sh` directly: `linux.py` creates its required private namespace.

## Retained outputs and checks

See [verification.md](verification.md) and the concise
[result manifest](results/manifest.json) for measured outcomes and exact blockers.
Per-platform manifests retain build inputs, tool identity, wheel member hashes,
recorded installed hashes, runtime hashes, commands and exit codes. Paths in
reports use `$CHECKOUT`, `$WORK`, `$OUTPUT` and `$HOME`; these are redacted evidence
labels, not directly runnable command arguments. Raw saved dependency inventories
include load commands and runtime dependency closure, rather than only wheel
filenames.

Linux's control also loaded Pixi's GNU C++ and GCC runtimes. The supplemental
`linux/cxx-dependencies.json` records their hashes, owning package metadata and
the output of `readelf -d`, `readelf --version-info` and `ldd` on
`.pixi/envs/default/lib/libstdc++.so.6` and `libgcc_s.so.1` in the task export.

Each run saves its wheel beside the manifest for local inspection.
Git excludes `*.whl`, so a fresh checkout lacks those archives. Scratch exports/installations/dependency
staging are disposable. These archives contain the existing Mojj payload, not
bundled Modular runtime libraries.

The historical reports under `results/` pin the driver and probe hashes at
`d354d4e`. To audit them, use that revision and the original local archives.

```sh
python3 -I -B tests/trials/wheel-relocation/audit.py \
  tests/trials/wheel-relocation/results/macos \
  tests/trials/wheel-relocation/results/linux
```

The audit checks the **known failure**, including eight successful control calls
and missing-runtime failures with isolation canaries. It must change if a future
builder fixes relocation. It rechecks retained wheel bytes and recorded hash
maps; it cannot reinspect removed installations. It compares source-input hashes
across runs without claiming equivalent platform behavior.

## Loading libraries beside the bridge on macOS

Add `--adjacent-runtime` to the preload command above, using a fresh output
directory. This runs two more isolated Python processes with preloading off.
Both use copies of the same three libraries beside the installed Mojo bridge.
The second run replaces the disposable bridge’s Pixi run path with
`@loader_path` and signs that copy ad hoc. The driver restores the bridge,
removes the three files and verifies the installation against its original
hashes. Run `python3 -I -B tests/trials/wheel-relocation/audit.py OUTPUT_DIR`
to check the reports, canaries, image paths and results. The runner retains
exit code 1 for the original wheel’s missing runtime.

On December 21, the macOS arm64 run on `03d924c` with Mojo 1.1.0 and external
CPython 3.14.7 failed before the first call with the adjacent files alone.
The prepared extension already had a loader-relative run path, but the first
library opened by Python was `libmojj_python.dylib`. Its only run path pointed
to the build environment. After changing that path, all eight calls matched
the control and dyld reported all three images beside the bridge. The
original wheel and all three runtime binaries stayed unchanged.

This establishes a local loading strategy on one host. The tested wheel
carried a macOS 27.0 tag while the bridge declared a 27.2 minimum. The test
does not establish compatibility on earlier systems, distribution signing,
or permission to ship the runtime. No runtime files are included here.

## Deployment target check

On an arm64 Mac with a default Mojo target newer than 11.0, run
`pixi run python3 tests/trials/wheel-relocation/deployment.py`. This builds
two temporary copies. The host wheel must report the same minimum for the
bridge, prepared extension and Python import check. The second build sets
only `MACOSX_DEPLOYMENT_TARGET=11.0` and must fail with a newer-object
diagnostic. Other build failures do not count.

On December 23, with Mojo 1.1.0 on macOS 27.2.1, the old builder emitted
a wheel reporting 11.0 throughout despite a warning about a 27.2 object.
The updated builder rejected that link. Both host images declared 27.2.

Add `--aligned` to build a third wheel in a temporary copy. The probe
sets the Mojo triple to `arm64-apple-macosx11.0`, targets `apple-m1` and
sets the linker deployment target to 11.0. It requires local CPython
3.11 through 3.15 interpreters discoverable by uv, plus NumPy 2.5.5 and
SciPy 1.18.0 for the 3.13 run. It uses the separately installed Mojo
runtime through `MOJJ_RUNTIME_DIR`. The normal build keeps the host target.

On the same M4 Mac the filename and wheel metadata agreed on
`cp311-abi3-macosx_11_0_arm64`. Both images declared 11.0. Both these and
the host images were arm64 and passed `codesign --verify --strict`. With
the same experimental wheel built from the Python sources at `de190ce`,
36 tests ran successfully without optional dependencies on each interpreter
(135 skipped per run). All 171 passed with NumPy and SciPy on 3.13.
Compatibility on macOS 11 and Apple M1, distribution signing and
installation without a separate runtime remain unverified.

## Which binaries and terms did the probes use?

The [December 23 report](results/runtime-provenance.json) matches the three
libraries on each platform to the actual payload bytes in the two locked
Mojo 1.1.0 compiler packages. The empty list of license files in the earlier
macOS manifest described files installed into the prefix. The archives also
contain package metadata under `info/licenses/`. Both ship identical copies
of the [MAX Community License](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/Licenses/LICENSE)
and [third-party notices](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/Licenses/Third-Party-Notices)
from the release tag, verified by SHA-256. Both package indexes use
`LicenseRef-Modular-Proprietary`.

The [source tree license](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/LICENSE)
and [Mojo announcement](https://www.modular.com/blog/mojo-open-source) describe
Apache 2.0 with LLVM exceptions. The tagged build files name the
[compiler](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/Mojo/BUILD.bazel#L978),
[async](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/AsyncRT/BUILD.bazel#L114)
and [support](https://github.com/modular/modular/blob/c6fa49f712fe15c99d0461ad2baaf2a15cbc58ce/Support/BUILD.bazel#L1140)
outputs. Matching output names alone cannot establish the terms for those
prebuilt bytes. Sections 1.2 and 1.4 of the packaged license distinguish
redistributable components and separately licensed components. Before shipping,
identify which grant covers each binary and which notices and distribution
conditions apply to this library. The probe makes no licensing determination.

All three Mac runtime images declare macOS 11.0. Each passed strict signature
verification with an ad hoc signature. This leaves the newer bridge as the
limiting image in the tested build. Distribution signing, notarization and
execution on an earlier Mac remain untested.

To repeat on a Mac with Python 3.14+ and zstd support, download into a fresh
scratch directory. The script checks each archive hash against `pixi.lock`
before reading its contents and compares the library hashes against the
retained relocation manifests. It writes only metadata to standard output.
Other hosts skip the Mach-O and signature checks.

```sh
trial=tests/trials/wheel-relocation
archives=$(mktemp -d)
for target in osx-arm64 linux-64; do
  curl -fsSL "https://conda.modular.com/max/$target/mojo-compiler-1.1.0-release.conda" \
    -o "$archives/$target.conda"
done
python3 -I -B "$trial/runtime_provenance.py" "$archives" > "$archives/report.json"
diff -u "$trial/results/runtime-provenance.json" "$archives/report.json"
```
