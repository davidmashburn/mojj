"""Build only: compile the package's private Mojo library in the pinned Pixi env."""
from pathlib import Path
import subprocess
import sys
import tomllib

from setuptools import Distribution, setup
from setuptools.command.build_py import build_py
from wheel.bdist_wheel import bdist_wheel


ROOT = Path(__file__).resolve().parent.parent


class BuildPy(build_py):
    def run(self):
        super().run()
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


class PlatformDistribution(Distribution):
    def has_ext_modules(self):
        return True


class PlatformWheel(bdist_wheel):
    def get_tag(self):
        _, _, platform = super().get_tag()
        return "py3", "none", platform


setup(cmdclass={"build_py": BuildPy, "bdist_wheel": PlatformWheel},
      distclass=PlatformDistribution)
