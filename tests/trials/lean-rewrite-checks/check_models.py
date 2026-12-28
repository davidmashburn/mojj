"""Compile the standalone Lean models and check their declared axiom reports."""
from __future__ import annotations

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
MODEL_DIRS = (HERE.parent / "copy-interval-proof", HERE.parent / "copy-search-proof", HERE)
SUPPORT_MODEL = HERE / "PolynomialModel.lean"
ALLOWED_AXIOMS = {"propext", "Quot.sound", "Classical.choice"}
REPORT = re.compile(
    r"'(\S+)' (?:does not depend on any axioms|depends on axioms:\s*\[([^\]]*)\])"
)


def source_code(text: str) -> str:
    """Blank comments and strings, preserving newlines for command matching."""
    result = []
    i = 0
    while i < len(text):
        start = i
        if text.startswith("/-", i):
            depth = 1
            i += 2
            while i < len(text) and depth:
                if text.startswith("/-", i):
                    depth += 1
                    i += 2
                elif text.startswith("-/", i):
                    depth -= 1
                    i += 2
                else:
                    i += 1
        elif text.startswith("--", i):
            end = text.find("\n", i)
            i = len(text) if end < 0 else end
        elif text[i] == '"':
            i += 1
            while i < len(text):
                if text[i] == "\\":
                    i += 2
                elif text[i] == '"':
                    i += 1
                    break
                else:
                    i += 1
        else:
            result.append(text[i])
            i += 1
            continue
        result.append(re.sub(r"[^\n]", " ", text[start:i]))
    return "".join(result)


def dependency_order(sources: dict[Path, str]) -> list[Path]:
    modules = {path.stem: path for path in sources}
    if len(modules) != len(sources):
        raise ValueError("Duplicate standalone module name")
    dependencies = {
        path: set(re.findall(r"^\s*(?:public\s+)?import\s+([^\n]+)", text, re.M))
        for path, text in sources.items()
    }
    dependencies = {
        path: {modules[name] for line in lines for name in line.split() if name in modules}
        for path, lines in dependencies.items()
    }
    pending = set(sources)
    ordered = []
    while pending:
        ready = sorted(path for path in pending if not dependencies[path] & pending)
        if not ready:
            raise ValueError("Cyclic standalone model imports")
        ordered.extend(ready)
        pending.difference_update(ready)
    return ordered


def expected_reports(path: Path, text: str) -> list[str]:
    if re.search(r"\b(sorry|admit|axiom)\b", text):
        raise ValueError(f"{path.name}: unfinished proof or axiom declaration")
    names = re.findall(r"^\s*#print\s+axioms\s+(\S+)[ \t]*$", text, re.M)
    if not names and path != SUPPORT_MODEL:
        raise ValueError(f"{path.name}: missing #print axioms commands")
    return names


def check_axioms(stdout: str, names: list[str]) -> None:
    remaining = stdout.strip()
    found = set()
    for name in names:
        match = REPORT.match(remaining)
        if not match:
            raise ValueError(f"Missing or malformed axiom report for {name}: {remaining}")
        actual = match[1]
        expected = name.removeprefix("_root_.")
        if actual in found or not (actual == expected or actual.endswith("." + expected)):
            raise ValueError(f"Unexpected axiom report: {match[0]}")
        found.add(actual)
        axioms = {item.strip() for item in match[2].split(",")} if match[2] else set()
        if not axioms <= ALLOWED_AXIOMS:
            raise ValueError(f"Unproved or unexpected axioms: {match[0]}")
        remaining = remaining[match.end():].strip()
    if remaining:
        raise ValueError(f"Unexpected Lean report or diagnostic: {remaining}")


def run(command: list[str], env: dict[str, str], cwd: Path = HERE) -> str:
    result = subprocess.run(command, cwd=cwd, env=env, capture_output=True, text=True, timeout=180)
    if result.returncode or result.stderr.strip():
        raise ValueError(f"Command {command!r}: exit {result.returncode}\n{result.stdout}{result.stderr}")
    return result.stdout


def read_models(directories: tuple[Path, ...]) -> dict[Path, str]:
    sources = {}
    for directory in directories:
        paths = sorted(directory.glob("*.lean"))
        if not paths:
            raise ValueError(f"No standalone models in {directory}")
        for path in paths:
            sources[path] = source_code(path.read_text())
    return sources


def pinned_lean() -> tuple[str, dict[str, str]]:
    pin = (HERE / "lean-toolchain").read_text().strip()
    version = pin.partition(":v")[2]
    if not version:
        raise ValueError(f"Unexpected Lean toolchain pin: {pin}")
    local = Path.home() / ".elan/toolchains" / pin.replace("/", "--").replace(":", "---") / "bin/lean"
    lean = os.environ.get("LEAN") or (str(local) if local.is_file() else "lean")
    env = os.environ | {"ELAN_TOOLCHAIN": pin}
    actual = run([lean, "--version"], env).strip()
    if not actual.startswith(f"Lean (version {version},"):
        raise ValueError(f"Unexpected Lean toolchain: {actual}; expected {pin}")
    print(actual, flush=True)
    return lean, env


def check_model(lean: str, env: dict[str, str], path: Path, reports: list[str]) -> None:
    target = Path(env["LEAN_PATH"]) / f"{path.stem}.olean"
    stdout = run(
        [lean, "-DwarningAsError=true", "-o", str(target), path.name],
        env, path.parent,
    )
    check_axioms(stdout, reports)


def main() -> None:
    lean, env = pinned_lean()
    sources = read_models(MODEL_DIRS)
    reports = {path: expected_reports(path, text) for path, text in sources.items()}
    with tempfile.TemporaryDirectory(prefix="mojj-lean-models-") as temporary:
        env["LEAN_PATH"] = temporary
        for path in dependency_order(sources):
            check_model(lean, env, path, reports[path])
            print(f"PASS {path.name}: {len(reports[path])} axiom reports", flush=True)
    print(f"Checked {len(sources)} models and {sum(map(len, reports.values()))} axiom reports.")


if __name__ == "__main__":
    try:
        main()
    except (ValueError, OSError, subprocess.TimeoutExpired) as error:
        sys.exit(str(error))
