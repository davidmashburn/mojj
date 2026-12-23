"""Build only: compile the package's private Mojo library in the pinned Pixi env."""
import hashlib
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tomllib

from setuptools import Extension, setup
from setuptools.command.build_py import build_py
from setuptools.command.build_ext import build_ext


ROOT = Path(__file__).resolve().parent.parent


# Dependency order matters when the build environment no longer exists.
MACOS_RUNTIME = (
    "libMSupportGlobals.dylib",
    "libAsyncRTRuntimeGlobals.dylib",
    "libKGENCompilerRTShared.dylib",
)


def macos_minimum(binary):
    """Read the linked image's minimum, which can exceed the compiler target."""
    commands = subprocess.check_output(["otool", "-l", str(binary)], text=True)
    versions = re.findall(
        r"^\s*cmd LC_(?:BUILD_VERSION|VERSION_MIN_MACOSX)\n"
        r"\s*cmdsize \d+\n(?:\s*platform \S+\n)?"
        r"\s*(?:minos|version) (\d+(?:\.\d+){0,2})\s*$",
        commands, re.MULTILINE,
    )
    if not versions:
        raise RuntimeError(f"Cannot determine the minimum macOS version for {binary}")
    return max(tuple(map(int, (version.split(".") + ["0", "0"])[:3])) for version in versions)


class BuildPy(build_py):
    def run(self):
        super().run()
        (Path(self.build_lib) / "mojj" / "THIRD_PARTY_NOTICES.txt").write_bytes(
            (ROOT / "THIRD_PARTY_NOTICES.txt").read_bytes()
        )
        if not (ROOT / "src" / "mojj").is_dir():
            raise RuntimeError("Build Mojj's Python package from the complete source checkout")
        with (ROOT / "pixi.toml").open("rb") as manifest:
            pinned = tomllib.load(manifest)["dependencies"]["mojo"].removeprefix("==")
        actual = subprocess.check_output(["mojo", "--version"], text=True).split()
        if len(actual) < 2 or actual[:2] != ["Mojo", pinned]:
            raise RuntimeError(f"Build with Mojo {pinned} from the pinned Pixi environment")
        if sys.platform == "darwin":
            filename = "libmojj_python.dylib"
            # A lower deployment target can relabel the final image even when
            # Mojo produced newer objects. Do not lose the linker's diagnostic.
            linker = [
                "-Xlinker", "-fatal_warnings",
                "-Xlinker", "-install_name", "-Xlinker", f"@rpath/{filename}",
            ]
        elif sys.platform.startswith("linux"):
            filename = "libmojj_python.so"
            linker = []
        else:
            raise RuntimeError(f"Unsupported local binding platform: {sys.platform}")
        destination = Path(self.build_lib) / "mojj" / filename
        subprocess.run([
            "mojo", "build", "--emit", "shared-lib", "--fp-mode", "contract=off",
            "-I", str(ROOT / "src"), str(ROOT / "python" / "native.mojo"),
            "-o", str(destination), *linker,
        ], check=True)


class BuildExt(build_ext):
    def get_ext_filename(self, fullname):
        # CPython 3.11–3.14 also recognize this stable-ABI suffix.
        return str(Path(*fullname.split(".")).with_suffix(".abi3.so"))

    def build_extensions(self):
        package = Path(self.build_lib) / "mojj"
        if sys.platform == "darwin":
            bridge = package / "libmojj_python.dylib"
            version = ".".join(map(str, macos_minimum(bridge)))
            target = f"-mmacosx-version-min={version}"
        for extension in self.extensions:
            extension.library_dirs.append(str(package))
            if sys.platform == "darwin":
                extension.extra_compile_args.append(target)
                extension.extra_link_args.append(target)
        super().build_extensions()
        if sys.platform == "darwin":
            images = [bridge]
            images.extend(Path(self.get_ext_fullpath(ext.name)) for ext in self.extensions)
            minimum = max(map(macos_minimum, images))
            runtime = Path(shutil.which("mojo")).resolve().parent.parent / "lib"
            fingerprints = {}
            for name in MACOS_RUNTIME:
                with (runtime / name).open("rb") as image:
                    fingerprints[name] = hashlib.file_digest(image, "sha256").hexdigest()
            (package / "_deployment.py").write_text(
                f"MINIMUM_MACOS = {minimum!r}\nRUNTIME_SHA256 = {fingerprints!r}\n"
            )


setup(
    cmdclass={"build_py": BuildPy, "build_ext": BuildExt},
    ext_modules=[Extension(
        "mojj._prepared", ["prepared.c"], libraries=["mojj_python"],
        define_macros=[("Py_LIMITED_API", "0x030B0000")], py_limited_api=True,
        extra_link_args=["-Wl,-rpath,@loader_path" if sys.platform == "darwin" else "-Wl,-rpath,$ORIGIN"],
    )],
    options={"bdist_wheel": {"py_limited_api": "cp311"}},
)
