# P1: installed-wheel relocation outside Pixi

This trial tests the existing builder's standalone-packaging gap. It does not
change the builder. The package already documents a local Pixi-runtime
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

The control leaves Pixi readable. The isolated probe hides the build/runtime and
source paths. A failure at import means **no isolated API call succeeded**; it is
not counted as a portable-wheel pass. A driver returning `1` with both JSON
reports present is the current expected negative result. Setup failures can also
return nonzero; inspect the reports and logs to distinguish them.

## macOS reproduction

From this worktree, with cached build dependencies and an existing non-Pixi
Python (substitute its absolute path):

```sh
pixi install --frozen --offline
pixi run --frozen python3 tests/trials/wheel-relocation/macos.py \
  --python /opt/homebrew/bin/python3 \
  --output-dir tests/trials/wheel-relocation/results/macos-new
```

The output directory must not exist. The runner exports tracked build inputs
from the current working copy and records each file's hash, Git revision and
dirty status. It builds from that disposable export with the pinned toolchain,
then removes the export before evaluation. `sandbox-exec` denies reads of this
worktree's Pixi/source paths and common user runtime/cache paths, and denies
network access. Two canaries prove that the runtime and `python/setup.py` are
unreadable inside the same process before importing Mojj. The developer Pixi
environment is never renamed, patched or deleted by the runner.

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

The actual wheel archives remain beside their manifests for local inspection;
`.gitignore` excludes `*.whl` from Git. Scratch exports/installations/dependency
staging are disposable. These archives contain the existing Mojj payload, not
bundled Modular runtime libraries.

After both recorded runs, audit the retained archives and recorded assertions:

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
