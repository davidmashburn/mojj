"""Compile-fail checks for bounded expression-string parsing."""

from __future__ import annotations

import argparse
import json
import subprocess
import sys
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
MANIFEST = (ROOT / "pixi.toml").resolve()
SOURCE_ROOT = (ROOT / "src").resolve()
DEFAULT_TIMEOUT_SECONDS = 30
DIAGNOSTIC_LIMIT = 4000


def _bounded(text: str) -> str:
    if len(text) <= DIAGNOSTIC_LIMIT:
        return text
    return text[:DIAGNOSTIC_LIMIT] + "\n...[diagnostic truncated]"


def _fixture(source: str, entrypoint: str) -> str:
    literal = json.dumps(source, ensure_ascii=False)
    if entrypoint == "gradient":
        return (
            "from mojj import ArrayGrad, Bindings\n\n"
            "def main() raises:\n"
            f"    _ = ArrayGrad[{literal}].gradient(Bindings())\n"
        )
    if entrypoint == "describe":
        operation = f"    comptime description = Candidate.describe()\n    print(description)"
    elif entrypoint == "value":
        operation = "    print(Candidate.value().as_float())"
    elif entrypoint == "apply":
        operation = "    var value = Candidate.apply(2.0)\n    print(value)"
    elif entrypoint == "map":
        operation = (
            "    var data: List[Float64] = [1.0]\n"
            "    var mapped = Candidate.map(data)\n"
            "    print(mapped[0])"
        )
    elif entrypoint == "reduce":
        operation = (
            "    var data: List[Float64] = [1.0, -2.0]\n"
            "    var value = Candidate.reduce(data)\n"
            "    print(value)"
        )
    else:
        raise ValueError(f"unknown entrypoint: {entrypoint}")

    return (
        "from std.collections import List\n"
        "from mojj.strings import Expr\n\n"
        f"comptime Candidate = Expr[{literal}]\n\n"
        "def main() raises:\n"
        f"{operation}\n"
    )


def _balanced_scalar_expression(leaf_count: int) -> str:
    if leaf_count <= 0:
        raise ValueError("leaf_count must be positive")
    if leaf_count == 1:
        return "]"
    left_count = leaf_count // 2
    right_count = leaf_count - left_count
    return (
        "("
        + _balanced_scalar_expression(left_count)
        + " of "
        + _balanced_scalar_expression(right_count)
        + ")"
    )


def _compile(
    fixture: Path, binary: Path, timeout_seconds: int
) -> subprocess.CompletedProcess[str]:
    argv = [
        "pixi",
        "run",
        "--manifest-path",
        str(MANIFEST),
        "mojo",
        "build",
        "--fp-mode",
        "contract=off",
        "-I",
        str(SOURCE_ROOT),
        str(fixture),
        "-o",
        str(binary),
    ]
    return subprocess.run(
        argv,
        cwd=ROOT,
        capture_output=True,
        text=True,
        timeout=timeout_seconds,
        check=False,
    )


def _diagnostics(result: subprocess.CompletedProcess[str]) -> str:
    return result.stdout + result.stderr


def _run_control(directory: Path, timeout_seconds: int) -> None:
    fixture = directory / "control.mojo"
    binary = directory / "control"
    # Binary composition trees have odd node counts: 32 leaves use 63 nodes,
    # the largest valid tree under the 64-node limit.
    boundaries = [
        "square" + (" " * 506),
        ("(" * 16) + "square" + (")" * 16),
        _balanced_scalar_expression(32),
    ]
    boundary_checks = "".join(
        f"    print(Expr[{json.dumps(source)}].apply(2.0))\n"
        for source in boundaries
    )
    fixture.write_text(
        (
            "from std.collections import List\n"
            "from mojj.strings import Expr\n\n"
            "comptime Scalar = Expr[\"square\"]\n"
            "comptime Reduction = Expr[\"sum of square\"]\n\n"
            "def main() raises:\n"
            "    var data: List[Float64] = [1.0, -2.0]\n"
            "    var scalar_value = Scalar.apply(3.0)\n"
            "    var mapped = Scalar.map(data)\n"
            "    var reduced = Reduction.reduce(data)\n"
            "    comptime description = Reduction.describe()\n"
            "    print(scalar_value)\n"
            "    print(mapped[0])\n"
            "    print(reduced)\n"
            "    print(description)\n"
        ) + boundary_checks,
        encoding="utf-8",
    )
    try:
        result = _compile(fixture, binary, timeout_seconds)
    except subprocess.TimeoutExpired as error:
        raise RuntimeError(
            f"valid control timed out after {timeout_seconds} seconds"
        ) from error
    if result.returncode != 0:
        raise RuntimeError(
            "valid control failed; parser negatives were not attempted\n"
            + _bounded(_diagnostics(result))
        )


def _negative_cases() -> list[tuple[str, str, str, str]]:
    oversized = "square" + (" " * 507)
    nested = ("(" * 17) + "square" + (")" * 17)
    balanced = _balanced_scalar_expression(33)
    if len(oversized.encode("utf-8")) <= 512:
        raise AssertionError("oversized fixture must exceed 512 bytes")
    if len(balanced.encode("utf-8")) > 512:
        raise AssertionError("node-limit fixture must stay within 512 bytes")

    cases = [
        ("unsupported-gradient", "numpy.sin x", "gradient", "no array gradient rule for monad at byte 0"),
        ("unsupported-gradient-axis", "numpy.sum axis 0 x", "gradient", "no array gradient rule for monad"),
        ("empty", "", "describe", "Mojj syntax at byte 0:"),
        ("unknown-word", "mystery", "apply", "Mojj syntax at byte 0:"),
        ("dotted-numpy-name", "numpy.missing", "describe", "unknown qualified word 'numpy.missing'"),
        ("missing-axis", "numpy.sum axis", "describe", "axis requires an integer literal"),
        ("real-axis", "numpy.diff axis 1.0", "describe", "axis requires an integer literal"),
        ("trailing-junk", "square ?", "map", "Mojj syntax at byte 7:"),
        ("dangling-of", "square of", "reduce", "Mojj syntax at byte"),
        ("dangling-at-colon", "square @:", "describe", "Mojj syntax at byte"),
        ("unclosed-group", "group square", "map", "unclosed group"),
        ("extra-group-end", "group square end end", "describe", "unexpected closing group"),
        ("non-ascii", "squär", "reduce", "Mojj syntax at byte 3:"),
        ("noun-consumer", "1 + 2", "apply", "Mojj consumer: monad requires a verb"),
        ("verb-consumer", "square", "value", "Mojj consumer: value requires a noun sentence"),
        ("over-512-bytes", oversized, "describe", "expression exceeds 512 ASCII bytes"),
        ("over-16-depth", nested, "describe", "expression nesting exceeds 16 levels"),
        ("over-64-nodes", balanced, "describe", "expression exceeds 64 AST nodes"),
        ("composition-depth", "]@:" * 18 + "]", "describe", "expression nesting exceeds 16 levels"),
        ("merged-words", "squaresquare", "apply", "Mojj syntax at byte 0:"),
        ("bare-cap", "[:", "describe", "cap is only supported"),
        ("hook-cap", "[: +", "describe", "cap is only supported"),
        ("fork-middle-cap", "+ [: -", "describe", "cap is only supported"),
        ("apply-cap", "[: 1", "describe", "cap is only supported"),
        ("noun-insert", "3/", "describe", "insertion requires a supported verb"),
        ("cap-bond", "+&[:", "describe", "cap is only supported"),
        ("noun-bond", "3&4", "describe", "bond requires at least one verb"),
        ("noun-reflex", "3~", "describe", "reflex requires a supported verb"),
        ("cap-reflex", "[:~", "describe", "reflex requires a supported verb"),
        ("noun-compose", "3 @: +", "describe", "composition requires two verbs"),
        ("overflow-integer", "9223372036854775808", "describe", "integer literal exceeds Int64 range"),
        ("underflow-integer", "_9223372036854775809", "describe", "integer literal exceeds Int64 range"),
        ("overflow-exponent", "1e309", "describe", "numeric exponent must be"),
        ("negative-exponent-limit", "1e_309", "describe", "Mojj syntax at byte 0: numeric exponent"),
        ("rounded-real-overflow", "1 1.7976931348623159e308", "describe", "Mojj syntax at byte 2: finite numeric literal exceeds Float64 range"),
        ("missing-exponent", "1e", "describe", "numeric exponent must be"),
        ("unsupported-primitive", "e.", "describe", "Mojj syntax at byte"),
        ("rank-fraction", '#"1.5', "describe", "rank requires"),
        ("rank-too-many-operands", '#"0 1 2 3', "describe", "rank requires"),
        ("rank-verb-operand", '#"+', "describe", "rank requires"),
        ("rank-above-int-range", '#"9223372036854775808.0', "describe", "rank requires"),
        ("rank-invalid-infinity", '#"___', "describe", "invalid infinity literal"),
        ("rank-overflowed-float", '#"2e308', "describe", "finite numeric literal exceeds Float64 range"),
        ("dangling-repeat", "+^:", "describe", "Mojj syntax at byte"),
        ("repeat-noun-left", "2^:3", "describe", "repeat requires a verb"),
        ("repeat-cap-left", "[:^:2", "describe", "cap is only supported"),
        ("repeat-verb-count", "+^:]", "describe", "nonnegative integer literal count"),
        ("repeat-negative-count", "+^:_1", "describe", "nonnegative integer literal count"),
        ("repeat-real-count", "+^:2.0", "describe", "nonnegative integer literal count"),
        ("repeat-infinite-count", "+^:_", "describe", "nonnegative integer literal count"),
        ("repeat-list-count", "+^:1 2", "describe", "nonnegative integer literal count"),
        ("repeat-computed-count", "+^:(1 + 1)", "describe", "nonnegative integer literal count"),
        ("repeat-count-above-bound", "+^:1025", "describe", "count at most 1024"),
        ("repeat-count-overflow", "+^:9223372036854775808", "describe", "integer literal exceeds Int64 range"),
        ("noun-prefix", "3\\", "describe", "prefix or suffix requires"),
        ("unsupported-dot", "-/ . *", "describe", "dot requires +/"),
    ]
    for index, source in enumerate(["(", "(-", "(- @", "(- @:", "(- @: *:", "10&", "1 +", "()"]):
        cases.append((f"truncated-{index}", source, "describe", "Mojj syntax at byte"))
    return cases


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--timeout-seconds", type=int, default=DEFAULT_TIMEOUT_SECONDS,
        help="Time limit for each compiler invocation (default: %(default)s seconds)",
    )
    timeout_seconds = parser.parse_args().timeout_seconds
    if timeout_seconds < 1:
        parser.error("--timeout-seconds must be positive")
    with tempfile.TemporaryDirectory(prefix="mojj-syntax-") as temporary:
        directory = Path(temporary)
        try:
            _run_control(directory, timeout_seconds)
        except (OSError, RuntimeError, subprocess.SubprocessError) as error:
            print(f"FAIL check_syntax control: {error}", file=sys.stderr)
            return 1

        failures: list[str] = []
        cases = _negative_cases()
        for name, source, entrypoint, expected in cases:
            fixture = directory / f"{name}.mojo"
            binary = directory / name
            fixture.write_text(
                _fixture(source, entrypoint),
                encoding="utf-8",
            )
            try:
                result = _compile(fixture, binary, timeout_seconds)
            except subprocess.TimeoutExpired:
                failures.append(
                    f"{name}: compiler timed out after {timeout_seconds} seconds"
                )
                continue
            diagnostics = _diagnostics(result)
            if result.returncode == 0:
                failures.append(f"{name}: invalid fixture compiled successfully")
                continue
            if expected not in diagnostics:
                failures.append(
                    f"{name}: expected {expected!r}; diagnostics:\n"
                    + _bounded(diagnostics)
                )
                continue
            lowered = diagnostics.lower()
            if any(
                marker in lowered
                for marker in (
                    "cannot find module",
                    "no module named",
                    "unknown module",
                    "file not found",
                    "unable to locate module",
                )
            ):
                failures.append(
                    f"{name}: toolchain/import failure appeared in parser diagnostics:\n"
                    + _bounded(diagnostics)
                )

        if failures:
            print("FAIL check_syntax:", file=sys.stderr)
            for failure in failures:
                print(f"\n{failure}", file=sys.stderr)
            return 1

        print(
            "PASS check_syntax: control compiled and "
            f"{len(cases)} negative fixtures rejected by parser/category diagnostics"
        )
        return 0


if __name__ == "__main__":
    raise SystemExit(main())
