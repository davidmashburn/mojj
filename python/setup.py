"""Build only: compile the package's private Mojo library in the pinned Pixi env."""
from pathlib import Path
import subprocess
import sys
import tomllib

from setuptools import Extension, setup
from setuptools.command.build_py import build_py
from setuptools.command.build_ext import build_ext


ROOT = Path(__file__).resolve().parent.parent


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
            linker = ["-Xlinker", "-install_name", "-Xlinker", f"@rpath/{filename}"]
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
        for extension in self.extensions:
            extension.library_dirs.append(str(Path(self.build_lib) / "mojj"))
        super().build_extensions()


setup(
    cmdclass={"build_py": BuildPy, "build_ext": BuildExt},
    ext_modules=[Extension(
        "mojj._prepared", ["prepared.c"], libraries=["mojj_python"],
        define_macros=[("Py_LIMITED_API", "0x030B0000")], py_limited_api=True,
        extra_link_args=["-Wl,-rpath,@loader_path" if sys.platform == "darwin" else "-Wl,-rpath,$ORIGIN"],
    )],
    options={"bdist_wheel": {"py_limited_api": "cp311"}},
)
