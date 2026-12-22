"""Run the shape pilot and require the rank mismatch to fail during compilation."""

from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
INCLUDES = ["-I", HERE.parents[2] / "src"]


def main():
    for options in ([], ["--fp-mode", "contract=off"]):
        subprocess.run(["mojo", "run", *options, *INCLUDES, HERE / "check.mojo"], check=True)
    with TemporaryDirectory(prefix="mojj-shape-") as work:
        result = subprocess.run(
            ["mojo", "build", *INCLUDES, HERE / "reject.mojo", "-o", Path(work) / "reject"],
            text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        )
        if result.returncode != 1 or "square mean requires a vector" not in result.stdout:
            raise RuntimeError(f"Unexpected compilation result\n{result.stdout}")
        print("Invalid static rank rejected")


if __name__ == "__main__":
    main()
