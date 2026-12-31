"""Inspect quoted Poem verbs and optionally integrate supported polynomials."""
import argparse
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "notation"))
import trial


def build(work, mojj, moxi, trial_double):
    for path in (HERE / "select_member.mojo", HERE.parent / "family-demo/demo.mojo",
                 HERE.parent / "native-families/deferred.mojo"):
        shutil.copy(path, work)
    kinds = trial.stage(work, mojj, moxi)
    if trial_double:
        subprocess.run(["patch", "-s", "-F", "0", "-p1", "-i", HERE.parent / "double/extract.patch"],
                       cwd=work, check=True)
        print("trial       monadic double enabled in the temporary archive")
    if moxi is None:
        print("ASCII only  Moxi validation skipped")
    trial.compile_probe(work, mojj, "select_member.mojo")
    return kinds


def exact(text):
    if not re.fullmatch(r"-?[0-9]+(?:/[0-9]+)?", text):
        raise ValueError("expected an integer or fraction such as -3/2")
    top, _, bottom = text.partition("/")
    n, d = int(top), int(bottom or "1")
    if not (-(2**63) <= n < 2**63 and 0 < d < 2**63):
        raise ValueError("expected signed 64-bit integers with a positive denominator")
    return str(n), str(d)


def display(probe, tree, validate):
    try:
        views = [trial.render(tree, mode) for mode in (True, False)]
    except KeyError as error:
        raise ValueError(f"unsupported display operator or selector {error}") from None
    if validate:
        for view in views:
            check = subprocess.run([probe, "moxi:" + view.moxi], capture_output=True, text=True)
            if check.returncode or check.stdout != "ok\n":
                raise ValueError("Moxi round trip failed")
    print("authored   ", views[0].ascii)
    print("generated  ", views[1].ascii)


def inspect(probe, kinds, source, selection, validate):
    if not source.isprintable() or source.startswith("moxi:"):
        raise ValueError("expected one printable phrase without the reserved moxi: prefix")
    tree, = trial.read(probe, kinds, [source])
    if tree.error:
        raise ValueError(tree.error)
    failed = False
    try:
        display(probe, tree, validate)
    except (ValueError, OverflowError) as error:
        sys.stdout.flush()
        print(f"display unavailable: {error}", file=sys.stderr)
        failed = True
    if selection:
        for line in subprocess.check_output([probe, source, *selection], text=True).splitlines():
            if line.startswith("error "):
                raise ValueError(line[6:])
            print(line)
    return failed


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("mojj", type=Path)
    parser.add_argument("phrases", nargs="+", metavar="ARG", help="[MOXI] PHRASE [PHRASE ...]")
    parser.add_argument("--ascii-only", action="store_true", help="omit the Moxi path and validation")
    parser.add_argument("--trial-double", action="store_true", help="patch monadic double in scratch")
    parser.add_argument("--integrate", type=int, choices=(1, 2, 3))
    parser.add_argument("--through", help="quoted point and initial values, e.g. '6 42 19'")
    parser.add_argument("--at", help="evaluate the selected member here")
    args = parser.parse_intermixed_args()
    moxi = None if args.ascii_only else Path(args.phrases.pop(0))
    if not args.phrases:
        parser.error("supply a phrase after MOXI or use --ascii-only without MOXI")
    selection = [str(args.integrate)] if args.integrate else []
    if args.at is not None and args.through is None:
        parser.error("--at requires --through")
    if args.through is not None:
        data = args.through.split()
        if not args.integrate or len(data) != 1 + args.integrate:
            parser.error("--through needs --integrate N, a point and N initial values")
        if args.at is not None:
            data.append(args.at)
        try:
            for value in data:
                selection.extend(exact(value))
        except ValueError as error:
            parser.error(str(error))
    failed = False
    with tempfile.TemporaryDirectory() as folder:
        work = Path(folder)
        kinds = build(work, args.mojj, moxi, args.trial_double)
        for phrase in args.phrases:
            print("phrase     ", repr(phrase))
            try:
                failed |= inspect(work / "probe", kinds, phrase, selection, not args.ascii_only)
            except (ValueError, OverflowError) as error:
                failed = True
                sys.stdout.flush()
                print(f"error: {error}", file=sys.stderr)
    return int(failed)


if __name__ == "__main__":
    if not __debug__:
        sys.exit("enable Python assertions for the notation probe")
    sys.exit(main())
