"""Run the reduction trial with and without an isolated two-file overlay."""
from pathlib import Path
import shutil
import subprocess
import tempfile


HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[2]


def main():
    with tempfile.TemporaryDirectory() as tmp:
        work = Path(tmp)
        shutil.copytree(ROOT / "src", work / "src")
        shutil.copyfile(HERE / "trial.mojo", work / "trial.mojo")
        command = ["mojo", "run", "-I", "src"]
        subprocess.run([*command, "trial.mojo", "baseline"], cwd=work, check=True)
        subprocess.run(["patch", "--batch", "--fuzz=0", "-p1", "-i", HERE / "runtime.patch"],
                       cwd=work, check=True)
        for flags in ([], ["--fp-mode", "contract=off"]):
            subprocess.run([*command, *flags, "trial.mojo", "candidate"], cwd=work, check=True)


if __name__ == "__main__":
    main()
