"""Audit sentence/leaf parity; optionally run focused actual CLI checks."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from contextlib import contextmanager
from enum import Enum
from itertools import product
from math import perm, prod
import os
from pathlib import Path
import re
import signal
import subprocess
import tempfile


STEM = Path(__file__).with_suffix("")
ROOT = STEM.parents[3]
LEAVES = {
    "shape": "monad", "iota": "monad", "gather": "dyad",
    "plus": "dyad", "equal": "dyad", "less_equal": "dyad",
    "times": "dyad", "minus": "dyad", "copy": "dyad",
    "append": "dyad", "transpose": "dyad", "insert": "modifier",
    "table": "modifier", "0": "Bool literal", "1": "Bool literal",
}


class Gate(Enum):
    SOURCE = "normalSources"
    DESTINATION = "normalDestinations"
    DISTINCT_LENGTH = "checkedAxes"


# source, signed sources, signed destinations, first displayed gate, accepts.
# Only fixtures and independently expected outcomes, never a candidate order.
CLI_CONTROLS = [
    ("2 3 2 2 reshape iota 24", "_4 1", "2 _1", Gate.DISTINCT_LENGTH, True),
    ("0.5", "iota 0", "iota 0", Gate.DISTINCT_LENGTH, True),
    ("2 0 3 reshape 0.5", "iota 0", "iota 0", Gate.DISTINCT_LENGTH, True),
    ("2 0 3 reshape 0.5", "2 0 1", "1 2 0", Gate.DISTINCT_LENGTH, True),
    ("2 3 reshape iota 6", "0 0", "0 1", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "0 1", "0 0", Gate.DISTINCT_LENGTH, False),
    ("2 0 reshape 0.5", "0 0", "0 0", Gate.DISTINCT_LENGTH, False),
    ("2 0 3 reshape 0.5", "_3 0", "0 1", Gate.DISTINCT_LENGTH, False),
    ("2 0 3 reshape 0.5", "0 1", "1 _2", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "1 1", "1 1", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "0 1 0", "0 1 0", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "iota 0", "0", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "0", "iota 0", Gate.DISTINCT_LENGTH, False),
    ("2 0 reshape 0.5", "0 1", "0", Gate.DISTINCT_LENGTH, False),
    ("2 3 reshape iota 6", "2", "0", Gate.SOURCE, False),
    ("2 3 reshape iota 6", "_3", "0", Gate.SOURCE, False),
    ("2 3 reshape iota 6", "0", "2", Gate.DESTINATION, False),
    ("2 0 reshape 0.5", "0", "_3", Gate.DESTINATION, False),
    ("2 3 reshape iota 6", "0 2", "0 1", Gate.SOURCE, False),
    ("2 0 reshape 0.5", "0 1", "0 2", Gate.DESTINATION, False),
    ("7", "0", "0", Gate.SOURCE, False),
    ("7", "iota 0", "0", Gate.DESTINATION, False),
]


# Additional CLI cases: source, source axes, destination axes, reference display.
CLI_FIXTURES = [
    ("2 3 2 2 reshape iota 24", "_4 1", "2 _1", "2 3 0 1 transpose source"),
    ("2 1 2 2 2 1 reshape 0.5 plus iota 16", "0 4", "2 0", "4 1 0 2 3 5 transpose source"),
    ("2 2 1 2 1 reshape (1 0 1 1 0 0 1 0 equal 1)", "3 0", "0 3", "3 1 2 0 4 transpose source"),
    ("2 1 2 2 reshape _0.0 1.5 _2.5 3.0 4.25 _5.5 6.75 _7.0", "2 0 3 1", "0 3 1 2", "2 3 1 0 transpose source"),
    ("2 3 2 2 reshape iota 24", "2 0", "2 0", "source"),
    ("2 0 3 4 reshape 0.5", "iota 0", "iota 0", "source"),
    ("1 equal 1", "iota 0", "iota 0", "source"),
    ("_0.0", "iota 0", "iota 0", "source"),
    ("2 0 3 1 reshape (1 equal 1)", "_1 0", "1 _1", "1 3 2 0 transpose source"),
    ("iota 5", "_1", "0", "source"),
]


def fixture_blocks() -> list[str]:
    example = STEM.with_suffix(".mojj").read_text().strip()
    _, body, _ = example.split("\n\n")
    blocks = [example]
    for source, sources, destinations, reference in CLI_FIXTURES:
        blocks.append(
            f"source is {source}\nsources is 0 plus ravel ({sources})\n"
            f"destinations is 0 plus ravel ({destinations})\n\n{body}\n\nderived\n{reference}"
        )
    return [block + "\n" for block in blocks]


def audit() -> list[tuple[str, str]]:
    blocks = fixture_blocks()
    bodies = []
    for block in blocks:
        body, fixtures, displays = [], [], []
        for line in filter(str.strip, block.splitlines()):
            if " is " in line:
                name, sentence = line.split(" is ", 1)
                if name in {"source", "sources", "destinations"}:
                    fixtures.append((name, sentence))
                else:
                    body.append((name, sentence))
            else:
                displays.append(line)
        assert [name for name, _ in fixtures] == ["source", "sources", "destinations"]
        assert len(displays) == 2 and displays[0] == "derived"
        bodies.append(body)
    assert len(bodies) == 11 and all(body == bodies[0] for body in bodies)
    replay = re.findall(r'env.assign\("(\w+)", evaluate\["([^"\n]+)"\]\(env\)\)',
                        STEM.with_suffix(".mojo").read_text())
    assert replay == bodies[0] and len(replay) == 13
    doc = re.search(r"```text\n(axisRange is .*?)\n```", STEM.with_suffix(".md").read_text(), re.S)
    assert doc and [tuple(line.split(" is ", 1)) for line in doc[1].splitlines()] == replay
    seen, used = {"source", "sources", "destinations"}, set()
    for name, sentence in replay:
        assert name not in seen
        tokens = set(re.findall(r"[A-Za-z_][A-Za-z_0-9]*|[0-9]+", sentence))
        leaves = tokens - seen
        assert leaves <= LEAVES.keys(), (name, leaves)
        used |= leaves
        seen.add(name)
    assert used == LEAVES.keys()
    assert len(CLI_CONTROLS) == len(set(CLI_CONTROLS)) == 22
    print(f"Exact parity: 11 CLI blocks, {len(replay)} staged sentences, native replay and note; {len(used)} billed meanings", flush=True)
    census()
    return replay


def census() -> None:
    # Independent combinatorial census; do not count loop iterations as new
    # shapes or multiply the case count by the number of reference comparisons.
    shapes = [dims for rank in range(4) for dims in product(range(3), repeat=rank)]
    shapes += [(2, 3, 2, 3), (2, 0, 3, 1), (1, 1, 1, 1)]
    cases = atoms = empty = simultaneous = several_unmoved = signed = 0
    for dims, all_signs in [(dims, False) for dims in shapes] + [((2, 3, 4), True)]:
        rank = len(dims)
        for length in range(rank + 1):
            signs = 4 ** length if all_signs else (3 if length else 1)
            count = 3 * perm(rank, length) ** 2 * signs
            cases += count
            atoms += count * prod(dims)
            empty += count * (prod(dims) == 0)
            simultaneous += count * (length >= 2)
            several_unmoved += count * (length >= 2 and rank - length >= 2)
            signed += 3 * perm(rank, length) ** 2 * (signs - 1)
    # Five witnesses, three dtypes, two pair-list orders; one signed witness.
    cases += 30
    simultaneous += 30
    several_unmoved += 30
    signed += 6
    atoms += 6 * (2 ** 4 + 2 * 2 ** 5 + 2 * 2 ** 6)
    assert (cases, atoms, empty, simultaneous, several_unmoved, signed) == (
        64692, 668757, 26106, 61482, 3918, 45699)
    assert len(shapes) == 43
    assert len(set(shapes + [(2, 3, 4), (2,) * 4, (2,) * 5, (2,) * 6])) == 47
    assert 3 * (len(shapes) + 1 + 5) == 147  # Fixture instances, not unique nouns.
    assert 3 * (10 + 2 * 12 + 3 * 2 * 28) == 606
    print("Independent census: 64692 forward cases, 668757 coordinate atoms, 606 invalid controls; 47 distinct valid shapes", flush=True)


@contextmanager
def compiler_environment(prefix: Path | None):
    """Optionally reuse an installed toolchain without creating checkout .pixi.

    Only compiler launch is adapted. bin/mojj, its parser/session path, working
    directory and imports remain this checkout's actual CLI and source.
    """
    env = os.environ.copy()
    env["PYTHONDONTWRITEBYTECODE"] = "1"
    if prefix is None:
        yield env
        return
    prefix = prefix.resolve()
    assert (prefix / "bin/mojo").is_file(), prefix
    env["MOJJ_MOVEAXIS_MOJO_PREFIX"] = str(prefix)
    env["MODULAR_HOME"] = str(prefix / "share/max")
    with tempfile.TemporaryDirectory(prefix="mojj-moveaxis-list-") as scratch:
        launcher = Path(scratch) / "pixi"
        launcher.write_text('#!/bin/sh\n[ "$1" = run ] && [ "$2" = mojo ] || exit 97\nshift 2\nexec "$MOJJ_MOVEAXIS_MOJO_PREFIX/bin/mojo" "$@"\n')
        launcher.chmod(0o700)
        env["PATH"] = os.pathsep.join([scratch, str(prefix / "bin"), env["PATH"]])
        version = subprocess.run([str(prefix / "bin/mojo"), "--version"], env=env,
                                 text=True, capture_output=True, check=True)
        assert "Mojo 1.1.0 " in version.stdout, version.stdout
        print(version.stdout.strip(), flush=True)
        yield env


def cli_run(command: list[str], env: dict[str, str], program: str | None = None):
    # Keep each actual CLI in a private process group for bounded cleanup.
    with subprocess.Popen(command, cwd=ROOT, env=env, text=True,
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, start_new_session=True) as proc:
        try:
            stdout, _ = proc.communicate(program, timeout=300)
        except subprocess.TimeoutExpired:
            os.killpg(proc.pid, signal.SIGKILL)
            stdout, _ = proc.communicate()
            raise AssertionError(f"CLI exceeded 300 seconds: {command!r}\n{stdout}")
        return proc.returncode, stdout


def cli_fixture(index: int, block: str, env: dict[str, str]) -> str:
    # One complete body per session avoids accumulating costly REPL templates.
    # Keep the existing runner's DERIVED_CHECK behavior, using the authored stages.
    with tempfile.TemporaryDirectory(prefix="mojj-moveaxis-list-fixture-") as scratch:
        path = Path(scratch) / "fixture.mojj"
        path.write_text(block)
        code, stdout = cli_run(
            ["python3", str(STEM.with_name("run_mojj.py")), str(path)], env)
        assert code == 0, (index, code, stdout)
        assert "derived check: 1 block(s), 2 compared result(s) match" in stdout, stdout
    return f"Actual CLI fixture {index + 1}: 2 matching displays"


def cli_controls(start: int, body: list[tuple[str, str]], env: dict[str, str]) -> str:
    # Bounded batches keep REPL compilation small. Stop each case at its gate:
    # the real CLI continues after failures, so no stale later bindings are read.
    batch = list(enumerate(CLI_CONTROLS))[start:start + 3]
    program = []
    for index, (source, src, dst, gate, _) in batch:
        program += [str(20000 + index), f"source is {source}",
                    f"sources is 0 plus ravel ({src})",
                    f"destinations is 0 plus ravel ({dst})"]
        for name, sentence in body:
            if name == gate.value:
                program.append(sentence)
                break
            program.append(f"{name} is {sentence}")
        else:
            raise AssertionError(gate)
    code, stdout = cli_run([str(ROOT / "bin/mojj"), "run", "-"], env,
                           "\n".join(program) + "\n")
    assert code == int(any(not case[4] for _, case in batch)), (code, stdout)
    regions = re.split(r"^200[0-9]{2}\n", stdout, flags=re.M)
    assert regions[0] == "" and len(regions) == len(batch) + 1, stdout
    for (_, case), region in zip(batch, regions[1:]):
        expected = "gather index out of range"
        if case[4]:
            expected = {CLI_CONTROLS[0]: "[0, 1, 2, 3]", CLI_CONTROLS[1]: "[]",
                        CLI_CONTROLS[2]: "[0, 1, 2]", CLI_CONTROLS[3]: "[0, 1, 2]"}[case]
        assert region.strip() == expected, (case, region)
    return f"Actual CLI controls {start + 1}..{start + len(batch)}: expected outcomes"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cli", action="store_true", help="also run the actual CLI fixture and validation controls")
    parser.add_argument("--mojo-prefix", type=Path, help="reuse an installed pinned Mojo environment for CLI launch")
    args = parser.parse_args()
    body = audit()
    if args.cli:
        with compiler_environment(args.mojo_prefix) as env:
            env["DERIVED_CHECK"] = "1"
            blocks = fixture_blocks()
            with ThreadPoolExecutor(max_workers=3) as pool:
                jobs = [pool.submit(cli_fixture, index, block, env)
                        for index, block in enumerate(blocks)]
                jobs += [pool.submit(cli_controls, start, body, env)
                         for start in range(0, len(CLI_CONTROLS), 3)]
                for job in as_completed(jobs):
                    print(job.result(), flush=True)
            print("Actual CLI: 11 fixtures, 22 matching displays; 22 controls, 4 accepted and 18 rejected", flush=True)


if __name__ == "__main__":
    main()
