"""Probe the active Mojo compiler. No project imports or package build required."""
from pathlib import Path
from subprocess import run
from tempfile import TemporaryDirectory


HERE = Path(__file__).resolve().parent
OMITTED = "omitted"
ASYNC = "async_decl"
OVERLAP = "overlap"
MISSING_CASE = "warning: 'match' is not exhaustive; missing case for 'empty'"
OUTPUTS = {
    "enum_match": "-1 1\n",
    "payload": "3 -7\nempty\n",
    OMITTED: "continued\n",
    "disjoint": "4 6\n",
}
DECLARATIONS = {"enum_match", "payload", OMITTED, ASYNC}


def expected_errors(name, diagnostics):
    """Accept only the recorded source error and its parser follow-up."""
    source = name + ".mojo"
    errors = []
    for line in diagnostics.splitlines():
        if "error:" not in line:
            continue
        if line.endswith("mojo: error: failed to parse the provided Mojo source module"):
            continue
        errors.append(line.removeprefix(str(HERE) + "/"))
    if name == OVERLAP:
        return len(errors) == 1 and errors[0].startswith(
            f"{source}:8:11: error: aliasing values passed mutably"
        )
    if name not in DECLARATIONS or not errors:
        return False
    return errors[0].startswith(
        f"{source}:1:1: error: expressions must not appear at file scope"
    ) and all(
        line.startswith(f"{source}:1:") and
        line.endswith(": error: statements must start at the beginning of a line")
        for line in errors[1:]
    )


def probe(name, work):
    source = name + ".mojo"
    binary = work / name
    build = run(
        ["mojo", "build", source, "-o", binary],
        cwd=HERE, capture_output=True, text=True,
    )
    print(name, "build", build.returncode)
    diagnostics = build.stdout + build.stderr
    for line in diagnostics.splitlines():
        if source + ":" in line:
            print(" ", line[line.index(source):])

    if build.returncode:
        if build.returncode == 1 and expected_errors(name, diagnostics):
            print("  expected rejection" if name == OVERLAP else "  unsupported declaration")
            return True
        print(diagnostics)
        return False
    if name == OVERLAP:
        print("  expected an aliasing error")
        return False
    if name == ASYNC:
        print("  declaration accepted, no task run")
        return True
    if name == OMITTED and MISSING_CASE not in diagnostics:
        print("  missing exhaustiveness warning")
        return False

    result = run([binary], capture_output=True, text=True)
    print("  run", result.returncode, repr(result.stdout))
    if result.stderr:
        print(result.stderr)
    return result.returncode == 0 and result.stdout == OUTPUTS[name]


if __name__ == "__main__":
    run(["mojo", "--version"], check=True)
    run(
        ["mojo", "build", "--print-effective-target", "payload.mojo"],
        cwd=HERE, check=True,
    )
    print("mojo build <source> -o <temporary executable>")
    with TemporaryDirectory() as directory:
        names = [*OUTPUTS, ASYNC, OVERLAP]
        failed = [name for name in names if not probe(name, Path(directory))]
    if failed:
        raise SystemExit("Unexpected results for " + ", ".join(failed))
