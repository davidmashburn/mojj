# Installed-wheel relocation evidence, 2026-12-12

**P1 reproduced; standalone packaging remains unresolved.** The existing wheel
works after moving its installation while the build's Pixi runtime is readable.
It fails to import when that runtime is inaccessible. No builder or core source
changed. This confirms the limitation already documented in
[python/README.md](../../../python/README.md), rather than a
regression against a promised standalone release.

Both builds used Mojo **1.1.0 (8189361e)** and the same 100 tracked build-input
files at `dfaf78e39e630286d4fe8e34b72ef220a701598c`, with no dirty build inputs.
[Source hashes](results/source-manifest.json), per-platform manifests, actual
wheel archives and dependency inventories are retained. Both wheels report
setuptools 84.2.1 as their generator. Linux also records wheel 0.48.0, packaging
26.4 and the hashes of its offline build-dependency staging; macOS's complete
isolated build-dependency versions were not recorded.

| Actual local environment | External test Python | Relocated control, runtime readable | Isolated relocated installation |
| --- | --- | --- | --- |
| macOS 27.2.1, arm64 | Homebrew CPython 3.14.7 | Import and all 8 calls passed | Import failed: `@rpath/libKGENCompilerRTShared.dylib`; sandbox denied Pixi reads |
| Ubuntu 24.04.4, x86-64 under local Lima/QEMU emulation; glibc 2.39 | Distro `/usr/bin/python3`, CPython 3.12.3 | Import and all 8 calls passed | Import failed: `libKGENCompilerRTShared.so` absent in private mount namespace |

Each platform built and installed its own 10-member wheel, verified `RECORD`,
moved the installation, and compared all 9 payload members other than the
installer's rewritten `RECORD` against installed bytes. All 15 installed-file hashes
were unchanged after the probes. The original install directory was gone.
The probes used `-I -S -B`, initially found neither Mojj nor NumPy, and inserted
only the relocated installation. Only `PATH`, `HOME`, `TMPDIR` and `LANG` were
supplied; Python/OS locale additions are recorded. No developer or loader
environment override was present.

The eight calls cover scalar square, vector square, mean, prepared sum of
square on a list and a Float64 buffer, an empty input, a prepared vector result
and a scalar derivative. In particular, `jj.prepare("sum of square")([3, 4])`
returned `25.0`, and its `array('d', [5, 12])` call returned `169.0`.
**No isolated API call ran:** both isolated imports failed first. Python audit
hooks reject process launches and socket connections during the probe; the
isolated runs also deny network access at the OS level.

macOS denied reads of the checkout's Pixi/source paths and common user runtime
and cache paths. Its disposable source export had already been removed.
Linux used a fresh private mount/network namespace, empty read-only bind mounts
over the task export's Pixi/source directories and guest home, then dropped to
the original unprivileged UID/GID. Two canaries inside each isolated probe
confirmed the runtime file and `python/setup.py` were unreadable (macOS) or
absent (Linux). The guest has no host filesystem mounts. These are targeted
local isolation experiments, not installations on new physical machines.

The actual dependency evidence explains the failure:

- **macOS:** [load commands](results/macos/wheel-dependencies.txt) show
  `_prepared.abi3.so` loading the adjacent Mojj library via `@rpath`, with
  `@loader_path` available. Both binaries also contain the absolute build-Pixi
  RPATH. The Mojj library needs `libKGENCompilerRTShared.dylib`, which needs
  `libMSupportGlobals.dylib` and `libAsyncRTRuntimeGlobals.dylib` plus system
  libraries/frameworks. [The control](results/macos/control.json) actually
  loaded all three from Pixi; [the isolated report](results/macos/isolated.json)
  records the sandbox-blocked loader attempts. The wheel is tagged
  `macosx_27_0_arm64`, but the native library's `LC_BUILD_VERSION` minimum is
  **27.2**; the extension's minimum is 11.0. Earlier macOS deployment is untested.
- **Linux:** [ELF dynamic/version sections and ldd](results/linux/wheel-dependencies.txt)
  show the extension's absolute Pixi RPATH plus `$ORIGIN`, and the Mojo
  library's absolute Pixi RUNPATH. The latter needs `libKGENCompilerRTShared.so`.
  [Its closure](results/linux/runtime-dependencies.txt) includes the other two
  Modular libraries, `libstdc++.so.6`, `libgcc_s.so.1` and system libraries.
  [The control's actual mappings](results/linux/control.json) include all five
  non-system libraries from Pixi. [Supplemental C++ evidence](results/linux/cxx-dependencies.json)
  retains their resolved names, hashes, package ownership and dependency/version
  inventories. The native library requires **GLIBC_2.38**; the Modular runtime
  closure requires up to **GLIBCXX_3.4.30**. The archive has a generic
  `linux_x86_64` tag, with no established manylinux baseline.

A standalone builder fix is not safely settled by changing one RPATH or copying
one library. It requires the complete runtime closure, package-relative loader
paths, and a deployment policy consistent with the actual binaries. Both local
`mojo-compiler` package records say `LicenseRef-Modular-Proprietary` and list no
license/notice files; redistribution permission and required notices have
**not been established** by this local inspection. The observed GNU runtime
packages say `GPL-3.0-only WITH GCC-exception-3.1`; their distribution obligations
also need review if bundled. These are unresolved checks, not a conclusion that
redistribution is forbidden. The existing documentation explicitly requires
these checks before bundling, so the builder remains unchanged.

Linux's first offline build stopped because setuptools was absent from its uv
cache; [that setup failure](results/linux-offline-miss.log) is separate from
the completed wheel run. The retry used already cached, `py3-none-any` host
build dependencies copied to the task export; none were supplied to evaluation.
Builds ran sequentially.

[The evidence audit](results/audit.txt) checks retained wheel bytes, recorded
installed hashes, script hashes, eight control results, isolation canaries and
the missing-runtime failures. Its PASS means the **negative evidence
reconciles**, not that relocation works. [The concise manifest](results/manifest.json)
indexes outputs, checks, limitations and cleanup. Wheel archives are retained
locally beside their manifests and ignored by Git. Disposable installations,
source/dependency staging and task-created environments were removed; the
pre-existing guest was restored to stopped. Shared caches and unrelated
projects/runtimes were preserved.

Confidence is **high for these exact two failures**. A rerun of the retained
wheel bytes that successfully imports and executes calls with the specified
runtime paths inaccessible and no forbidden loaded image would change that
conclusion. The two platform experiments do not establish platform equivalence.
Other Python minors, older OS/glibc versions, physical x86 Linux, arm64 Linux,
threading, performance and distribution on clean machines were not tested.
`pixi run test`, `pixi run demo`, `pixi run package-smoke` and the broad installed
API suite were skipped because this task changes only trial/evidence files.
