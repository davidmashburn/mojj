"""Run the archived prompt in an isolated checkout with the installed Mojo SDK."""
from pathlib import Path
import argparse
import subprocess
import tempfile

REVISION = "a65aa6b5fe979ab2aa5125bcf31bcc4ce32ee49e"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    args = parser.parse_args()
    with tempfile.TemporaryDirectory() as folder, tempfile.TemporaryFile() as archive:
        work = Path(folder)
        subprocess.run(["git", "archive", REVISION, "src/mojj", "bin", "pixi.toml", "pixi.lock"],
                       cwd=args.mojj, stdout=archive, check=True)
        archive.seek(0)
        subprocess.run(["tar", "-xf", "-"], stdin=archive, cwd=work, check=True)
        # The archived CLI nests 'pixi run mojo' for both REPL and parser builds.
        # Use the already activated environment inside the temporary checkout.
        launcher = work / "pixi"
        launcher.write_text("""#!/bin/sh
case "$1 $2 $3" in
    "run mojo repl"|"run mojo build") shift; exec "$@" ;;
    *) exit 64 ;;
esac
""")
        launcher.chmod(0o700)
        subprocess.run(["pixi", "run", "--no-install", "--frozen", "python3", "-B",
                        Path(__file__).resolve().with_name("exercise.py"), work],
                       cwd=args.mojj, check=True)


if __name__ == "__main__":
    main()
