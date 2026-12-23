"""Run the shape pilot and require specific diagnostics for invalid declarations."""

from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
INCLUDES = ["-I", HERE.parents[2] / "src"]


def main():
    for options in ([], ["--fp-mode", "contract=off"]):
        subprocess.run(["mojo", "run", *options, *INCLUDES, HERE / "check.mojo"], check=True)
    with TemporaryDirectory(prefix="mojj-shape-") as work:
        for source, diagnostic in (
            ("reject.mojo", "square mean requires a vector"),
            ("reject_dtype.mojo", "square mean requires Float64 elements"),
            ("reject_extent.mojo", "invalid static extent"),
        ):
            result = subprocess.run(
                ["mojo", "build", *INCLUDES, HERE / source, "-o", Path(work) / "reject"],
                text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            )
            if result.returncode != 1 or diagnostic not in result.stdout:
                raise RuntimeError(f"Unexpected compilation result for {source}\n{result.stdout}")
            print(source, "rejected as expected")


if __name__ == "__main__":
    main()
